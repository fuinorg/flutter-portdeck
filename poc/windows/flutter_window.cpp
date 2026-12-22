#include "flutter_window.h"
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <algorithm>
#include <cstdio>
#include <optional>

using flutter::EncodableMap;
using flutter::EncodableValue;

static LONGLONG Now() {  // in microseconds
  LARGE_INTEGER at, per;
  QueryPerformanceCounter(&at);
  QueryPerformanceFrequency(&per);
  return at.QuadPart * 1000000 / per.QuadPart;
}

static bool Set(const char* name) { return GetEnvironmentVariableA(name, nullptr, 0) != 0; }

static void Log(const std::string& line) {
  char at[1024];
  DWORD n = GetEnvironmentVariableA("POC_LOG", at, sizeof at);
  FILE* file = nullptr;
  if (n == 0 || n >= sizeof at || fopen_s(&file, at, "a") != 0) return;
  fprintf(file, "POC %s\n", line.c_str());
  fclose(file);
}

static std::string Millis(LONGLONG micros) {
  char text[32];
  snprintf(text, sizeof text, "%.1f", micros / 1000.0);
  return text;
}

static std::wstring WidePath(std::string text) {
  std::replace(text.begin(), text.end(), '/', '\\');
  int n = MultiByteToWideChar(CP_UTF8, 0, text.data(), (int)text.size(), nullptr, 0);
  std::wstring out(n, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), (int)text.size(), out.data(), n);
  return out;
}

// The window around a module: it hands the keyboard focus on to the module's own window.
static LRESULT CALLBACK BoxProc(HWND box, UINT message, WPARAM wparam, LPARAM lparam) {
  HWND view = GetWindow(box, GW_CHILD);
  if (message == WM_SETFOCUS && view) {
    SetFocus(view);
    return 0;
  }
  if (message == WM_MOUSEACTIVATE && view && !Set("POC_NO_FOCUS")) {
    if (GetFocus() != view) SetFocus(view);
    return MA_ACTIVATE;
  }
  return DefWindowProcW(box, message, wparam, lparam);
}

void FlutterWindow::Tell(const char* method, const std::string& id, const std::string& text) {
  if (!channel_) return;
  channel_->InvokeMethod(method, std::make_unique<EncodableValue>(EncodableMap{
                                     {EncodableValue("id"), EncodableValue(id)},
                                     {EncodableValue("text"), EncodableValue(text)}}));
}

void FlutterWindow::OnModuleMessage(void* context, const char* json) {
  auto* l = static_cast<Loaded*>(context);
  if (strcmp(json, "{\"type\":\"ready\"}") == 0) {
    std::string took = Millis(Now() - l->began);
    Log("first frame of " + l->id + " after " + took + " ms");
    l->host->Tell("ready", l->id, took);
    return;
  }
  l->host->Tell("message", l->id, json);
}

std::string FlutterWindow::Load(const std::string& id, const std::string& directory, const std::string& library) {
  LONGLONG began = Now();
  HMODULE handle = LoadLibraryExW(WidePath(library).c_str(), nullptr,
                                  LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
  if (!handle) return "the library cannot be loaded, Windows error " + std::to_string(GetLastError());
  auto entry = reinterpret_cast<PocModuleEntry>(GetProcAddress(handle, POC_MODULE_ENTRY));
  const PocModuleApi* api = entry ? entry() : nullptr;
  if (!api || api->api_version != POC_MODULE_API_VERSION) {
    FreeLibrary(handle);
    return "the library is no module of this host's API version";
  }
  auto* l = new Loaded{this, id, nullptr, handle, nullptr, api, began};
  static bool registered = false;
  if (!registered) {
    WNDCLASSW box = {};
    box.lpfnWndProc = BoxProc;
    box.hInstance = GetModuleHandle(nullptr);
    box.lpszClassName = L"POC_MODULE_BOX";
    box.hCursor = LoadCursor(nullptr, IDC_ARROW);
    registered = RegisterClassW(&box) != 0;
  }
  l->box = CreateWindowExW(0, L"POC_MODULE_BOX", L"", WS_CHILD | WS_CLIPCHILDREN | WS_CLIPSIBLINGS, 0, 0, 1, 1,
                           GetHandle(), nullptr, GetModuleHandle(nullptr), nullptr);
  loaded_[id] = l;
  Place();
  std::string native = directory;
  std::replace(native.begin(), native.end(), '/', '\\');
  l->module = api->create(l->box, native.c_str(), OnModuleMessage, l);
  Log("create of " + id + " returned after " + Millis(Now() - began) + " ms");
  if (!l->module) {
    loaded_.erase(id);
    DestroyWindow(l->box);
    FreeLibrary(handle);
    delete l;
    return "the module did not start";
  }
  return "";
}

void FlutterWindow::Place() {
  double scale = FlutterDesktopGetDpiForHWND(GetHandle()) / 96.0;
  RECT area = GetClientArea();
  int x = (int)(left_ * scale), y = (int)(top_ * scale);
  int w = (std::max)(1, (int)(area.right - x - right_ * scale)), h = (std::max)(1, (int)(area.bottom - y - bottom_ * scale));
  for (auto& [id, l] : loaded_) {
    SetWindowPos(l->box, HWND_TOP, x, y, w, h, SWP_NOACTIVATE);
    if (l->module) l->api->resize(l->module, w, h);
  }
}

void FlutterWindow::ShowOnly(const std::string& id) {
  for (auto& [each, l] : loaded_) ShowWindow(l->box, each == id ? SW_SHOW : SW_HIDE);
  auto it = loaded_.find(id);
  SetFocus(it != loaded_.end() ? it->second->box : view_);
}

void FlutterWindow::Close(std::string id) {
  auto it = loaded_.find(id);
  if (it == loaded_.end()) return;
  Loaded* l = it->second;
  loaded_.erase(it);
  l->api->close(l->module);
  DestroyWindow(l->box);
  // Without this Windows keeps the module's file locked until the host ends.
  if (!Set("POC_KEEP_LIBRARY")) FreeLibrary(l->library);
  delete l;
  Log("closed " + id);
}

void FlutterWindow::Called(const flutter::MethodCall<EncodableValue>& call,
                           std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  const auto* args = std::get_if<EncodableMap>(call.arguments());
  auto text = [&](const char* key) { return std::get<std::string>(args->at(EncodableValue(key))); };
  auto number = [&](const char* key) { return std::get<double>(args->at(EncodableValue(key))); };
  const std::string& method = call.method_name();
  if (method == "load") {
    std::string why = Load(text("id"), text("directory"), text("library"));
    if (!why.empty()) {
      Log("load failed: " + why);
      result->Error("module", why);
      return;
    }
  } else if (method == "show") {
    ShowOnly(text("id"));
  } else if (method == "send") {
    auto it = loaded_.find(text("id"));
    if (it != loaded_.end()) it->second->api->send(it->second->module, text("json").c_str());
  } else if (method == "close") {
    Close(text("id"));
    SetFocus(view_);
  } else if (method == "insets") {
    left_ = number("left"), top_ = number("top"), right_ = number("right"), bottom_ = number("bottom");
    Place();
  } else {
    result->NotImplemented();
    return;
  }
  result->Success();
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) return false;
  RECT frame = GetClientArea();
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(frame.right - frame.left,
                                                                         frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) return false;
  channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      flutter_controller_->engine()->messenger(), "poc/modules", &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler([this](const auto& call, auto result) { Called(call, std::move(result)); });
  view_ = flutter_controller_->view()->GetNativeWindow();
  // The host's own picture leaves out what a module's window covers.
  SetWindowLongPtr(view_, GWL_STYLE, GetWindowLongPtr(view_, GWL_STYLE) | WS_CLIPSIBLINGS);
  SetChildContent(view_);
  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    Log("host's first frame");
    Show();
  });
  flutter_controller_->ForceRedraw();
  return true;
}

void FlutterWindow::OnDestroy() {
  channel_ = nullptr;
  while (!loaded_.empty()) Close(loaded_.begin()->first);
  flutter_controller_ = nullptr;
  Win32Window::OnDestroy();
}

LRESULT FlutterWindow::MessageHandler(HWND hwnd, UINT const message, WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (flutter_controller_) {
    std::optional<LRESULT> result = flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam, lparam);
    if (result) return *result;
  }
  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
    case WM_ACTIVATE:  // the focus comes back to where it was, the host's view or a module
      if (LOWORD(wparam) == WA_INACTIVE) {
        HWND focus = GetFocus();
        if (focus && IsChild(hwnd, focus)) last_focus_ = focus;
      } else {
        SetFocus(last_focus_ && IsWindowVisible(last_focus_) ? last_focus_ : view_);
      }
      return 0;
    case WM_MOUSEACTIVATE: {  // a click into the host's own view; a module's box answers for itself
      POINT at;
      GetCursorPos(&at);
      if (WindowFromPoint(at) == view_ && !Set("POC_NO_FOCUS") && GetFocus() != view_) SetFocus(view_);
      break;
    }
    case WM_SIZE: {
      LRESULT done = Win32Window::MessageHandler(hwnd, message, wparam, lparam);
      Place();
      return done;
    }
  }
  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
