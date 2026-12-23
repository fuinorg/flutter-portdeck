// Loads built portlets as an app does and checks what they answer.
// usage: host <portlet one> <portlet two> <library without the method> <library with a changed method>
#import <Cocoa/Cocoa.h>
#import <FlutterMacOS/FlutterMacOS.h>
#include <dlfcn.h>
#include <cstdio>
#include <functional>
#include <string>
#include <vector>
#include "../portdeck_api.h"

struct Loaded {
  std::vector<std::string> heard;
  const PortdeckApi* api = nullptr;
  PortdeckPortlet* portlet = nullptr;
};

static int faults = 0;

static bool until(const std::function<bool()>& done) {
  NSDate* end = [NSDate dateWithTimeIntervalSinceNow:8];
  while (!done()) {
    if (end.timeIntervalSinceNow < 0) return false;
    [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
  }
  return true;
}

static void check(const char* what, bool good) {
  printf("%s  %s\n", good ? "ok   " : "FAULT", what);
  if (!good) faults++;
}

static bool has(const Loaded& l, std::vector<std::string> parts) {
  for (auto& each : l.heard) {
    bool all = true;
    for (auto& part : parts) all = all && each.find(part) != std::string::npos;
    if (all) return true;
  }
  return false;
}

static void load(Loaded& l, const std::string& folder, const std::string& library) {
  void* handle = dlopen(library.c_str(), RTLD_NOW | RTLD_LOCAL);
  auto entry = handle ? reinterpret_cast<PortdeckEntry>(dlsym(handle, PORTDECK_ENTRY)) : nullptr;
  if (!entry) {
    printf("%s\n", dlerror());
    return;
  }
  l.api = entry();
  l.portlet = l.api->create(folder.c_str(), "/tmp/data of it", [](void* context, const char* json) {
    static_cast<Loaded*>(context)->heard.push_back(json);
  }, &l);
}

int main(int count, char** arguments) {
  @autoreleasepool {
    if (count != 5) return 2;
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    const std::string one_folder = arguments[1], two_folder = arguments[2];

    // The app's own Dart code is in the process first, as in a real app.
    FlutterEngine* own = [[FlutterEngine alloc] initWithName:@"host" project:nil allowHeadlessExecution:YES];
    check("the app's own engine runs", [own runWithEntrypoint:nil]);

    Loaded gone, changed, one, two;
    load(gone, one_folder, arguments[3]);
    check("without the internal method it does not start and says why",
          gone.api && !gone.portlet && has(gone, {"\"failed\"", "no way to run a portlet's own code", "has no method"}));
    load(changed, one_folder, arguments[4]);
    check("with a changed internal method it does not start and says why",
          changed.api && !changed.portlet && has(changed, {"\"failed\"", "has changed to @"}));
    Loaded empty;
    load(empty, "/tmp", two_folder + "/module.dylib");
    check("without App.framework it does not start and says why", !empty.portlet && has(empty, {"lacks App.framework"}));

    load(one, one_folder, one_folder + "/module.dylib");
    load(two, two_folder, two_folder + "/module.dylib");
    if (!one.portlet || !two.portlet) {
      check("both portlets start", false);
      return 1;
    }
    // Sent before the portlet hears: it must wait.
    one.api->send(one.portlet, "{\"type\":\"list\",\"name\":\"a\"}");
    two.api->send(two.portlet, "{\"type\":\"list\",\"name\":\"a\"}");
    check("one answers without a view, with its own code", until([&] { return has(one, {"items", "\"who\":\"one\""}); }));
    check("two answers without a view, with its own code", until([&] { return has(two, {"items", "\"who\":\"two\""}); }));
    check("it knows its folders", has(one, {one_folder, "/tmp/data of it"}));

    NSWindow* window = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 800, 300)
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    window.releasedWhenClosed = NO;
    NSView* left = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, 400, 300)];
    NSView* right = [[NSView alloc] initWithFrame:NSMakeRect(400, 0, 400, 300)];
    [window.contentView addSubview:left];
    [window.contentView addSubview:right];
    [window center];
    [window orderFrontRegardless];

    const int32_t first = one.api->open_view(one.portlet, "page", "probe:7", (__bridge void*)left);
    const int32_t other = two.api->open_view(two.portlet, "page", "probe:8", (__bridge void*)right);
    check("a view opened later draws", first == 1 && until([&] { return has(one, {"\"drawn\"", "\"view\":1"}); }));
    check("so does the one of the other portlet", other == 1 && until([&] { return has(two, {"\"drawn\""}); }));
    check("the portlet knows what to show", until([&] { return has(one, {"place", "one: page probe:7"}); }) &&
                                                until([&] { return has(two, {"place", "two: page probe:8"}); }));
    check("a second view at the same time is refused", one.api->open_view(one.portlet, "help", nullptr, (__bridge void*)right) == 0);
    one.api->resize_view(one.portlet, first, 300, 200);
    check("a view takes its size", NSEqualSizes(left.subviews.firstObject.frame.size, NSMakeSize(300, 200)));

    check("no portlet ran the code of the app", !has(one, {"\"host\""}) && !has(two, {"\"host\""}));
    one.api->close_view(one.portlet, first);
    check("a closed view is gone", left.subviews.count == 0);
    one.heard.clear();
    one.api->send(one.portlet, "{\"type\":\"list\",\"name\":\"b\"}");
    check("without its view the portlet goes on", until([&] { return has(one, {"items", "\"b\""}); }));
    const int32_t again = one.api->open_view(one.portlet, "settings", nullptr, (__bridge void*)left);
    check("another view can be opened", again == 2 && until([&] { return has(one, {"\"drawn\"", "\"view\":2"}); }) &&
                                            until([&] { return has(one, {"place", "one: settings null"}); }));

    one.api->close(one.portlet);
    two.api->close(two.portlet);
    check("both close", true);
  }
  printf(faults == 0 ? "All good.\n" : "%d faults.\n", faults);
  return faults == 0 ? 0 : 1;
}
