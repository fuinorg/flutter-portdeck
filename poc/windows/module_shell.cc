// The native side of a module drawn by Flutter on Windows: an engine and a view of its own, over the module's own
// compiled app. The view is a child window of the window the host gives.
#include <flutter_windows.h>
#include <windows.h>
#include <cstdio>
#include <string>
#include <vector>
#include "module_api.h"

struct PocModule {
  FlutterDesktopViewControllerRef controller = nullptr;
  FlutterDesktopMessengerRef messenger = nullptr;
  HWND view = nullptr;
  PocModuleMessage on_message = nullptr;
  void* context = nullptr;
  bool started = false;
  std::vector<std::string> waiting;  // messages of the host before the module's Dart code listens
};

// How long each part of the start took, into the file POC_LOG names.
static void took(const char* what, ULONGLONG& since) {
  char at[1024];
  DWORD n = GetEnvironmentVariableA("POC_LOG", at, sizeof at);
  FILE* file = nullptr;
  ULONGLONG now = GetTickCount64();
  if (n && n < sizeof at && fopen_s(&file, at, "a") == 0) {
    fprintf(file, "POC   %s: %llu ms\n", what, now - since);
    fclose(file);
  }
  since = GetTickCount64();
}

static const char kChannel[] = "poc/host";

static std::wstring wide(const std::string& text) {
  int n = MultiByteToWideChar(CP_UTF8, 0, text.data(), (int)text.size(), nullptr, 0);
  std::wstring out(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), (int)text.size(), out.data(), n);
  return out;
}

static void post(PocModule* m, const std::string& json) {
  FlutterDesktopMessengerSend(m->messenger, kChannel, reinterpret_cast<const uint8_t*>(json.data()), json.size());
}

static void heard(FlutterDesktopMessengerRef messenger, const FlutterDesktopMessage* message, void* data) {
  auto* m = static_cast<PocModule*>(data);
  std::string json(reinterpret_cast<const char*>(message->message), message->message_size);
  if (message->response_handle) FlutterDesktopMessengerSendResponse(messenger, message->response_handle, nullptr, 0);
  if (json == "{\"type\":\"listening\"}") {
    m->started = true;
    for (auto& each : m->waiting) post(m, each);
    m->waiting.clear();
    return;
  }
  if (!json.empty()) m->on_message(m->context, json.c_str());
}

static void first_frame(void* data) {
  auto* m = static_cast<PocModule*>(data);
  m->on_message(m->context, "{\"type\":\"ready\"}");
}

static PocModule* create(void* parent, const char* directory, PocModuleMessage on_message, void* context) {
  std::wstring at = wide(directory);
  std::wstring app = at + L"\\app.so", assets = at + L"\\flutter_assets", icu = at + L"\\icudtl.dat";
  if (GetFileAttributesW(app.c_str()) == INVALID_FILE_ATTRIBUTES ||
      GetFileAttributesW(assets.c_str()) == INVALID_FILE_ATTRIBUTES) {
    on_message(context, "{\"type\":\"failed\",\"reason\":\"the module lacks app.so or flutter_assets\"}");
    return nullptr;
  }
  // The character data is the host's: relative paths are looked up beside the program.
  if (GetFileAttributesW(icu.c_str()) == INVALID_FILE_ATTRIBUTES) icu = L"data\\icudtl.dat";
  FlutterDesktopEngineProperties properties = {};
  properties.assets_path = assets.c_str();
  properties.icu_data_path = icu.c_str();
  properties.aot_library_path = app.c_str();
  const char* arguments[] = {directory};  // main() of the module gets its folder
  properties.dart_entrypoint_argc = 1;
  properties.dart_entrypoint_argv = arguments;
  RECT area;
  GetClientRect(static_cast<HWND>(parent), &area);
  // Impeller, the default, compiles its shaders for seconds at every start of an engine here.
  if (!GetEnvironmentVariableA("POC_IMPELLER", nullptr, 0)) properties.impeller_switch = DisabledImpeller;
  ULONGLONG since = GetTickCount64();
  FlutterDesktopEngineRef engine = FlutterDesktopEngineCreate(&properties);
  if (engine == nullptr) return nullptr;
  took("engine created", since);
  auto* m = new PocModule();
  m->on_message = on_message;
  m->context = context;
  m->messenger = FlutterDesktopEngineGetMessenger(engine);
  FlutterDesktopMessengerSetCallback(m->messenger, kChannel, heard, m);
  // Starts the engine and owns it from here on.
  m->controller = FlutterDesktopViewControllerCreate(area.right, area.bottom, engine);
  if (m->controller == nullptr) {
    delete m;
    return nullptr;
  }
  took("engine started with its view", since);
  // Only a running engine takes this; the redraw makes sure that a frame is still to come.
  FlutterDesktopEngineSetNextFrameCallback(engine, first_frame, m);
  FlutterDesktopViewControllerForceRedraw(m->controller);
  m->view = FlutterDesktopViewGetHWND(FlutterDesktopViewControllerGetView(m->controller));
  SetParent(m->view, static_cast<HWND>(parent));
  MoveWindow(m->view, 0, 0, area.right, area.bottom, TRUE);
  ShowWindow(m->view, SW_SHOW);
  took("view placed", since);
  return m;
}

static void resize(PocModule* m, int32_t width, int32_t height) { MoveWindow(m->view, 0, 0, width, height, TRUE); }

static void send(PocModule* m, const char* json) {
  if (m->started) post(m, json);
  else m->waiting.emplace_back(json);
}

static void close_module(PocModule* m) {
  FlutterDesktopMessengerSetCallback(m->messenger, kChannel, nullptr, nullptr);
  FlutterDesktopViewControllerDestroy(m->controller);
  delete m;
}

extern "C" __declspec(dllexport) const PocModuleApi* poc_module_api(void) {
  static const PocModuleApi api = {POC_MODULE_API_VERSION, create, resize, send, close_module};
  return &api;
}
