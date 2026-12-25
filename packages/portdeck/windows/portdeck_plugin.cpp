// The native side of the portal on Windows: loads the library of each portlet, passes messages on, and places the views.
#include "portdeck/portdeck_plugin.h"

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>
#include <windows.h>
#include <commctrl.h>
#include <notificationactivationcallback.h>
#include <roapi.h>
#include <shellapi.h>
#include <wincodec.h>
#include <windows.data.xml.dom.h>
#include <windows.ui.notifications.h>
#include <wrl/client.h>
#include <wrl/implements.h>
#include <wrl/wrappers/corewrappers.h>

#include <algorithm>
#include <cmath>
#include <functional>
#include <map>
#include <memory>
#include <optional>
#include <string>

#include "portdeck_api.h"

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;
using Microsoft::WRL::ComPtr;
using Microsoft::WRL::Wrappers::HStringReference;
namespace toast = ABI::Windows::UI::Notifications;
namespace xml = ABI::Windows::Data::Xml::Dom;
using Result = std::unique_ptr<flutter::MethodResult<EncodableValue>>;
using Fault = std::optional<std::string>;  // what went wrong, or nothing

constexpr wchar_t kBoxClass[] = L"PORTDECK_BOX";
constexpr UINT_PTR kSubclass = 1;

class PortdeckPlugin;

struct Area {
  double left = 0, top = 0, width = 1, height = 1;
};

// What the portal keeps for a loaded portlet.
struct Loaded {
  PortdeckPlugin* plugin = nullptr;
  std::string name;
  const PortdeckApi* api = nullptr;
  PortdeckPortlet* portlet = nullptr;
  int32_t view = 0;     // the open view, or 0
  HWND box = nullptr;   // holds the view
  HWND taker = nullptr; // the window in the box that takes the keyboard; it may stay when the view is closed
  Area area;            // where it belongs, from the upper left corner of the portal, as Dart counts
  bool shown = false;   // whether it is to be seen
  bool drawn = false;   // whether it has its first picture; until then the box stays hidden, since it would be black
  std::string said;     // its last message
};

std::wstring Wide(const std::string& text) {
  const int size = static_cast<int>(text.size());
  std::wstring out(MultiByteToWideChar(CP_UTF8, 0, text.data(), size, nullptr, 0), L'\0');
  MultiByteToWideChar(CP_UTF8, 0, text.data(), size, out.data(), static_cast<int>(out.size()));
  return out;
}

std::string Narrow(const std::wstring& text) {
  const int size = static_cast<int>(text.size());
  std::string out(WideCharToMultiByte(CP_UTF8, 0, text.data(), size, nullptr, 0, nullptr, nullptr), '\0');
  WideCharToMultiByte(CP_UTF8, 0, text.data(), size, out.data(), static_cast<int>(out.size()), nullptr, nullptr);
  return out;
}

// Windows looks up a library only by a path with its own separators.
std::wstring WidePath(std::string path) {
  std::replace(path.begin(), path.end(), '/', '\\');
  return Wide(path);
}

// What Windows says about an error, in the language of the person; `about` is the file it names in some of its texts.
std::string Words(DWORD error, const std::string& about = {}) {
  wchar_t text[512];
  DWORD size = FormatMessageW(FORMAT_MESSAGE_FROM_SYSTEM | FORMAT_MESSAGE_IGNORE_INSERTS, nullptr, error, 0, text,
                              ARRAYSIZE(text), nullptr);
  while (size > 0 && text[size - 1] <= L' ') size--;
  std::string words = Narrow(std::wstring(text, size));
  if (const size_t at = words.find("%1"); at != std::string::npos) words.replace(at, 2, about);
  return words + " (error " + std::to_string(error) + ")";
}

// The value of a field of a JSON object, a text without its quotes. Empty if there is none. Fields of inner objects do not count.
std::string Field(const std::string& json, const std::string& name) {
  size_t at = 0;
  auto text = [&] {  // the text that begins at the quote `at`; leaves `at` behind it
    std::wstring out;
    size_t plain = ++at;
    auto take = [&] { out += Wide(json.substr(plain, at - plain)); };
    while (at < json.size() && json[at] != '"') {
      if (json[at] != '\\' || at + 1 >= json.size()) {
        at++;
        continue;
      }
      take();
      const char code = json[at + 1];
      at += 2;
      if (code == 'u' && at + 4 <= json.size()) {
        out += static_cast<wchar_t>(strtoul(json.substr(at, 4).c_str(), nullptr, 16));
        at += 4;
      } else {
        out += code == 'n' ? L'\n' : code == 't' ? L'\t' : static_cast<wchar_t>(code);
      }
      plain = at;
    }
    take();
    at++;
    return Narrow(out);
  };
  std::string key;
  bool value = false;
  for (int depth = 0; at < json.size();) {
    const char each = json[at];
    if (each == '"') {
      const std::string found = text();
      if (depth == 1 && value && key == name) return found;
      if (depth == 1 && !value) key = found;
      continue;
    }
    if (depth == 1 && value && key == name && (isdigit(static_cast<unsigned char>(each)) || each == '-')) {
      return json.substr(at, json.find_first_of(",} ", at) - at);
    }
    if (each == '{' || each == '[') depth++;
    if (each == '}' || each == ']') depth--;
    if (depth == 1 && each == ':') value = true;
    if (depth == 1 && each == ',') value = false;
    at++;
  }
  return {};
}

// A picture file as an icon of this size; null if it is none.
HICON Icon(const std::wstring& file, int size) {
  ComPtr<IWICImagingFactory> factory;
  ComPtr<IWICBitmapDecoder> decoder;
  ComPtr<IWICBitmapFrameDecode> frame;
  ComPtr<IWICBitmapScaler> scaler;
  ComPtr<IWICFormatConverter> pixels;
  if (FAILED(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory))) ||
      FAILED(factory->CreateDecoderFromFilename(file.c_str(), nullptr, GENERIC_READ, WICDecodeMetadataCacheOnDemand,
                                                &decoder)) ||
      FAILED(decoder->GetFrame(0, &frame)) || FAILED(factory->CreateBitmapScaler(&scaler)) ||
      FAILED(scaler->Initialize(frame.Get(), size, size, WICBitmapInterpolationModeFant)) ||
      FAILED(factory->CreateFormatConverter(&pixels)) ||
      FAILED(pixels->Initialize(scaler.Get(), GUID_WICPixelFormat32bppBGRA, WICBitmapDitherTypeNone, nullptr, 0,
                                WICBitmapPaletteTypeCustom))) {
    return nullptr;
  }
  BITMAPINFO info = {};
  info.bmiHeader = {sizeof(BITMAPINFOHEADER), size, -size, 1, 32, BI_RGB};
  void* bits = nullptr;
  ICONINFO icon = {TRUE};
  icon.hbmColor = CreateDIBSection(nullptr, &info, DIB_RGB_COLORS, &bits, nullptr, 0);
  icon.hbmMask = CreateBitmap(size, size, 1, 1, nullptr);
  HICON made = nullptr;
  if (bits && SUCCEEDED(pixels->CopyPixels(nullptr, size * 4, size * size * 4, static_cast<BYTE*>(bits)))) {
    made = CreateIconIndirect(&icon);
  }
  DeleteObject(icon.hbmColor);
  DeleteObject(icon.hbmMask);
  return made;
}

// ---- Notifications of Windows

using Pressed = std::function<void(const std::string& name)>;
template <typename Interface>
using Implements = Microsoft::WRL::RuntimeClass<Microsoft::WRL::RuntimeClassFlags<Microsoft::WRL::ClassicCom>, Interface>;

// What Windows calls when the person presses one, on the thread of the window.
class Press : public Implements<INotificationActivationCallback> {
 public:
  explicit Press(Pressed pressed) : pressed_(std::move(pressed)) {}
  IFACEMETHODIMP Activate(LPCWSTR, LPCWSTR launch, const NOTIFICATION_USER_INPUT_DATA*, ULONG) override {
    if (launch) pressed_(Narrow(launch));
    return S_OK;
  }

 private:
  Pressed pressed_;
};

class PressFactory : public Implements<IClassFactory> {
 public:
  explicit PressFactory(Pressed pressed) : pressed_(std::move(pressed)) {}
  IFACEMETHODIMP CreateInstance(IUnknown* outer, REFIID what, void** made) override {
    if (outer) return CLASS_E_NOAGGREGATION;
    return Microsoft::WRL::Make<Press>(pressed_).CopyTo(what, made);
  }
  IFACEMETHODIMP LockServer(BOOL) override { return S_OK; }

 private:
  Pressed pressed_;
};

// A text for XML, without the control characters it cannot hold.
std::wstring Escaped(const std::wstring& text) {
  std::wstring out;
  for (const wchar_t each : text) {
    if (each == L'&') out += L"&amp;";
    else if (each == L'<') out += L"&lt;";
    else if (each == L'>') out += L"&gt;";
    else if (each == L'"') out += L"&quot;";
    else if (each == L'\n' || each == L'\r' || each == L'\t') out += L"&#" + std::to_wstring(static_cast<int>(each)) + L";";
    else if (each >= L' ' && each < 0xFFFE) out += each;
    else out += L' ';
  }
  return out;
}

// Shows them for an app that was not installed. Windows knows such an app by a key in the registry with its name and the class
// it calls for a press.
class Toasts {
 public:
  Toasts(std::string id, Pressed pressed) : id_(Wide(id)), pressed_(std::move(pressed)) {}

  // Those left would lead nowhere any more.
  ~Toasts() {
    // The runner Flutter makes has given up COM by now.
    const HRESULT ready = RoInitialize(RO_INIT_SINGLETHREADED);
    {
      ComPtr<toast::IToastNotificationHistory> history;
      if (any_ && SUCCEEDED(History(history))) history->ClearWithId(HStringReference(id_.c_str()).Get());
    }
    if (registered_) CoRevokeClassObject(registered_);
    if (SUCCEEDED(ready)) RoUninitialize();
  }

  Fault Show(const std::string& name, const std::string& title, const std::string& text, const std::wstring& app,
             const std::wstring& icon) {
    HRESULT done = Register(app, icon);
    ComPtr<toast::IToastNotifier> notifier;
    if (SUCCEEDED(done)) done = Show(name, title, text, notifier);
    if (FAILED(done)) return Words(static_cast<DWORD>(done));
    any_ = true;
    // Windows takes it all the same, and knows the app only by now.
    toast::NotificationSetting setting = toast::NotificationSetting_Enabled;
    if (SUCCEEDED(notifier->get_Setting(&setting)) && setting != toast::NotificationSetting_Enabled) {
      return "the settings of Windows do not allow it";
    }
    return std::nullopt;
  }

  Fault End(const std::string& name) {
    ComPtr<toast::IToastNotificationHistory> history;
    HRESULT done = any_ ? History(history) : S_OK;
    if (history) {
      done = history->RemoveGroupedTagWithId(HStringReference(Tag(name).c_str()).Get(), HStringReference(kGroup).Get(),
                                             HStringReference(id_.c_str()).Get());
    }
    if (FAILED(done)) return Words(static_cast<DWORD>(done));
    return std::nullopt;
  }

 private:
  static constexpr wchar_t kGroup[] = L"portdeck";

  // Windows takes at most 64 letters.
  static std::wstring Tag(const std::string& name) { return std::to_wstring(std::hash<std::string>{}(name)); }

  HRESULT Register(const std::wstring& app, const std::wstring& icon) {
    if (registered_) return S_OK;
    const std::wstring key = L"Software\\Classes\\AppUserModelId\\" + id_;
    auto set = [&](const wchar_t* name, const std::wstring& value) {
      return HRESULT_FROM_WIN32(RegSetKeyValueW(HKEY_CURRENT_USER, key.c_str(), name, REG_SZ, value.c_str(),
                                                static_cast<DWORD>((value.size() + 1) * sizeof(wchar_t))));
    };
    // The same class each time: Windows may remember it.
    wchar_t text[39];
    DWORD size = sizeof text;
    CLSID type;
    HRESULT done = S_OK;
    if (RegGetValueW(HKEY_CURRENT_USER, key.c_str(), L"CustomActivator", RRF_RT_REG_SZ, nullptr, text, &size) ||
        FAILED(CLSIDFromString(text, &type))) {
      done = CoCreateGuid(&type);
      if (SUCCEEDED(done) && StringFromGUID2(type, text, ARRAYSIZE(text)) == 0) done = E_FAIL;
      if (SUCCEEDED(done)) done = set(L"CustomActivator", text);
    }
    if (SUCCEEDED(done)) done = set(L"DisplayName", app);
    if (SUCCEEDED(done) && !icon.empty()) done = set(L"IconUri", icon);
    if (FAILED(done)) return done;
    return CoRegisterClassObject(type, Microsoft::WRL::Make<PressFactory>(pressed_).Get(), CLSCTX_LOCAL_SERVER,
                                 REGCLS_MULTIPLEUSE, &registered_);
  }

  HRESULT Show(const std::string& name, const std::string& title, const std::string& text,
               ComPtr<toast::IToastNotifier>& notifier) {
    const std::wstring content = L"<toast launch=\"" + Escaped(Wide(name)) +
                                 L"\"><visual><binding template=\"ToastGeneric\"><text>" + Escaped(Wide(title)) +
                                 L"</text><text>" + Escaped(Wide(text)) + L"</text></binding></visual></toast>";
    const std::wstring tag = Tag(name);
    ComPtr<IInspectable> made;
    ComPtr<xml::IXmlDocument> document;
    ComPtr<xml::IXmlDocumentIO> loader;
    ComPtr<toast::IToastNotificationManagerStatics> manager;
    ComPtr<toast::IToastNotificationFactory> factory;
    ComPtr<toast::IToastNotification> one;
    ComPtr<toast::IToastNotification2> named;
    HRESULT done = RoActivateInstance(HStringReference(RuntimeClass_Windows_Data_Xml_Dom_XmlDocument).Get(), &made);
    if (SUCCEEDED(done)) done = made.As(&loader);
    if (SUCCEEDED(done)) done = loader->LoadXml(HStringReference(content.c_str()).Get());
    if (SUCCEEDED(done)) done = made.As(&document);
    if (SUCCEEDED(done)) done = Factory(RuntimeClass_Windows_UI_Notifications_ToastNotification, factory);
    if (SUCCEEDED(done)) done = factory->CreateToastNotification(document.Get(), &one);
    if (SUCCEEDED(done)) done = one.As(&named);
    if (SUCCEEDED(done)) done = named->put_Tag(HStringReference(tag.c_str()).Get());
    if (SUCCEEDED(done)) done = named->put_Group(HStringReference(kGroup).Get());
    if (SUCCEEDED(done)) done = Factory(RuntimeClass_Windows_UI_Notifications_ToastNotificationManager, manager);
    if (SUCCEEDED(done)) done = manager->CreateToastNotifierWithId(HStringReference(id_.c_str()).Get(), &notifier);
    if (SUCCEEDED(done)) done = notifier->Show(one.Get());
    return done;
  }

  static HRESULT History(ComPtr<toast::IToastNotificationHistory>& history) {
    ComPtr<toast::IToastNotificationManagerStatics2> manager;
    const HRESULT done = Factory(RuntimeClass_Windows_UI_Notifications_ToastNotificationManager, manager);
    return FAILED(done) ? done : manager->get_History(&history);
  }

  template <typename Interface>
  static HRESULT Factory(const wchar_t* name, ComPtr<Interface>& factory) {
    return RoGetActivationFactory(HStringReference(name, static_cast<unsigned>(wcslen(name))).Get(), IID_PPV_ARGS(&factory));
  }

  std::wstring id_;
  Pressed pressed_;
  DWORD registered_ = 0;
  bool any_ = false;
};

class PortdeckPlugin : public flutter::Plugin {
 public:
  explicit PortdeckPlugin(flutter::PluginRegistrarWindows* registrar)
      : registrar_(registrar),
        channel_(registrar->messenger(), "portdeck/portlets", &flutter::StandardMethodCodec::GetInstance()) {
    channel_.SetMethodCallHandler([this](const auto& call, Result result) { Called(call, std::move(result)); });
    delegate_ = registrar->RegisterTopLevelWindowProcDelegate(
        [this](HWND window, UINT message, WPARAM wide, LPARAM) { return TopLevel(window, message, wide); });
    if (auto* view = registrar->GetView()) {
      portal_ = view->GetNativeWindow();
      // The portal's own picture leaves out what the view of a portlet covers.
      SetWindowLongPtrW(portal_, GWL_STYLE, GetWindowLongPtrW(portal_, GWL_STYLE) | WS_CLIPSIBLINGS);
      Watch(portal_, nullptr);
    }
  }

  // The app ends. A library stays loaded even now.
  ~PortdeckPlugin() override {
    ending_ = true;
    toasts_ = nullptr;
    registrar_->UnregisterTopLevelWindowProcDelegate(delegate_);
    for (auto& [name, loaded] : loaded_) {
      if (loaded->taker) RemoveWindowSubclass(loaded->taker, Watching, kSubclass);
      loaded->api->close(loaded->portlet);
    }
    RemoveWindowSubclass(portal_, Watching, kSubclass);
    for (HICON each : icons_) {
      if (each) DestroyIcon(each);
    }
  }

 private:
  // ---- The keyboard. Windows gives keys to one window alone, so they stay on the side that has the keyboard. But a click does
  // not move it: Flutter leaves that to the window of the app, which knows of one view only.

  void Watch(HWND window, Loaded* loaded) {
    watched_[window] = loaded;
    SetWindowSubclass(window, Watching, kSubclass, reinterpret_cast<DWORD_PTR>(this));
  }

  static LRESULT CALLBACK Watching(HWND window, UINT message, WPARAM wide, LPARAM narrow, UINT_PTR, DWORD_PTR data) {
    auto* plugin = reinterpret_cast<PortdeckPlugin*>(data);
    if (message == WM_MOUSEACTIVATE) plugin->Give(window);
    if (message == WM_SETFOCUS) {
      // The Dart code of a portlet can ask for the keyboard at any time. If nobody sees it, the keys would be lost: it goes back.
      const Loaded* loaded = plugin->watched_[window];
      if (loaded && (loaded->view == 0 || !loaded->shown)) {
        DefSubclassProc(window, message, wide, narrow);
        SetFocus(plugin->Holder());
        return 0;
      }
      plugin->Has(window);
    }
    if (message == WM_NCDESTROY) {
      RemoveWindowSubclass(window, Watching, kSubclass);
      plugin->watched_.erase(window);
    }
    return DefSubclassProc(window, message, wide, narrow);
  }

  // The view that has the keyboard, or gets it back with the window.
  HWND Holder() const { return keyboard_ ? keyboard_->taker : portal_; }

  // Gives the keyboard to a view. While the window is not the active one it is only noted, see TopLevel: Windows would make the
  // window active.
  void Give(HWND window) {
    if (GetActiveWindow() != GetAncestor(portal_, GA_ROOT)) Has(window);
    else if (GetFocus() != window) SetFocus(window);
  }

  void Has(HWND window) {
    Loaded* now = watched_[window];
    if (now == keyboard_) return;
    keyboard_ = now;
    if (ending_) return;
    channel_.InvokeMethod("keyboard", std::make_unique<EncodableValue>(EncodableMap{
                                          {EncodableValue("id"), now ? EncodableValue(now->name) : EncodableValue()}}));
  }

  std::optional<LRESULT> TopLevel(HWND window, UINT message, WPARAM wide) {
    if (window != GetAncestor(portal_, GA_ROOT)) return std::nullopt;
    if (message == WM_CLOSE && !leaving_ && !IsOnlyWindow()) {
      AskToClose(window);
      return 0;
    }
    if (message == WM_ACTIVATE) {
      // The window of the app would give the keyboard to the portal each time, also if a portlet had it.
      if (LOWORD(wide) != WA_INACTIVE) SetFocus(Holder());
      return 0;
    }
    if (message == WM_DPICHANGED) {
      // Dart counts in units that stay the same, so it does not place the view anew.
      for (auto& [name, loaded] : loaded_) Place(*loaded);
    }
    return std::nullopt;
  }

  // ---- The end. Flutter asks the portal whether the app may end when its last window is closed, and passes WM_CLOSE on when it
  // may. Only the portal's engine hears of the window, so no portlet is asked instead. But a window counts for Flutter even if
  // nobody sees it, and a library of a portlet may have made one: then it does not ask, and what is not saved would be lost.

  static bool IsOnlyWindow() {
    int windows = 0;
    EnumWindows(
        [](HWND window, LPARAM count) {
          DWORD process = 0;
          GetWindowThreadProcessId(window, &process);
          if (process == GetCurrentProcessId() && GetParent(window) == nullptr) ++*reinterpret_cast<int*>(count);
          return TRUE;
        },
        reinterpret_cast<LPARAM>(&windows));
    return windows <= 1;
  }

  // Asks as Flutter does, see platform_handler.cc there. As there, the window stays unless the answer is `exit`.
  void AskToClose(HWND window) {
    static const std::string question = R"({"method":"System.requestAppExit","args":[{"type":"cancelable"}]})";
    registrar_->messenger()->Send("flutter/platform", reinterpret_cast<const uint8_t*>(question.data()), question.size(),
                                  [this, window](const uint8_t* reply, size_t size) {
                                    const std::string answer(reply, reply + size);
                                    if (answer.find("\"exit\"") == std::string::npos) return;
                                    leaving_ = true;
                                    PostMessageW(window, WM_CLOSE, 0, 0);
                                  });
  }

  // ---- What Dart calls

  void Called(const flutter::MethodCall<EncodableValue>& call, Result result) {
    static const EncodableMap none;
    const auto* given = std::get_if<EncodableMap>(call.arguments());
    const EncodableMap& args = given ? *given : none;
    auto text = [&](const char* key) -> std::string {
      const auto found = args.find(EncodableValue(key));
      const auto* value = found == args.end() ? nullptr : std::get_if<std::string>(&found->second);
      return value ? *value : std::string();
    };
    auto has = [&](const char* key) {
      const auto found = args.find(EncodableValue(key));
      return found != args.end() && std::holds_alternative<std::string>(found->second);
    };
    auto number = [&](const char* key) {
      const auto found = args.find(EncodableValue(key));
      const auto* value = found == args.end() ? nullptr : std::get_if<double>(&found->second);
      return value ? *value : 0;
    };
    auto area = [&] {
      return Area{number("left"), number("top"), (std::max)(1.0, number("width")), (std::max)(1.0, number("height"))};
    };
    auto answer = [&](const Fault& fault) {
      if (fault) result->Error("portlet", *fault);
      else result->Success();
    };
    const std::string& method = call.method_name();
    if (method == "load") return answer(Load(text("id"), text("folder"), text("library"), text("data")));
    if (method == "browse") return answer(Browse(text("url")));
    if (method == "showApp") return answer(ShowApp(text("id"), text("name"), has("icon") ? text("icon") : std::string()));
    if (method == "alert") {
      if (!toasts_) return answer("the app has no name yet");
      return answer(toasts_->Show(text("name"), text("title"), text("text"), app_, app_icon_));
    }
    if (method == "endAlert") return answer(toasts_ ? toasts_->End(text("name")) : std::nullopt);
    const auto found = loaded_.find(text("id"));
    if (found == loaded_.end()) return answer("the portlet is not loaded");
    Loaded& loaded = *found->second;
    if (method == "send") {
      loaded.api->send(loaded.portlet, text("json").c_str());
    } else if (method == "openView") {
      loaded.area = area();
      if (GetAncestor(portal_, GA_ROOT) == portal_ || !portal_) return answer("the app has no window");
      const std::string address = text("address");
      OpenView(loaded, text("kind"), has("address") ? address.c_str() : nullptr, *result);
      return;
    } else if (method == "placeView") {
      loaded.area = area();
      Place(loaded);
    } else if (method == "showView") {
      const auto shown = args.find(EncodableValue("shown"));
      ShowView(loaded, shown != args.end() && std::get<bool>(shown->second));
    } else if (method == "focusView") {
      if (loaded.view != 0 && loaded.shown && keyboard_ != &loaded) Give(loaded.taker);
    } else if (method == "closeView") {
      CloseView(loaded);
    } else {
      return result->NotImplemented();
    }
    result->Success();
  }

  static void Heard(void* context, const char* json) {
    auto* loaded = static_cast<Loaded*>(context);
    loaded->plugin->Heard(*loaded, json);
  }

  void Heard(Loaded& loaded, const std::string& json) {
    if (ending_) return;
    loaded.said = json;
    if (!loaded.drawn && Field(json, "type") == "drawn" && Field(json, "view") == std::to_string(loaded.view)) {
      loaded.drawn = true;
      if (loaded.shown) ShowWindow(loaded.box, SW_SHOWNA);
    }
    channel_.InvokeMethod("message", std::make_unique<EncodableValue>(EncodableMap{
                                         {EncodableValue("id"), EncodableValue(loaded.name)},
                                         {EncodableValue("json"), EncodableValue(json)}}));
  }

  // A library stays loaded even if the portlet does not start: Windows may still use parts of it.
  Fault Load(const std::string& name, const std::string& folder, const std::string& library, const std::string& data) {
    if (loaded_.count(name)) return "the portlet is loaded already";
    // Else Windows shows a dialog of its own for a file that is no library.
    DWORD before = 0;
    SetThreadErrorMode(SEM_FAILCRITICALERRORS, &before);
    HMODULE handle = LoadLibraryExW(WidePath(library).c_str(), nullptr,
                                    LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
    const DWORD error = GetLastError();
    SetThreadErrorMode(before, nullptr);
    if (!handle) return "its library cannot be loaded: " + Words(error, library);
    auto entry = reinterpret_cast<PortdeckEntry>(GetProcAddress(handle, PORTDECK_ENTRY));
    const PortdeckApi* api = entry ? entry() : nullptr;
    if (!api) return "its library is not that of a portlet";
    if (api->api_version != PORTDECK_API_VERSION) {
      return "its library speaks version " + std::to_string(api->api_version) + " of the portlet API, the app version " +
             std::to_string(PORTDECK_API_VERSION);
    }
    auto loaded = std::make_unique<Loaded>();
    loaded->plugin = this;
    loaded->name = name;
    loaded->api = api;
    loaded->portlet = api->create(folder.c_str(), data.c_str(), Heard, loaded.get());
    if (!loaded->portlet) {
      // The message `failed` tells it as well.
      const std::string reason = Field(loaded->said, "reason");
      return reason.empty() ? "the portlet did not start" : reason;
    }
    loaded_[name] = std::move(loaded);
    return std::nullopt;
  }

  void OpenView(Loaded& loaded, const std::string& kind, const char* address, flutter::MethodResult<EncodableValue>& result) {
    if (loaded.view != 0) return result.Success(EncodableValue(0));
    static const ATOM box_class = [] {
      WNDCLASSW box = {};
      box.lpfnWndProc = DefWindowProcW;
      box.hInstance = GetModuleHandleW(nullptr);
      box.lpszClassName = kBoxClass;
      box.hCursor = LoadCursorW(nullptr, IDC_ARROW);
      return RegisterClassW(&box);
    }();
    const RECT at = Frame(loaded.area);
    loaded.box = CreateWindowExW(0, MAKEINTATOM(box_class), L"", WS_CHILD | WS_CLIPCHILDREN | WS_CLIPSIBLINGS, at.left,
                                 at.top, at.right - at.left, at.bottom - at.top, GetAncestor(portal_, GA_PARENT), nullptr,
                                 GetModuleHandleW(nullptr), nullptr);
    if (!loaded.box) return result.Error("portlet", "its view cannot be placed: " + Words(GetLastError()));
    SetWindowPos(loaded.box, HWND_TOP, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    loaded.shown = true;
    loaded.drawn = false;
    loaded.view = loaded.api->open_view(loaded.portlet, kind.c_str(), address, loaded.box);
    if (loaded.view == 0) {
      DestroyWindow(loaded.box);
      loaded.box = nullptr;
    } else {
      loaded.taker = GetWindow(loaded.box, GW_CHILD);
      Watch(loaded.taker, &loaded);
    }
    result.Success(EncodableValue(loaded.view));
  }

  void ShowView(Loaded& loaded, bool shown) {
    if (loaded.view == 0) return;
    loaded.shown = shown;
    if (shown) Place(loaded);
    // Else the keys would go on to a view nobody sees.
    if (!shown && keyboard_ == &loaded) Give(portal_);
    ShowWindow(loaded.box, shown && loaded.drawn ? SW_SHOWNA : SW_HIDE);
  }

  void CloseView(Loaded& loaded) {
    if (loaded.view == 0) return;
    if (keyboard_ == &loaded) Give(portal_);
    const int32_t view = loaded.view;
    loaded.view = 0;
    loaded.api->close_view(loaded.portlet, view);
    DestroyWindow(loaded.box);
    loaded.box = nullptr;
  }

  // From the upper left corner of the portal's view, as Dart counts, to the pixels of its parent.
  RECT Frame(const Area& area) {
    const double scale = FlutterDesktopGetDpiForHWND(portal_) / 96.0;
    auto pixel = [&](double at) { return static_cast<LONG>(std::lround(at * scale)); };
    RECT frame = {pixel(area.left), pixel(area.top), pixel(area.left + area.width), pixel(area.top + area.height)};
    MapWindowPoints(portal_, GetAncestor(portal_, GA_PARENT), reinterpret_cast<POINT*>(&frame), 2);
    return frame;
  }

  // A hidden view is not resized: Flutter waits for a picture in the new size, and a hidden view draws none. Nor is one in a
  // minimized window, which has no size.
  void Place(Loaded& loaded) {
    if (loaded.view == 0 || !loaded.shown || IsIconic(GetAncestor(portal_, GA_ROOT))) return;
    const RECT frame = Frame(loaded.area);
    RECT now;
    GetWindowRect(loaded.box, &now);
    MapWindowPoints(HWND_DESKTOP, GetAncestor(portal_, GA_PARENT), reinterpret_cast<POINT*>(&now), 2);
    if (EqualRect(&now, &frame)) return;
    const int width = frame.right - frame.left, height = frame.bottom - frame.top;
    SetWindowPos(loaded.box, HWND_TOP, frame.left, frame.top, width, height, SWP_NOACTIVATE);
    loaded.api->resize_view(loaded.portlet, loaded.view, width, height);
  }

  Fault Browse(const std::string& url) {
    // Asked here once more: a link to a file or a program would start it.
    const bool web = url.rfind("https://", 0) == 0 || url.rfind("http://", 0) == 0;
    // Above 32 means that it went well.
    if (web && reinterpret_cast<INT_PTR>(ShellExecuteW(nullptr, L"open", Wide(url).c_str(), nullptr, nullptr,
                                                       SW_SHOWNORMAL)) > 32) {
      return std::nullopt;
    }
    return "the browser did not take it";
  }

  // The file of the program keeps its icon; only the window, and with it the taskbar, can change while the app runs.
  Fault ShowApp(const std::string& id, const std::string& name, const std::string& icon) {
    app_ = Wide(name);
    app_icon_ = WidePath(icon);
    toasts_ = std::make_unique<Toasts>(id, [this](const std::string& alert) { AlertPressed(alert); });
    HWND window = GetAncestor(portal_, GA_ROOT);
    if (!portal_ || window == portal_) return "the app has no window";
    SetWindowTextW(window, Wide(name).c_str());
    if (icon.empty()) return std::nullopt;
    const std::wstring file = WidePath(icon);
    const UINT dpi = FlutterDesktopGetDpiForHWND(window);
    const HICON now[] = {Icon(file, GetSystemMetricsForDpi(SM_CXSMICON, dpi)), Icon(file, GetSystemMetricsForDpi(SM_CXICON, dpi))};
    if (!now[0] || !now[1]) {
      for (HICON each : now) {
        if (each) DestroyIcon(each);
      }
      return "there is no picture in " + icon;
    }
    for (const int each : {ICON_SMALL, ICON_BIG}) {
      SendMessageW(window, WM_SETICON, each, reinterpret_cast<LPARAM>(now[each]));
      if (icons_[each]) DestroyIcon(icons_[each]);
      icons_[each] = now[each];
    }
    return std::nullopt;
  }

  void AlertPressed(const std::string& name) {
    if (ending_) return;
    HWND window = GetAncestor(portal_, GA_ROOT);
    if (IsIconic(window)) ShowWindow(window, SW_RESTORE);
    SetForegroundWindow(window);
    channel_.InvokeMethod("alertPressed", std::make_unique<EncodableValue>(
                                              EncodableMap{{EncodableValue("name"), EncodableValue(name)}}));
  }

  flutter::PluginRegistrarWindows* registrar_;
  flutter::MethodChannel<EncodableValue> channel_;
  int delegate_ = 0;
  HWND portal_ = nullptr;  // the view of the portal
  std::map<std::string, std::unique_ptr<Loaded>> loaded_;
  std::map<HWND, Loaded*> watched_;  // the views, with null for the portal's
  Loaded* keyboard_ = nullptr;       // the portlet that has it, or null for the portal
  HICON icons_[2] = {};              // ICON_SMALL and ICON_BIG
  std::wstring app_, app_icon_;      // the name of the app, and its picture
  std::unique_ptr<Toasts> toasts_;
  bool leaving_ = false;             // whether the portal has agreed to the closing of the window
  bool ending_ = false;
};

}  // namespace

void PortdeckPluginRegisterWithRegistrar(FlutterDesktopPluginRegistrarRef registrar) {
  auto* windows =
      flutter::PluginRegistrarManager::GetInstance()->GetRegistrar<flutter::PluginRegistrarWindows>(registrar);
  windows->AddPlugin(std::make_unique<PortdeckPlugin>(windows));
}
