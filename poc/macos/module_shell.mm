// The native side of a module drawn by Flutter on macOS: an engine and a view of its own, over the module's own
// App.framework. The view is a child of the NSView the host gives. FlutterMacOS.framework is the host's, loaded once.
#import <Cocoa/Cocoa.h>
#import <FlutterMacOS/FlutterMacOS.h>
#import <objc/runtime.h>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <vector>
#include "module_api.h"

struct PocModule {
  FlutterEngine* engine = nil;
  FlutterViewController* controller = nil;
  FlutterBasicMessageChannel* channel = nil;
  NSTimer* watch = nil;
  PocModuleMessage on_message = nullptr;
  void* context = nullptr;
  bool started = false;
  std::vector<std::string> waiting;  // messages of the host before the module's Dart code listens
};

using Clock = std::chrono::steady_clock;

// How long each part of the start took, into the file POC_LOG names.
static void took(const char* what, Clock::time_point& since) {
  const char* at = getenv("POC_LOG");
  FILE* file = at ? fopen(at, "a") : nullptr;
  if (file) {
    fprintf(file, "POC   %s: %.1f ms\n", what, std::chrono::duration<double, std::milli>(Clock::now() - since).count());
    fclose(file);
  }
  since = Clock::now();
}

// In a release build the engine looks for compiled Dart code by a symbol name over the whole process, and every
// App.framework carries the same names: a module would run the host's code. The engine has a switch that names the
// library to look in first, but on macOS no public way to set it. So the engine here is of a subclass, made at run
// time, whose `switches` (a method of the framework that is not public) gives it.
// POC_CODE=plain uses the public interface alone, to see the difference.
static const char kLibrary = 0;

static std::vector<std::string> switches(id self, SEL) {
  NSString* library = objc_getAssociatedObject(self, &kLibrary);
  return {std::string("--aot-shared-library-name=") + library.UTF8String};
}

static FlutterEngine* new_engine(FlutterDartProject* project, NSString* library) {
  Class type = [FlutterEngine class];
  const char* asked = getenv("POC_CODE");
  if (asked == nullptr || strcmp(asked, "plain") != 0) {
    SEL method = NSSelectorFromString(@"switches");
    if (![FlutterEngine instancesRespondToSelector:method]) return nil;
    // One class per module library, since each brings this code anew.
    NSString* name = [NSString stringWithFormat:@"PocModuleEngine_%p", (const void*)&kLibrary];
    type = objc_getClass(name.UTF8String);
    if (type == nil) {
      type = objc_allocateClassPair([FlutterEngine class], name.UTF8String, 0);
      class_addMethod(type, method, reinterpret_cast<IMP>(switches), "v@:");
      objc_registerClassPair(type);
    }
  }
  FlutterEngine* engine = [[type alloc] initWithName:@"poc.module" project:project allowHeadlessExecution:YES];
  objc_setAssociatedObject(engine, &kLibrary, library, OBJC_ASSOCIATION_COPY);
  return engine;
}

static bool running(FlutterEngine* engine) { return [[engine valueForKey:@"running"] boolValue]; }

static void failed(PocModuleMessage on_message, void* context, const char* reason) {
  std::string json = std::string("{\"type\":\"failed\",\"reason\":\"") + reason + "\"}";
  on_message(context, json.c_str());
}

static void post(PocModule* m, const std::string& json) {
  [m->channel sendMessage:[NSString stringWithUTF8String:json.c_str()]];
}

static void heard(PocModule* m, NSString* json) {
  if ([json isEqualToString:@"{\"type\":\"listening\"}"]) {
    m->started = true;
    for (auto& each : m->waiting) post(m, each);
    m->waiting.clear();
  } else if (json.length > 0) {
    m->on_message(m->context, json.UTF8String);
  }
}

static void close_module(PocModule* m) {
  [m->watch invalidate];
  [m->channel setMessageHandler:nil];
  [m->controller.view removeFromSuperview];
  m->engine.viewController = nil;
  [m->engine shutDownEngine];
  delete m;
}

static PocModule* create(void* parent, const char* directory, PocModuleMessage on_message, void* context) {
  auto since = Clock::now();
  NSView* box = (__bridge NSView*)parent;
  NSString* folder = [NSString stringWithUTF8String:directory];
  NSBundle* bundle = [NSBundle bundleWithPath:[folder stringByAppendingPathComponent:@"App.framework"]];
  if (bundle == nil || [bundle pathForResource:@"flutter_assets" ofType:@""] == nil) {
    failed(on_message, context, "the module lacks App.framework or its flutter_assets");
    return nullptr;
  }
  FlutterDartProject* project = [[FlutterDartProject alloc] initWithPrecompiledDartBundle:bundle];
  project.dartEntrypointArguments = @[ folder ];  // main() of the module gets its folder
  FlutterEngine* engine = new_engine(project, bundle.executablePath);
  if (engine == nil) {
    failed(on_message, context, "this Flutter has no way to name a module's compiled code");
    return nullptr;
  }
  took("engine created", since);
  auto* m = new PocModule();
  m->on_message = on_message;
  m->context = context;
  m->engine = engine;
  m->channel = [FlutterBasicMessageChannel messageChannelWithName:@"poc/host"
                                                  binaryMessenger:engine.binaryMessenger
                                                            codec:[FlutterStringCodec sharedInstance]];
  [m->channel setMessageHandler:^(id message, FlutterReply reply) {
    reply(nil);
    heard(m, message);
  }];
  // Without a parent the module runs headless: an engine without a view, for one that only sends and answers messages.
  if (box == nil) {
    if (![engine runWithEntrypoint:nil]) {
      failed(on_message, context, "the engine did not start");
      close_module(m);
      return nullptr;
    }
    took("engine started without a view", since);
    return m;
  }
  m->controller = [[FlutterViewController alloc] initWithEngine:engine nibName:nil bundle:nil];
  NSView* view = m->controller.view;
  view.frame = box.bounds;
  view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
  // Entering a window starts the engine; where AppKit does not do that by itself, the next line does.
  [box addSubview:view];
  if (!running(engine)) [engine runWithEntrypoint:nil];
  if (!running(engine)) {
    failed(on_message, context, "the engine did not start");
    close_module(m);
    return nullptr;
  }
  took("engine started with its view", since);
  // The framework tells nobody of a first frame. The view's layer gets its first sublayer with the first picture.
  CALayer* layer = view.subviews.firstObject.layer;
  m->watch = [NSTimer timerWithTimeInterval:0.002
                                    repeats:YES
                                      block:^(NSTimer* timer) {
                                        if (layer.sublayers.count == 0) return;
                                        [timer invalidate];
                                        m->on_message(m->context, "{\"type\":\"ready\"}");
                                      }];
  [NSRunLoop.mainRunLoop addTimer:m->watch forMode:NSRunLoopCommonModes];
  return m;
}

// The view follows its parent by its autoresizing mask.
static void resize(PocModule*, int32_t, int32_t) {}

static void send(PocModule* m, const char* json) {
  if (m->started) post(m, json);
  else m->waiting.emplace_back(json);
}

extern "C" __attribute__((visibility("default"))) const PocModuleApi* poc_module_api(void) {
  static const PocModuleApi api = {POC_MODULE_API_VERSION, create, resize, send, close_module};
  return &api;
}
