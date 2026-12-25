// Loads built portlets as an app does and checks what they answer.
// usage: host <portlet one> <portlet two>
#include <flutter_windows.h>
#include <windows.h>
#include <cstdio>
#include <functional>
#include <string>
#include <vector>
#include "../../macos/portdeck_api.h"

struct Loaded {
  std::vector<std::string> heard;
  const PortdeckApi* api = nullptr;
  PortdeckPortlet* portlet = nullptr;
};

static int faults = 0;

static bool until(const std::function<bool()>& done) {
  const ULONGLONG end = GetTickCount64() + 8000;
  while (!done()) {
    if (GetTickCount64() > end) return false;
    MsgWaitForMultipleObjects(0, nullptr, FALSE, 10, QS_ALLINPUT);
    MSG message;
    while (PeekMessageW(&message, nullptr, 0, 0, PM_REMOVE)) {
      TranslateMessage(&message);
      DispatchMessageW(&message);
    }
  }
  return true;
}

static void check(const char* what, bool good) {
  printf("%s  %s\n", good ? "ok   " : "FAULT", what);
  fflush(stdout);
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
  HMODULE handle = LoadLibraryA(library.c_str());
  auto entry = handle ? reinterpret_cast<PortdeckEntry>(GetProcAddress(handle, PORTDECK_ENTRY)) : nullptr;
  if (!entry) {
    printf("%s: error %lu\n", library.c_str(), GetLastError());
    return;
  }
  l.api = entry();
  l.portlet = l.api->create(folder.c_str(), "C:/data of it", [](void* context, const char* json) {
    static_cast<Loaded*>(context)->heard.push_back(json);
  }, &l);
}

static HWND box(HWND window, int left) {
  return CreateWindowExW(0, L"STATIC", L"", WS_CHILD | WS_VISIBLE | WS_CLIPCHILDREN, left, 0, 400, 300, window, nullptr,
                         nullptr, nullptr);
}

int main(int count, char** arguments) {
  if (count != 3) return 2;
  CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
  const std::string one_folder = arguments[1], two_folder = arguments[2];

  // The app's own Dart code is in the process first, as in a real app.
  FlutterDesktopEngineProperties properties = {};
  properties.assets_path = L"data\\flutter_assets";
  properties.icu_data_path = L"data\\icudtl.dat";
  properties.aot_library_path = L"data\\app.so";
  properties.impeller_switch = DisabledImpeller;
  FlutterDesktopEngineRef own = FlutterDesktopEngineCreate(&properties);
  check("the app's own engine runs", FlutterDesktopEngineRun(own, nullptr));

  Loaded empty, one, two;
  load(empty, "C:\\Windows", two_folder + "\\module.dll");
  check("without app.so it does not start and says why", !empty.portlet && has(empty, {"\"failed\"", "lacks app.so"}));

  load(one, one_folder, one_folder + "\\module.dll");
  load(two, two_folder, two_folder + "\\module.dll");
  if (!one.portlet || !two.portlet) {
    check("both portlets start", false);
    return 1;
  }
  // Sent before the portlet hears: it must wait.
  one.api->send(one.portlet, "{\"type\":\"list\",\"name\":\"a\"}");
  two.api->send(two.portlet, "{\"type\":\"list\",\"name\":\"a\"}");
  check("one answers without a view, with its own code", until([&] { return has(one, {"items", "\"who\":\"one\""}); }));
  check("two answers without a view, with its own code", until([&] { return has(two, {"items", "\"who\":\"two\""}); }));
  check("it knows its folders", has(one, {one_folder.substr(one_folder.find_last_of('\\') + 1), "C:/data of it"}));

  HWND window = CreateWindowExW(0, L"STATIC", L"check", WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN, 100, 100, 820, 340, nullptr,
                                nullptr, nullptr, nullptr);
  HWND left = box(window, 0), right = box(window, 400);
  ShowWindow(window, SW_SHOWNOACTIVATE);

  const int32_t first = one.api->open_view(one.portlet, "page", "probe:7", left);
  const int32_t other = two.api->open_view(two.portlet, "page", "probe:8", right);
  check("a view opened later draws", first == 1 && until([&] { return has(one, {"\"drawn\"", "\"view\":1"}); }));
  check("so does the one of the other portlet", other == 1 && until([&] { return has(two, {"\"drawn\""}); }));
  check("the portlet knows what to show", until([&] { return has(one, {"place", "one: page probe:7"}); }) &&
                                              until([&] { return has(two, {"place", "two: page probe:8"}); }));
  check("a second view at the same time is refused", one.api->open_view(one.portlet, "help", nullptr, right) == 0);
  one.api->resize_view(one.portlet, first, 300, 200);
  RECT size = {};
  GetClientRect(GetWindow(left, GW_CHILD), &size);
  check("a view takes its size", size.right == 300 && size.bottom == 200);

  check("no portlet ran the code of the app", !has(one, {"\"host\""}) && !has(two, {"\"host\""}));
  one.api->close_view(one.portlet, first);
  check("a closed view is gone", GetWindow(left, GW_CHILD) == nullptr);
  one.heard.clear();
  one.api->send(one.portlet, "{\"type\":\"list\",\"name\":\"b\"}");
  check("without its view the portlet goes on", until([&] { return has(one, {"items", "\"b\""}); }));
  const int32_t again = one.api->open_view(one.portlet, "settings", nullptr, left);
  check("another view can be opened", again == 2 && until([&] { return has(one, {"\"drawn\"", "\"view\":2"}); }) &&
                                          until([&] { return has(one, {"place", "one: settings null"}); }));
  GetClientRect(GetWindow(left, GW_CHILD), &size);
  check("and fills its place", size.right == 400 && size.bottom == 300);

  one.api->close(one.portlet);
  two.api->close(two.portlet);
  FlutterDesktopEngineDestroy(own);
  check("both close", true);
  printf(faults == 0 ? "All good.\n" : "%d faults.\n", faults);
  return faults == 0 ? 0 : 1;
}
