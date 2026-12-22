#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_
#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <map>
#include <memory>
#include <string>
#include "module_api.h"
#include "win32_window.h"

// The host's window: its own Flutter view over the whole window, and above it one child window per loaded module.
class FlutterWindow : public Win32Window {
 public:
  explicit FlutterWindow(const flutter::DartProject& project) : project_(project) {
    if (!GetEnvironmentVariableA("POC_IMPELLER", nullptr, 0)) project_.set_impeller_switch(flutter::ImpellerSwitch::Disabled);
  }
  struct Loaded {
    FlutterWindow* host = nullptr;
    std::string id;
    HWND box = nullptr;
    HMODULE library = nullptr;
    PocModule* module = nullptr;
    const PocModuleApi* api = nullptr;
    LONGLONG began = 0;
  };

 protected:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam, LPARAM const lparam) noexcept override;

 private:
  static void OnModuleMessage(void* context, const char* json);
  void Called(const flutter::MethodCall<flutter::EncodableValue>& call,
              std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  std::string Load(const std::string& id, const std::string& directory, const std::string& library);
  void ShowOnly(const std::string& id);
  void Close(std::string id);
  void Place();
  void Tell(const char* method, const std::string& id, const std::string& text);

  flutter::DartProject project_;
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::map<std::string, Loaded*> loaded_;
  double left_ = 0, top_ = 0, right_ = 0, bottom_ = 0;
  HWND view_ = nullptr, last_focus_ = nullptr;
};
#endif  // RUNNER_FLUTTER_WINDOW_H_
