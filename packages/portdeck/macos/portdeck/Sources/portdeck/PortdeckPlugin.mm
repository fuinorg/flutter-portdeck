// The native side of the portal: loads the library of each portlet, passes messages on, and places the views.
#import "portdeck/PortdeckPlugin.h"
#import <Cocoa/Cocoa.h>
#import <UserNotifications/UserNotifications.h>
#include <dlfcn.h>
#include <objc/runtime.h>
#include "portdeck_api.h"

// Holds the view of a portlet. It lies in the view of the portal, but what the portlet leaves unused goes to the window, as in
// an app of its own. By default it would go to the portal, whose text field would then take the keys.
@interface PortdeckBox : NSView
@end
@implementation PortdeckBox
- (NSResponder*)nextResponder {
  return self.window;
}
@end

// What the portal keeps for a loaded portlet.
@interface PortdeckLoaded : NSObject
@property(nonatomic, copy) NSString* name;
@property(nonatomic, copy) void (^heard)(NSString* json);
@property(nonatomic) const PortdeckApi* api;
@property(nonatomic) PortdeckPortlet* portlet;
@property(nonatomic) int32_t view;         // the open view, or 0
@property(nonatomic, strong) NSView* box;  // holds the view
@property(nonatomic) NSRect area;          // where it belongs, from the upper left corner of the portal
@end
@implementation PortdeckLoaded
@end

static void Heard(void* context, const char* json) {
  PortdeckLoaded* loaded = (__bridge PortdeckLoaded*)context;
  loaded.heard([NSString stringWithUTF8String:json]);
}

// The view inside `view` that takes the keyboard.
static NSView* Taker(NSView* view) {
  if (view.acceptsFirstResponder) return view;
  for (NSView* each in view.subviews) {
    if (NSView* found = Taker(each)) return found;
  }
  return nil;
}

static FlutterError* Failure(NSString* why) { return [FlutterError errorWithCode:@"portlet" message:why details:nil]; }

// Keeps keys on the side that has the keyboard.
//
// A key nobody handled ends at the window, which offers it as a key equivalent to all its views; one with Command goes that
// way from the start. The view behind Flutter's text fields, FlutterTextInputPlugin, takes such a key without asking whether it
// has the keyboard. With one Flutter view in a window that does no harm. With several, a key typed into a portlet reaches a
// text field of the portal, and the other way round. So it is asked here first, as Flutter's own FlutterViewWrapper does.
// All portlets share the framework of the app, so once is enough. check/check.sh keys shows whether it still works.
static void KeepKeysApart() {
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    Class type = NSClassFromString(@"FlutterTextInputPlugin");
    SEL name = @selector(performKeyEquivalent:);
    Method method = type ? class_getInstanceMethod(type, name) : nullptr;
    if (!method || ![type isSubclassOfClass:[NSView class]]) {
      NSLog(@"Portdeck: this Flutter has no FlutterTextInputPlugin; keys may reach text fields on the wrong side");
      return;
    }
    auto original = reinterpret_cast<BOOL (*)(id, SEL, NSEvent*)>(method_getImplementation(method));
    IMP asking = imp_implementationWithBlock(^BOOL(NSView* view, NSEvent* event) {
      return view.window.firstResponder == view && original(view, name, event);
    });
    class_replaceMethod(type, name, asking, method_getTypeEncoding(method));

    // When a text field loses its focus, this view gives the keyboard to its Flutter view, also when it has none to give. The
    // side that was left would take the keyboard back as soon as it puts its text cursor away.
    SEL leave = NSSelectorFromString(@"resignAndRemoveFromSuperview");
    Method leaving = class_getInstanceMethod(type, leave);
    if (!leaving) {
      NSLog(@"Portdeck: FlutterTextInputPlugin has changed; the first key after a change of sides may be lost");
      return;
    }
    auto resign = reinterpret_cast<void (*)(id, SEL)>(method_getImplementation(leaving));
    IMP leavingAlone = imp_implementationWithBlock(^(NSView* view) {
      if (view.window == nil || view.window.firstResponder == view) resign(view, leave);
      else [view removeFromSuperview];
    });
    class_replaceMethod(type, leave, leavingAlone, method_getTypeEncoding(leaving));
  });
}

// Whether the portal can stay in charge of the end of the app when a portlet starts, see `load`. False if Flutter has changed.
//
// An app with a delegate of its own that is not Flutter's has to ask the portal itself; no engine puts itself there.
static BOOL StaysInCharge() {
  NSObject* app = (NSObject*)NSApp.delegate;
  const BOOL set = [app respondsToSelector:NSSelectorFromString(@"setTerminationHandler:")];
  const BOOL get = [app respondsToSelector:NSSelectorFromString(@"terminationHandler")];
  if (set && get) return YES;
  if (set || [app isKindOfClass:[FlutterAppDelegate class]]) return NO;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSLog(@"Portdeck: the delegate of the app is not Flutter's; nobody is asked about unsaved input when the app ends");
  });
  return YES;
}

// Turns the closing of the window into the end of the app. Else the window would be gone before anybody is asked whether something
// is not saved, and the person who stays has no window any more.
@interface PortdeckWindowDelegate : NSObject <NSWindowDelegate>
@end
@implementation PortdeckWindowDelegate
- (BOOL)windowShouldClose:(NSWindow*)window {
  [NSApp terminate:window];
  return NO;
}
@end

@interface PortdeckPlugin () <UNUserNotificationCenterDelegate>
@end

@implementation PortdeckPlugin {
  NSObject<FlutterPluginRegistrar>* _registrar;
  FlutterMethodChannel* _channel;
  NSMutableDictionary<NSString*, PortdeckLoaded*>* _loaded;
  PortdeckWindowDelegate* _closing;
  NSWindow* _window;    // whose keyboard is watched
  NSString* _keyboard;  // the portlet that has it, or nil for the portal
  NSMutableSet<NSString*>* _alerts;  // the notifications of macOS shown
}

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar>*)registrar {
  KeepKeysApart();
  PortdeckPlugin* plugin = [[PortdeckPlugin alloc] init];
  plugin->_registrar = registrar;
  plugin->_loaded = [NSMutableDictionary dictionary];
  plugin->_alerts = [NSMutableSet set];
  plugin->_channel = [FlutterMethodChannel methodChannelWithName:@"portdeck/portlets" binaryMessenger:registrar.messenger];
  [registrar addMethodCallDelegate:plugin channel:plugin->_channel];
  plugin->_closing = [[PortdeckWindowDelegate alloc] init];
  dispatch_async(dispatch_get_main_queue(), ^{
    // The window is there now. An app with a window delegate of its own has to do this itself.
    NSWindow* window = registrar.view.window;
    if (window.delegate == nil) window.delegate = plugin->_closing;
    else NSLog(@"Portdeck: the window has a delegate; in windowShouldClose: it must call terminate: and return NO");
  });
  [NSNotificationCenter.defaultCenter addObserver:plugin
                                         selector:@selector(appEnds:)
                                             name:NSApplicationWillTerminateNotification
                                           object:nil];
}

- (void)appEnds:(NSNotification*)notification {
  [_window removeObserver:self forKeyPath:@"firstResponder"];
  _window = nil;
  // A press could not lead anywhere any more.
  if (_alerts.count > 0) [self endAlerts:_alerts.allObjects];
  for (PortdeckLoaded* each in _loaded.allValues) {
    if (each.portlet) each.api->close(each.portlet);
    each.portlet = nullptr;
  }
  [_loaded removeAllObjects];
}

- (void)handleMethodCall:(FlutterMethodCall*)call result:(FlutterResult)result {
  NSDictionary* args = call.arguments;
  NSString* name = args[@"id"];
  if ([call.method isEqualToString:@"load"]) {
    result([self load:name folder:args[@"folder"] library:args[@"library"] data:args[@"data"]]);
    return;
  }
  if ([call.method isEqualToString:@"browse"]) {
    NSURL* url = [NSURL URLWithString:args[@"url"]];
    // Asked here once more: a link to a file or a program would start it.
    const BOOL web = [url.scheme isEqualToString:@"https"] || [url.scheme isEqualToString:@"http"];
    result(web && [NSWorkspace.sharedWorkspace openURL:url] ? nil : Failure(@"the browser did not take it"));
    return;
  }
  if ([call.method isEqualToString:@"showApp"]) {
    result([self showApp:args[@"name"] icon:args[@"icon"]]);
    return;
  }
  if ([call.method isEqualToString:@"alert"]) {
    [self alert:args[@"name"] title:args[@"title"] text:args[@"text"] result:result];
    return;
  }
  if ([call.method isEqualToString:@"endAlert"]) {
    if ([_alerts containsObject:args[@"name"]]) [self endAlerts:@[ args[@"name"] ]];
    result(nil);
    return;
  }
  PortdeckLoaded* loaded = _loaded[name];
  if (loaded == nil) {
    result(Failure(@"the portlet is not loaded"));
    return;
  }
  if ([call.method isEqualToString:@"send"]) {
    loaded.api->send(loaded.portlet, [args[@"json"] UTF8String]);
    result(nil);
  } else if ([call.method isEqualToString:@"openView"]) {
    loaded.area = [self area:args];
    result([self openView:loaded kind:args[@"kind"] address:args[@"address"]]);
  } else if ([call.method isEqualToString:@"placeView"]) {
    loaded.area = [self area:args];
    [self place:loaded];
    result(nil);
  } else if ([call.method isEqualToString:@"showView"]) {
    BOOL shown = [args[@"shown"] boolValue];
    if (shown) [self place:loaded now:YES];
    // Else the keys would go on to a view nobody sees.
    if (!shown && [self hasKeyboard:loaded]) [_registrar.view.window makeFirstResponder:_registrar.view];
    loaded.box.hidden = !shown;
    result(nil);
  } else if ([call.method isEqualToString:@"focusView"]) {
    if (loaded.view != 0 && !loaded.box.hidden && ![self hasKeyboard:loaded]) {
      [loaded.box.window makeFirstResponder:Taker(loaded.box)];
    }
    result(nil);
  } else if ([call.method isEqualToString:@"closeView"]) {
    if (loaded.view != 0) loaded.api->close_view(loaded.portlet, loaded.view);
    loaded.view = 0;
    [loaded.box removeFromSuperview];
    loaded.box = nil;
    result(nil);
  } else {
    result(FlutterMethodNotImplemented);
  }
}

// Finder and the menu bar go by what the app was built with; only the window and the Dock can change while it runs.
- (FlutterError*)showApp:(NSString*)name icon:(id)icon {
  NSWindow* window = _registrar.view.window;
  window.title = name;
  if ([icon isKindOfClass:[NSString class]]) {
    NSImage* picture = [[NSImage alloc] initWithContentsOfFile:icon];
    if (!picture.valid) return Failure([NSString stringWithFormat:@"there is no picture in %@", icon]);
    NSApp.applicationIconImage = picture;
  }
  return window ? nil : Failure(@"the app has no window");
}

// macOS answers on a thread of its own, and only after the person did, if they have to allow it first.
- (void)alert:(NSString*)name title:(NSString*)title text:(NSString*)text result:(FlutterResult)result {
  void (^answer)(NSString*) = ^(NSString* why) {
    dispatch_async(dispatch_get_main_queue(), ^{
      result(why == nil ? nil : Failure(why));
    });
  };
  // Without a bundle macOS ends the app here.
  if (NSBundle.mainBundle.bundleIdentifier == nil) return answer(@"the program is no app with an identifier");
  UNUserNotificationCenter* center = UNUserNotificationCenter.currentNotificationCenter;
  if (center.delegate == nil) center.delegate = self;
  if (center.delegate != self) return answer(@"the app has a delegate of its own for notifications");
  [_alerts addObject:name];
  void (^show)(void) = ^{
    UNMutableNotificationContent* content = [[UNMutableNotificationContent alloc] init];
    content.title = title;
    content.body = text;
    [center addNotificationRequest:[UNNotificationRequest requestWithIdentifier:name content:content trigger:nil]
             withCompletionHandler:^(NSError* error) {
               answer(error.localizedDescription);
             }];
  };
  [center getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings* settings) {
    if (settings.authorizationStatus == UNAuthorizationStatusDenied) {
      return answer(@"the settings of macOS do not allow it for this app");
    }
    if (settings.authorizationStatus != UNAuthorizationStatusNotDetermined) return show();
    [center requestAuthorizationWithOptions:UNAuthorizationOptionAlert
                          completionHandler:^(BOOL granted, NSError* error) {
                            if (granted) show();
                            else answer(error.localizedDescription ?: @"the person does not allow it");
                          }];
  }];
}

- (void)endAlerts:(NSArray<NSString*>*)names {
  UNUserNotificationCenter* center = UNUserNotificationCenter.currentNotificationCenter;
  [center removePendingNotificationRequestsWithIdentifiers:names];
  [center removeDeliveredNotificationsWithIdentifiers:names];
  [_alerts minusSet:[NSSet setWithArray:names]];
}

// By default macOS shows none while the app is in front.
- (void)userNotificationCenter:(UNUserNotificationCenter*)center
       willPresentNotification:(UNNotification*)notification
         withCompletionHandler:(void (^)(UNNotificationPresentationOptions))show {
  show(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionList);
}

- (void)userNotificationCenter:(UNUserNotificationCenter*)center
    didReceiveNotificationResponse:(UNNotificationResponse*)response
             withCompletionHandler:(void (^)(void))done {
  NSString* name = response.notification.request.identifier;
  const BOOL pressed = [response.actionIdentifier isEqualToString:UNNotificationDefaultActionIdentifier];
  dispatch_async(dispatch_get_main_queue(), ^{
    if (pressed) {
      NSWindow* window = self->_registrar.view.window;
      if (window.miniaturized) [window deminiaturize:nil];
      [NSApp activateIgnoringOtherApps:YES];
      [window makeKeyAndOrderFront:nil];
      [self->_channel invokeMethod:@"alertPressed" arguments:@{@"name" : name}];
    }
    done();
  });
}

- (BOOL)hasKeyboard:(PortdeckLoaded*)loaded {
  NSResponder* now = loaded.box.window.firstResponder;
  return [now isKindOfClass:[NSView class]] && [(NSView*)now isDescendantOf:loaded.box];
}

- (void)observeValueForKeyPath:(NSString*)path
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey, id>*)change
                       context:(void*)context {
  NSString* now = nil;
  for (PortdeckLoaded* each in _loaded.allValues) {
    if ([self hasKeyboard:each]) now = each.name;
  }
  if (now == _keyboard || [now isEqualToString:_keyboard]) return;
  _keyboard = now;
  [_channel invokeMethod:@"keyboard" arguments:@{@"id" : now ?: [NSNull null]}];
}

// Nil, or what went wrong. A library stays loaded even then: macOS may still use parts of it.
- (FlutterError*)load:(NSString*)name folder:(NSString*)folder library:(NSString*)library data:(NSString*)data {
  if (_loaded[name]) return Failure(@"the portlet is loaded already");
  // Else the app would end without a question about unsaved input.
  if (!StaysInCharge()) {
    return Failure(@"this version of Flutter does not let the portal ask about unsaved input: FlutterAppDelegate has no "
                   @"\"terminationHandler\"");
  }
  void* handle = dlopen(library.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL);
  if (!handle) {
    const char* why = dlerror();
    return Failure([NSString stringWithFormat:@"its library cannot be loaded: %s", why ? why : "no reason given"]);
  }
  auto entry = reinterpret_cast<PortdeckEntry>(dlsym(handle, PORTDECK_ENTRY));
  const PortdeckApi* api = entry ? entry() : nullptr;
  if (!api) return Failure(@"its library is not that of a portlet");
  if (api->api_version != PORTDECK_API_VERSION) {
    return Failure([NSString stringWithFormat:@"its library speaks version %u of the portlet API, the app version %d",
                                              api->api_version, PORTDECK_API_VERSION]);
  }
  PortdeckLoaded* loaded = [[PortdeckLoaded alloc] init];
  loaded.name = name;
  loaded.api = api;
  FlutterMethodChannel* channel = _channel;
  __block NSString* said = nil;
  loaded.heard = ^(NSString* json) {
    said = json;
    [channel invokeMethod:@"message" arguments:@{@"id" : name, @"json" : json}];
  };
  // Each new engine of Flutter puts itself in charge of the end of the app, and would be asked instead of the portal.
  NSObject* app = (NSObject*)NSApp.delegate;
  const BOOL asks = [app respondsToSelector:NSSelectorFromString(@"setTerminationHandler:")];
  id portal = asks ? [app valueForKey:@"terminationHandler"] : nil;
  loaded.portlet = api->create(folder.UTF8String, data.UTF8String, Heard, (__bridge void*)loaded);
  if (asks) [app setValue:portal forKey:@"terminationHandler"];
  if (!loaded.portlet) {
    // The message `failed` tells it as well; this answer may arrive first.
    NSDictionary* message = said == nil ? nil
                                        : [NSJSONSerialization JSONObjectWithData:[said dataUsingEncoding:NSUTF8StringEncoding]
                                                                          options:0
                                                                            error:nil];
    return Failure(message[@"reason"] ?: @"the portlet did not start");
  }
  _loaded[name] = loaded;
  return nil;
}

- (id)openView:(PortdeckLoaded*)loaded kind:(NSString*)kind address:(id)address {
  if (loaded.view != 0) return @0;
  NSView* portal = _registrar.view;
  if (portal.superview == nil) return Failure(@"the app has no window");
  loaded.box = [[PortdeckBox alloc] initWithFrame:[self frame:loaded.area]];
  [portal.superview addSubview:loaded.box positioned:NSWindowAbove relativeTo:nil];
  if (_window == nil) {
    _window = portal.window;
    [_window addObserver:self forKeyPath:@"firstResponder" options:0 context:nullptr];
  }
  const char* to = [address isKindOfClass:[NSString class]] ? [address UTF8String] : nullptr;
  loaded.view = loaded.api->open_view(loaded.portlet, kind.UTF8String, to, (__bridge void*)loaded.box);
  return @(loaded.view);
}

- (NSRect)area:(NSDictionary*)args {
  return NSMakeRect([args[@"left"] doubleValue], [args[@"top"] doubleValue], MAX(1, [args[@"width"] doubleValue]),
                    MAX(1, [args[@"height"] doubleValue]));
}

// From the upper left corner of the portal's view, as Dart counts, to the coordinates of its superview.
- (NSRect)frame:(NSRect)area {
  NSView* portal = _registrar.view;
  if (!portal.isFlipped) area.origin.y = portal.bounds.size.height - area.origin.y - area.size.height;
  return [portal convertRect:area toView:portal.superview];
}

- (void)place:(PortdeckLoaded*)loaded {
  [self place:loaded now:NO];
}

// A hidden view is not resized: Flutter waits up to a second for a picture in the new size, and a hidden view draws none.
- (void)place:(PortdeckLoaded*)loaded now:(BOOL)now {
  if (loaded.view == 0 || (loaded.box.hidden && !now)) return;
  NSRect frame = [self frame:loaded.area];
  if (NSEqualRects(loaded.box.frame, frame)) return;
  loaded.box.frame = frame;
  loaded.api->resize_view(loaded.portlet, loaded.view, (int32_t)frame.size.width, (int32_t)frame.size.height);
}
@end
