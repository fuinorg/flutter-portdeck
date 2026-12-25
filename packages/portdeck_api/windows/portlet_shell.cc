// The native side of a portlet on Windows: a Flutter engine of its own over the portlet's own app.so, and at most one view.
// The build compiles it once for each portlet. flutter_windows.dll is the app's, loaded once for all.
#include <flutter_windows.h>
#include <windows.h>
#include <cstdio>
#include <string>
#include <vector>
#include "../macos/portdeck_api.h"

struct PortdeckPortlet {
  FlutterDesktopEngineRef engine = nullptr;
  FlutterDesktopMessengerRef messenger = nullptr;
  // Made with the first view and kept until the end, see close_view. It owns the engine from then on.
  FlutterDesktopViewControllerRef controller = nullptr;
  HWND window = nullptr;
  int32_t view = 0;  // the number of the open view, or 0
  int32_t views = 0;
  PortdeckMessage on_message = nullptr;
  void* context = nullptr;
  bool hears = false;
  std::vector<std::string> waiting;  // messages of the portal before the portlet hears
};

static const char kChannel[] = "portdeck/portal";

static std::wstring wide(const std::string& text) {
  const int size = static_cast<int>(text.size());
  std::wstring out(MultiByteToWideChar(CP_UTF8, 0, text.data(), size, nullptr, 0), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), size, out.data(), static_cast<int>(out.size()));
  return out;
}

static std::string quoted(const std::string& text) {
  std::string out = "\"";
  for (const char each : text) {
    if (each == '"' || each == '\\') out += '\\';
    if (static_cast<unsigned char>(each) < 0x20) {
      char code[8];
      snprintf(code, sizeof code, "\\u%04x", each);
      out += code;
    } else {
      out += each;
    }
  }
  return out + '"';
}

static bool exists(const std::wstring& path) { return GetFileAttributesW(path.c_str()) != INVALID_FILE_ATTRIBUTES; }

static void send(PortdeckPortlet* p, const char* json) {
  if (p->engine == nullptr) return;
  if (p->hears) FlutterDesktopMessengerSend(p->messenger, kChannel, reinterpret_cast<const uint8_t*>(json), strlen(json));
  else p->waiting.emplace_back(json);
}

static void heard(FlutterDesktopMessengerRef messenger, const FlutterDesktopMessage* message, void* data) {
  auto* p = static_cast<PortdeckPortlet*>(data);
  const std::string json(reinterpret_cast<const char*>(message->message), message->message_size);
  if (message->response_handle) FlutterDesktopMessengerSendResponse(messenger, message->response_handle, nullptr, 0);
  if (json.empty()) return;
  // As `PortalLink.ready` of this same package writes it.
  if (!p->hears && json == "{\"type\":\"ready\"}") {
    p->hears = true;
    for (auto& each : p->waiting) send(p, each.c_str());
    p->waiting.clear();
  }
  p->on_message(p->context, json.c_str());
}

// Flutter makes the picture of an app for its first view alone: a second one would stay empty. So the window is not destroyed but
// goes back to where Flutter made it, a place nobody sees, and the next view gets it again.
static void close_view(PortdeckPortlet* p, int32_t view) {
  if (view == 0 || view != p->view) return;
  p->view = 0;
  ShowWindow(p->window, SW_HIDE);
  SetParent(p->window, HWND_MESSAGE);
}

static void close_portlet(PortdeckPortlet* p) {
  close_view(p, p->view);
  if (p->engine) FlutterDesktopMessengerSetCallback(p->messenger, kChannel, nullptr, nullptr);
  if (p->controller) FlutterDesktopViewControllerDestroy(p->controller);
  else if (p->engine) FlutterDesktopEngineDestroy(p->engine);
  delete p;
}

static PortdeckPortlet* create(const char* folder, const char* data_folder, PortdeckMessage on_message, void* context) {
  auto failed = [&](const char* why) -> PortdeckPortlet* {
    on_message(context, ("{\"type\":\"failed\",\"reason\":" + quoted(why) + "}").c_str());
    return nullptr;
  };
  const std::wstring at = wide(folder), app = at + L"\\app.so", assets = at + L"\\flutter_assets";
  if (!exists(app) || !exists(assets)) return failed("the portlet lacks app.so or flutter_assets");
  FlutterDesktopEngineProperties properties = {};
  properties.assets_path = assets.c_str();
  properties.aot_library_path = app.c_str();
  // The app's; Flutter looks for it beside the program.
  properties.icu_data_path = L"data\\icudtl.dat";
  const char* arguments[] = {folder, data_folder ? data_folder : ""};
  properties.dart_entrypoint_argc = 2;
  properties.dart_entrypoint_argv = arguments;
  // With Impeller, the default, the window stands still for seconds while a portlet loads.
  properties.impeller_switch = DisabledImpeller;
  FlutterDesktopEngineRef engine = FlutterDesktopEngineCreate(&properties);
  if (engine == nullptr) return failed("the engine of the portlet cannot be made");

  auto* p = new PortdeckPortlet();
  p->on_message = on_message;
  p->context = context;
  p->engine = engine;
  p->messenger = FlutterDesktopEngineGetMessenger(engine);
  FlutterDesktopMessengerSetCallback(p->messenger, kChannel, heard, p);
  if (!FlutterDesktopEngineRun(engine, nullptr)) {
    close_portlet(p);
    return failed("the engine of the portlet did not start");
  }
  return p;
}

struct Opening {
  PortdeckPortlet* portlet;
  int32_t view;
};

static void drawn(void* data) {
  auto* opening = static_cast<Opening*>(data);
  PortdeckPortlet* p = opening->portlet;
  if (p->view == opening->view) {
    p->on_message(p->context, ("{\"type\":\"drawn\",\"view\":" + std::to_string(p->view) + "}").c_str());
  }
  delete opening;
}

static int32_t open_view(PortdeckPortlet* p, const char* kind, const char* address, void* parent) {
  if (p->view != 0 || parent == nullptr || p->engine == nullptr) return 0;
  HWND box = static_cast<HWND>(parent);
  RECT area;
  GetClientRect(box, &area);
  std::string message = "{\"type\":\"view\",\"kind\":" + quoted(kind);
  if (address) message += ",\"address\":" + quoted(address);
  send(p, (message + "}").c_str());
  if (p->controller == nullptr) {
    p->controller = FlutterDesktopViewControllerCreate(area.right, area.bottom, p->engine);
    if (p->controller == nullptr) {
      p->engine = nullptr;  // Flutter has destroyed it.
      p->on_message(p->context, "{\"type\":\"failed\",\"reason\":\"the view of the portlet cannot be made\"}");
      return 0;
    }
    p->window = FlutterDesktopViewGetHWND(FlutterDesktopViewControllerGetView(p->controller));
  }
  const int32_t number = p->view = ++p->views;
  SetParent(p->window, box);
  SetWindowPos(p->window, HWND_TOP, 0, 0, area.right, area.bottom, SWP_NOACTIVATE | SWP_SHOWWINDOW);
  FlutterDesktopEngineSetNextFrameCallback(p->engine, drawn, new Opening{p, number});
  // Makes sure that a picture is still to come.
  FlutterDesktopViewControllerForceRedraw(p->controller);
  return number;
}

static void resize_view(PortdeckPortlet* p, int32_t view, int32_t width, int32_t height) {
  if (view != 0 && view == p->view) MoveWindow(p->window, 0, 0, width, height, TRUE);
}

extern "C" __declspec(dllexport) const PortdeckApi* portdeck_portlet_api(void) {
  static const PortdeckApi api = {PORTDECK_API_VERSION, create, open_view, resize_view, close_view, send, close_portlet};
  return &api;
}
