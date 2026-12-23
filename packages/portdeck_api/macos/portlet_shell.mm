// The native side of a portlet on macOS: a Flutter engine of its own over the portlet's own App.framework, and at most one
// view. The build compiles it once for each portlet. FlutterMacOS.framework is the app's, loaded once for all.
#import <Cocoa/Cocoa.h>
#import <FlutterMacOS/FlutterMacOS.h>
#import <objc/runtime.h>
#include <cstring>
#include <string>
#include <vector>
#include "portdeck_api.h"

// The internal method of FlutterEngine this depends on, see new_engine. The check builds with other names.
#ifndef PORTDECK_SWITCHES
#define PORTDECK_SWITCHES "switches"
#endif

struct PortdeckPortlet {
  FlutterEngine* engine = nil;
  FlutterBasicMessageChannel* channel = nil;
  FlutterViewController* controller = nil;
  NSTimer* watch = nil;
  int32_t view = 0;  // the number of the open view, or 0
  int32_t views = 0;
  PortdeckMessage on_message = nullptr;
  void* context = nullptr;
  bool hears = false;
  std::vector<std::string> waiting;  // messages of the portal before the portlet hears
};

static NSString* json_of(NSDictionary* message) {
  NSData* data = [NSJSONSerialization dataWithJSONObject:message options:0 error:nil];
  return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

static NSString* text_of(const char* text) { return text == nullptr ? nil : [NSString stringWithUTF8String:text]; }

using Switches = std::vector<std::string>;
using SwitchesMethod = Switches (*)(id, SEL);
static const char kLibrary = 0;

static Switches switches(id self, SEL name) {
  Switches all = reinterpret_cast<SwitchesMethod>(class_getMethodImplementation([FlutterEngine class], name))(self, name);
  NSString* library = objc_getAssociatedObject(self, &kLibrary);
  all.push_back(std::string("--aot-shared-library-name=") + library.UTF8String);
  return all;
}

// In a release build the engine looks for compiled Dart code by a name over the whole process, and every App.framework has
// the same names: the portlet would run the code of the app. The engine has a switch for the library to look in first, but
// no public way to set it on macOS. So this makes a subclass at run time that adds it in the internal method `switches`.
// If Flutter no longer has that method, or it returns something else, the portlet must not start: it would show the app.
static FlutterEngine* new_engine(FlutterDartProject* project, NSString* library, NSString** why) {
  SEL name = sel_registerName(PORTDECK_SWITCHES);
  Method method = class_getInstanceMethod([FlutterEngine class], name);
  if (method == nullptr) {
    *why = @"this version of Flutter has no way to run a portlet's own code: FlutterEngine has no method "
           @"\"" PORTDECK_SWITCHES "\"";
    return nil;
  }
  const char* type = method_getTypeEncoding(method);
  bool same = strncmp(type, "{vector<std::", 13) == 0 && strstr(type, "string") != nullptr &&
              method_getNumberOfArguments(method) == 2;
  if (!same) {
    *why = [NSString stringWithFormat:@"this version of Flutter has no way to run a portlet's own code: the method "
                                      @"\"" PORTDECK_SWITCHES "\" of FlutterEngine has changed to %s", type];
    return nil;
  }
  // One class for each portlet library, since each brings this code anew.
  const std::string class_name = "PortdeckEngine_" + std::to_string(reinterpret_cast<uintptr_t>(&kLibrary));
  Class engine_class = objc_getClass(class_name.c_str());
  if (engine_class == nil) {
    engine_class = objc_allocateClassPair([FlutterEngine class], class_name.c_str(), 0);
    class_addMethod(engine_class, name, reinterpret_cast<IMP>(switches), type);
    objc_registerClassPair(engine_class);
  }
  FlutterEngine* engine = [[engine_class alloc] initWithName:@"portdeck.portlet" project:project allowHeadlessExecution:YES];
  objc_setAssociatedObject(engine, &kLibrary, library, OBJC_ASSOCIATION_COPY);
  return engine;
}

static void tell(PortdeckPortlet* p, NSDictionary* message) { p->on_message(p->context, json_of(message).UTF8String); }

static void send(PortdeckPortlet* p, const char* json) {
  if (p->hears) [p->channel sendMessage:text_of(json)];
  else p->waiting.emplace_back(json);
}

static void heard(PortdeckPortlet* p, NSString* json) {
  if (json.length == 0) return;
  if (!p->hears) {
    id message = [NSJSONSerialization JSONObjectWithData:[json dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    if ([message isKindOfClass:[NSDictionary class]] && [message[@"type"] isEqual:@"ready"]) {
      p->hears = true;
      for (auto& each : p->waiting) send(p, each.c_str());
      p->waiting.clear();
    }
  }
  p->on_message(p->context, json.UTF8String);
}

static void close_view(PortdeckPortlet* p, int32_t view) {
  if (view == 0 || view != p->view) return;
  [p->watch invalidate];
  p->watch = nil;
  [p->controller.view removeFromSuperview];
  p->engine.viewController = nil;
  p->controller = nil;
  p->view = 0;
}

static void close_portlet(PortdeckPortlet* p) {
  close_view(p, p->view);
  [p->channel setMessageHandler:nil];
  [p->engine shutDownEngine];
  delete p;
}

static PortdeckPortlet* create(const char* folder, const char* data_folder, PortdeckMessage on_message, void* context) {
  auto failed = [&](NSString* why) -> PortdeckPortlet* {
    on_message(context, json_of(@{@"type" : @"failed", @"reason" : why}).UTF8String);
    return nullptr;
  };
  NSString* at = text_of(folder);
  NSBundle* bundle = [NSBundle bundleWithPath:[at stringByAppendingPathComponent:@"App.framework"]];
  if (bundle == nil || [bundle pathForResource:@"flutter_assets" ofType:@""] == nil) {
    return failed(@"the portlet lacks App.framework or the flutter_assets in it");
  }
  FlutterDartProject* project = [[FlutterDartProject alloc] initWithPrecompiledDartBundle:bundle];
  project.dartEntrypointArguments = @[ at, text_of(data_folder) ?: @"" ];
  NSString* why = nil;
  FlutterEngine* engine = new_engine(project, bundle.executablePath, &why);
  if (engine == nil) return failed(why);

  auto* p = new PortdeckPortlet();
  p->on_message = on_message;
  p->context = context;
  p->engine = engine;
  p->channel = [FlutterBasicMessageChannel messageChannelWithName:@"portdeck/portal"
                                                  binaryMessenger:engine.binaryMessenger
                                                            codec:[FlutterStringCodec sharedInstance]];
  [p->channel setMessageHandler:^(id message, FlutterReply reply) {
    reply(nil);
    heard(p, message);
  }];
  if (![engine runWithEntrypoint:nil]) {
    close_portlet(p);
    return failed(@"the engine of the portlet did not start");
  }
  return p;
}

static int32_t open_view(PortdeckPortlet* p, const char* kind, const char* address, void* parent) {
  if (p->view != 0 || parent == nullptr) return 0;
  NSView* box = (__bridge NSView*)parent;
  const int32_t number = p->view = ++p->views;
  NSMutableDictionary* message = [@{@"type" : @"view", @"kind" : text_of(kind)} mutableCopy];
  message[@"address"] = text_of(address);
  send(p, json_of(message).UTF8String);
  p->controller = [[FlutterViewController alloc] initWithEngine:p->engine nibName:nil bundle:nil];
  // Black by default, which would flash up before the first picture.
  p->controller.backgroundColor = NSColor.clearColor;
  NSView* view = p->controller.view;
  view.frame = box.bounds;
  view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
  [box addSubview:view];
  // Flutter tells nobody of a first picture. With it the view's layer gets its first sublayer.
  CALayer* layer = view.subviews.firstObject.layer;
  p->watch = [NSTimer timerWithTimeInterval:0.002
                                    repeats:YES
                                      block:^(NSTimer* timer) {
                                        if (layer.sublayers.count == 0) return;
                                        [timer invalidate];
                                        tell(p, @{@"type" : @"drawn", @"view" : @(number)});
                                      }];
  [NSRunLoop.mainRunLoop addTimer:p->watch forMode:NSRunLoopCommonModes];
  return number;
}

// The view also follows its parent by itself.
static void resize_view(PortdeckPortlet* p, int32_t view, int32_t width, int32_t height) {
  if (view != 0 && view == p->view) p->controller.view.frame = NSMakeRect(0, 0, width, height);
}

extern "C" __attribute__((visibility("default"))) const PortdeckApi* portdeck_portlet_api(void) {
  static const PortdeckApi api = {PORTDECK_API_VERSION, create, open_view, resize_view, close_view, send, close_portlet};
  return &api;
}
