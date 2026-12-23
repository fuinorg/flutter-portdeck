// The host: one window with its own Flutter view over the whole window, and above it one NSView per loaded module.
// It is built without an Xcode project, so the window and the menu are made here and not in a nib.
#import <Cocoa/Cocoa.h>
#import <FlutterMacOS/FlutterMacOS.h>
#include <dlfcn.h>
#include <unistd.h>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <map>
#include <string>
#include "module_api.h"

using Clock = std::chrono::steady_clock;

static void Log(const std::string& line) {
  const char* at = getenv("POC_LOG");
  FILE* file = at ? fopen(at, "a") : nullptr;
  if (!file) return;
  fprintf(file, "POC %s\n", line.c_str());
  fclose(file);
}

static std::string Millis(Clock::time_point since) {
  char text[32];
  snprintf(text, sizeof text, "%.1f", std::chrono::duration<double, std::milli>(Clock::now() - since).count());
  return text;
}

// The view inside `view` that takes the keyboard.
static NSView* Taker(NSView* view) {
  if (view.acceptsFirstResponder) return view;
  for (NSView* each in view.subviews) {
    if (NSView* found = Taker(each)) return found;
  }
  return nil;
}

@class PocHost;

struct Loaded {
  __unsafe_unretained PocHost* host = nil;
  std::string id;
  NSView* box = nil;
  __weak NSView* focus = nil;  // what had the keyboard when the module was last shown
  PocModule* module = nullptr;
  const PocModuleApi* api = nullptr;
  Clock::time_point began;
};

// The window's content, measured from its upper left corner.
@interface PocContent : NSView
@property(nonatomic, copy) void (^placed)(void);
@end
@implementation PocContent
- (BOOL)isFlipped {
  return YES;
}
- (void)resizeSubviewsWithOldSize:(NSSize)old {
  [super resizeSubviewsWithOldSize:old];
  if (self.placed) self.placed();
}
@end

@interface PocHost : FlutterAppDelegate <NSWindowDelegate>
- (void)tell:(NSString*)method of:(const std::string&)of text:(NSString*)text;
@end

static void OnModuleMessage(void* context, const char* json) {
  auto* l = static_cast<Loaded*>(context);
  if (strcmp(json, "{\"type\":\"ready\"}") == 0) {
    std::string took = Millis(l->began);
    Log("first frame of " + l->id + " after " + took + " ms");
    [l->host tell:@"ready" of:l->id text:[NSString stringWithUTF8String:took.c_str()]];
    return;
  }
  [l->host tell:@"message" of:l->id text:[NSString stringWithUTF8String:json]];
}

@implementation PocHost {
  NSWindow* _window;
  PocContent* _content;
  FlutterViewController* _controller;
  FlutterMethodChannel* _channel;
  std::map<std::string, Loaded*> _loaded;
  std::string _shown;
  NSEdgeInsets _insets;
}

- (void)tell:(NSString*)method of:(const std::string&)of text:(NSString*)text {
  [_channel invokeMethod:method arguments:@{@"id" : [NSString stringWithUTF8String:of.c_str()], @"text" : text}];
}

- (std::string)load:(const std::string&)id
           directory:(NSString*)directory
             library:(NSString*)library
            headless:(BOOL)headless {
  auto began = Clock::now();
  void* handle = dlopen(library.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL);
  if (!handle) {
    const char* why = dlerror();
    return std::string("the library cannot be loaded: ") + (why ? why : "no reason given");
  }
  auto entry = reinterpret_cast<PocModuleEntry>(dlsym(handle, POC_MODULE_ENTRY));
  const PocModuleApi* api = entry ? entry() : nullptr;
  if (!api || api->api_version != POC_MODULE_API_VERSION) {
    dlclose(handle);
    return "the library is no module of this host's API version";
  }
  auto* l = new Loaded();
  l->host = self;
  l->id = id;
  l->api = api;
  l->began = began;
  l->box = [[NSView alloc] initWithFrame:[self area]];
  if (!headless) [_content addSubview:l->box positioned:NSWindowAbove relativeTo:nil];
  _loaded[id] = l;
  l->module = api->create(headless ? nullptr : (__bridge void*)l->box, directory.UTF8String, OnModuleMessage, l);
  Log("create of " + id + " returned after " + Millis(began) + " ms");
  if (!l->module) {
    _loaded.erase(id);
    [l->box removeFromSuperview];
    delete l;
    return "the module did not start";
  }
  return "";
}

- (NSRect)area {
  NSSize all = _content.bounds.size;
  return NSMakeRect(_insets.left, _insets.top, MAX(1, all.width - _insets.left - _insets.right),
                    MAX(1, all.height - _insets.top - _insets.bottom));
}

// Only the module shown is resized: a Flutter view waits up to a second for a picture in its new size. The others
// follow when they are shown.
- (void)place {
  auto it = _loaded.find(_shown);
  if (it == _loaded.end()) return;
  Loaded* l = it->second;
  NSRect area = [self area];
  if (NSEqualRects(l->box.frame, area)) return;
  l->box.frame = area;
  if (l->module) l->api->resize(l->module, (int32_t)area.size.width, (int32_t)area.size.height);
}

- (void)show:(const std::string&)id {
  auto before = _loaded.find(_shown);
  if (before != _loaded.end() && _shown != id) {
    NSResponder* focus = _window.firstResponder;
    BOOL inside = [focus isKindOfClass:[NSView class]] && [(NSView*)focus isDescendantOf:before->second->box];
    before->second->focus = inside ? (NSView*)focus : nil;
  }
  _shown = id;
  [self place];
  for (auto& each : _loaded) each.second->box.hidden = each.first != id;
  auto it = _loaded.find(id);
  if (it == _loaded.end()) {
    [_window makeFirstResponder:Taker(_controller.view)];
    return;
  }
  NSView* focus = it->second->focus;
  if (focus == nil || focus.window != _window) focus = Taker(it->second->box);
  [_window makeFirstResponder:focus];
}

// `id` by value: the caller's may lie in what is erased here.
- (void)close:(std::string)id {
  auto it = _loaded.find(id);
  if (it == _loaded.end()) return;
  Loaded* l = it->second;
  _loaded.erase(it);
  l->api->close(l->module);
  [l->box removeFromSuperview];
  // The library stays loaded: macOS does not lock its file, and blocks of the module may still be released later.
  delete l;
  Log("closed " + id);
}

- (void)called:(FlutterMethodCall*)call result:(FlutterResult)result {
  NSDictionary* args = call.arguments;
  NSString* named = args[@"id"];
  std::string id = named ? named.UTF8String : "";
  if ([call.method isEqualToString:@"load"]) {
    std::string why = [self load:id directory:args[@"directory"] library:args[@"library"]
                        headless:[args[@"headless"] boolValue]];
    if (!why.empty()) {
      Log("load failed: " + why);
      result([FlutterError errorWithCode:@"module" message:[NSString stringWithUTF8String:why.c_str()] details:nil]);
      return;
    }
  } else if ([call.method isEqualToString:@"show"]) {
    [self show:id];
  } else if ([call.method isEqualToString:@"send"]) {
    auto it = _loaded.find(id);
    if (it != _loaded.end()) it->second->api->send(it->second->module, [args[@"json"] UTF8String]);
  } else if ([call.method isEqualToString:@"close"]) {
    [self close:id];
    [_window makeFirstResponder:Taker(_controller.view)];
  } else if ([call.method isEqualToString:@"insets"]) {
    _insets = NSEdgeInsetsMake([args[@"top"] doubleValue], [args[@"left"] doubleValue], [args[@"bottom"] doubleValue],
                               [args[@"right"] doubleValue]);
    [self place];
  } else {
    result(FlutterMethodNotImplemented);
    return;
  }
  result(nil);
}

- (void)menu {
  NSMenu* bar = [[NSMenu alloc] init];
  NSMenuItem* first = [bar addItemWithTitle:@"" action:nil keyEquivalent:@""];
  NSMenu* app = [[NSMenu alloc] init];
  [app addItemWithTitle:@"Quit" action:@selector(terminate:) keyEquivalent:@"q"];
  first.submenu = app;
  NSApp.mainMenu = bar;
}

- (void)applicationDidFinishLaunching:(NSNotification*)notification {
  auto began = Clock::now();
  Log("pid " + std::to_string(getpid()));
  [self menu];
  NSRect size = NSMakeRect(0, 0, 1280, 800);
  _window = [[NSWindow alloc] initWithContentRect:size
                                        styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                                                  NSWindowStyleMaskMiniaturizable | NSWindowStyleMaskResizable
                                          backing:NSBackingStoreBuffered
                                            defer:NO];
  _window.releasedWhenClosed = NO;
  _window.title = @"Module trial";
  _window.delegate = self;
  self.mainFlutterWindow = _window;
  _controller = [[FlutterViewController alloc] initWithProject:nil];
  _channel = [FlutterMethodChannel methodChannelWithName:@"poc/modules"
                                         binaryMessenger:_controller.engine.binaryMessenger];
  __weak PocHost* weak = self;
  [_channel setMethodCallHandler:^(FlutterMethodCall* call, FlutterResult result) {
    [weak called:call result:result];
  }];
  _content = [[PocContent alloc] initWithFrame:size];
  _content.placed = ^{
    [weak place];
  };
  NSView* view = _controller.view;
  view.frame = size;
  view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
  _window.contentView = _content;
  // Entering the window starts the host's engine, as in a window made by Flutter's template.
  [_content addSubview:view];
  [_window center];
  [_window makeKeyAndOrderFront:nil];
  [_window makeFirstResponder:Taker(view)];
  [NSApp activateIgnoringOtherApps:YES];
  CALayer* layer = view.subviews.firstObject.layer;
  NSTimer* watch = [NSTimer timerWithTimeInterval:0.002
                                          repeats:YES
                                            block:^(NSTimer* timer) {
                                              if (layer.sublayers.count == 0) return;
                                              [timer invalidate];
                                              Log("host's first frame after " + Millis(began) + " ms");
                                            }];
  [NSRunLoop.mainRunLoop addTimer:watch forMode:NSRunLoopCommonModes];
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication*)sender {
  return YES;
}

- (void)applicationWillTerminate:(NSNotification*)notification {
  while (!_loaded.empty()) [self close:_loaded.begin()->first];
  Log("all modules closed");
}
@end

int main() {
  @autoreleasepool {
    static PocHost* host = [[PocHost alloc] init];
    NSApplication* app = [NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    app.delegate = host;
    [app run];
  }
  return 0;
}
