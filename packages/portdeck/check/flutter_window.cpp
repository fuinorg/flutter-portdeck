// Takes the place of the runner's own in the check. It lets Dart click and type: the messages go to the windows as those of the
// system do, so the check needs neither the pointer nor the keyboard of the person.
#include "flutter_window.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>
#include <notificationactivationcallback.h>

#include <cmath>
#include <cstdio>
#include <functional>
#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

using flutter::EncodableList;
using flutter::EncodableValue;

static std::unique_ptr<flutter::MethodChannel<EncodableValue>> input;

// The color in the middle of the icon in the taskbar, such as "#006a6a".
static std::string Middle(HWND window) {
  ICONINFO icon = {};
  if (!GetIconInfo(reinterpret_cast<HICON>(SendMessageW(window, WM_GETICON, ICON_BIG, 0)), &icon)) return "none";
  BITMAP size = {};
  GetObjectW(icon.hbmColor, sizeof size, &size);
  HDC screen = GetDC(nullptr), dc = CreateCompatibleDC(screen);
  HGDIOBJ before = SelectObject(dc, icon.hbmColor);
  const COLORREF color = GetPixel(dc, size.bmWidth / 2, size.bmHeight / 2);
  SelectObject(dc, before);
  DeleteDC(dc);
  ReleaseDC(nullptr, screen);
  DeleteObject(icon.hbmColor);
  DeleteObject(icon.hbmMask);
  char text[8];
  snprintf(text, sizeof text, "#%02x%02x%02x", GetRValue(color), GetGValue(color), GetBValue(color));
  return text;
}

// Windows first asks the window below the pointer, and those around it, whether the click makes it active.
static void Click(HWND window, POINT at) {
  HWND below = window;
  POINT in = at;
  while (true) {
    HWND child = ChildWindowFromPointEx(below, in, CWP_SKIPINVISIBLE | CWP_SKIPDISABLED | CWP_SKIPTRANSPARENT);
    if (child == nullptr || child == below) break;
    MapWindowPoints(below, child, &in, 1);
    below = child;
  }
  SendMessageW(below, WM_MOUSEACTIVATE, reinterpret_cast<WPARAM>(window), MAKELPARAM(HTCLIENT, WM_LBUTTONDOWN));
  if (GetActiveWindow() != window) SetActiveWindow(window);
  PostMessageW(below, WM_LBUTTONDOWN, MK_LBUTTON, MAKELPARAM(in.x, in.y));
  PostMessageW(below, WM_LBUTTONUP, 0, MAKELPARAM(in.x, in.y));
}

// The state of the keys as this thread alone sees it; the message does not carry it.
static void HoldControl(bool down) {
  BYTE keys[256];
  GetKeyboardState(keys);
  keys[VK_CONTROL] = keys[VK_LCONTROL] = down ? 0x80 : 0;
  SetKeyboardState(keys);
}

static LPARAM Pressed(UINT key) { return 1 | MapVirtualKeyW(key, MAPVK_VK_TO_VSC) << 16; }
static LPARAM Released(UINT key) { return Pressed(key) | 3u << 30; }

static UINT typed;
static bool with_control;

// The key goes to the window that has the keyboard, as Windows does it. It is let go a moment later: the message loop makes the
// letter from the press, and it has to come before the release.
static void Key(char letter, bool control) {
  typed = static_cast<UINT>(letter - 'a' + 'A');
  with_control = control;
  if (control) {
    HoldControl(true);
    PostMessageW(GetFocus(), WM_KEYDOWN, VK_CONTROL, Pressed(VK_CONTROL));
  }
  PostMessageW(GetFocus(), WM_KEYDOWN, typed, Pressed(typed));
  SetTimer(nullptr, 0, 50, [](HWND, UINT, UINT_PTR timer, DWORD) {
    KillTimer(nullptr, timer);
    PostMessageW(GetFocus(), WM_KEYUP, typed, Released(typed));
    if (!with_control) return;
    HoldControl(false);
    PostMessageW(GetFocus(), WM_KEYUP, VK_CONTROL, Released(VK_CONTROL));
  });
}

// As Windows does it when the person presses a notification.
static bool PressAlert(const std::vector<std::string>& app_and_name) {
  std::wstring text[2];
  for (int each = 0; each < 2; each++) {
    wchar_t wide[500];
    MultiByteToWideChar(CP_UTF8, 0, app_and_name[each].c_str(), -1, wide, ARRAYSIZE(wide));
    text[each] = wide;
  }
  const std::wstring key = L"Software\\Classes\\AppUserModelId\\" + text[0];
  wchar_t activator[39];
  DWORD size = sizeof activator;
  CLSID type;
  INotificationActivationCallback* callback = nullptr;
  if (RegGetValueW(HKEY_CURRENT_USER, key.c_str(), L"CustomActivator", RRF_RT_REG_SZ, nullptr, activator, &size) ||
      FAILED(CLSIDFromString(activator, &type)) ||
      FAILED(CoCreateInstance(type, nullptr, CLSCTX_LOCAL_SERVER, IID_PPV_ARGS(&callback)))) {
    return false;
  }
  callback->Activate(text[0].c_str(), text[1].c_str(), nullptr, 0);
  callback->Release();
  return true;
}

static void Called(HWND window, HWND portal, const flutter::MethodCall<EncodableValue>& call,
                   flutter::MethodResult<EncodableValue>& result) {
  const std::string& method = call.method_name();
  if (method == "app") {
    wchar_t title[200];
    char name[600];
    GetWindowTextW(window, title, ARRAYSIZE(title));
    WideCharToMultiByte(CP_UTF8, 0, title, -1, name, sizeof name, nullptr, nullptr);
    result.Success(EncodableValue(EncodableList{EncodableValue(name), EncodableValue(Middle(window))}));
    return;
  }
  if (method == "pressAlert") {
    std::vector<std::string> words;
    for (const auto& each : std::get<EncodableList>(*call.arguments())) words.push_back(std::get<std::string>(each));
    if (!PressAlert(words)) return result.Error("check", "Windows does not find the class for a press");
    return result.Success();
  }
  if (const auto* at = std::get_if<EncodableList>(call.arguments())) {
    const double scale = FlutterDesktopGetDpiForHWND(portal) / 96.0;
    POINT point = {std::lround(std::get<double>((*at)[0]) * scale), std::lround(std::get<double>((*at)[1]) * scale)};
    MapWindowPoints(portal, window, &point, 1);
    Click(window, point);
  } else if (method == "quit") {
    // Alt and F4, where the keyboard is.
    PostMessageW(GetFocus(), WM_SYSKEYDOWN, VK_F4, Pressed(VK_F4) | 1 << 29);
  } else if (method == "close") {
    // With another window beside it, as a library of a portlet may make one that nobody sees. Flutter alone would not ask then.
    static HWND other = nullptr;
    if (!other) other = CreateWindowExW(0, L"STATIC", L"", WS_POPUP, 0, 0, 1, 1, nullptr, nullptr, nullptr, nullptr);
    PostMessageW(window, WM_SYSCOMMAND, SC_CLOSE, 0);
  } else if (const auto* letter = std::get_if<std::string>(call.arguments())) {
    Key((*letter)[0], method == "command");
  }
  result.Success();
}

FlutterWindow::FlutterWindow(const flutter::DartProject& project) : project_(project) {}

// See the runner of the example.
FlutterWindow::~FlutterWindow() { Destroy(); }

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) return false;
  RECT frame = GetClientArea();
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(frame.right - frame.left,
                                                                         frame.bottom - frame.top, project_);
  if (!flutter_controller_->engine() || !flutter_controller_->view()) return false;
  RegisterPlugins(flutter_controller_->engine());
  HWND portal = flutter_controller_->view()->GetNativeWindow();
  SetChildContent(portal);
  input = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      flutter_controller_->engine()->messenger(), "check/input", &flutter::StandardMethodCodec::GetInstance());
  input->SetMethodCallHandler(
      [this, portal](const auto& call, auto result) { Called(GetHandle(), portal, call, *result); });
  flutter_controller_->engine()->SetNextFrameCallback([&]() { this->Show(); });
  flutter_controller_->ForceRedraw();
  return true;
}

void FlutterWindow::OnDestroy() {
  input = nullptr;
  flutter_controller_ = nullptr;
  Win32Window::OnDestroy();
}

LRESULT FlutterWindow::MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                                      LPARAM const lparam) noexcept {
  if (flutter_controller_) {
    std::optional<LRESULT> result = flutter_controller_->HandleTopLevelWindowProc(window, message, wparam, lparam);
    if (result) return *result;
  }
  if (message == WM_FONTCHANGE) flutter_controller_->engine()->ReloadSystemFonts();
  return Win32Window::MessageHandler(window, message, wparam, lparam);
}
