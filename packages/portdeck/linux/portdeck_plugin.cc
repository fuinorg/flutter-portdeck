// The native side of the portal: loads the library of each portlet, passes messages on, and places the views.
#include "include/portdeck/portdeck_plugin.h"
#include <dlfcn.h>
#include <epoxy/egl.h>
#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>
#include <cmath>
#include <map>
#include <string>
#include "../macos/portdeck/Sources/portdeck/portdeck_api.h"

// What the portal keeps for a loaded portlet.
struct Loaded {
  std::string name;
  std::string said;  // its last message while it is loaded
  const PortdeckApi* api = nullptr;
  PortdeckPortlet* portlet = nullptr;
  int32_t view = 0;            // the open view, or 0
  GtkWidget* box = nullptr;    // holds the view
  GdkRectangle area = {};      // where it belongs, from the upper left corner of the portal
};

struct Portal {
  FlMethodChannel* channel = nullptr;
  GtkWidget* view = nullptr;     // that of the app itself
  GtkWidget* window = nullptr;
  GtkWidget* overlay = nullptr;  // holds the view of the app and above it those of the portlets
  GtkGesture* clicks = nullptr;
  std::string unfit;             // why no portlet can be loaded, or ""
  std::map<std::string, Loaded*> loaded;
  std::string keyboard;          // the portlet that has it, or "" for the portal
};
static Portal portal;

static FlMethodResponse* success(FlValue* value = nullptr) {
  return FL_METHOD_RESPONSE(fl_method_success_response_new(value));
}

static FlMethodResponse* failure(const std::string& why) {
  return FL_METHOD_RESPONSE(fl_method_error_response_new("portlet", why.c_str(), nullptr));
}

// The field of a map as a text, or null.
static const char* text(FlValue* map, const char* key) {
  FlValue* value = fl_value_lookup_string(map, key);
  return value != nullptr && fl_value_get_type(value) == FL_VALUE_TYPE_STRING ? fl_value_get_string(value) : nullptr;
}

static double number(FlValue* map, const char* key) { return fl_value_get_float(fl_value_lookup_string(map, key)); }

static bool within(GtkWidget* widget, GtkWidget* parent) {
  return widget != nullptr && parent != nullptr && (widget == parent || gtk_widget_is_ancestor(widget, parent));
}

static bool has_keyboard(Loaded* l) { return within(gtk_window_get_focus(GTK_WINDOW(portal.window)), l->box); }

static void focus(Loaded* l) {
  if (!has_keyboard(l)) gtk_widget_child_focus(l->box, GTK_DIR_TAB_FORWARD);
}

static gulong handler(GtkWidget* from, const char* signal) {
  const auto match = static_cast<GSignalMatchType>(G_SIGNAL_MATCH_ID | G_SIGNAL_MATCH_DATA);
  return g_signal_handler_find(from, match, g_signal_lookup(signal, GTK_TYPE_WIDGET), 0, nullptr, nullptr, portal.view);
}

// Puts the view of the app into a container that can hold others above it. "" or why that is not possible.
//
// The runner Flutter generates puts it straight into the window, and it has started its engine there already. In the new
// container it would do so once more. So what starts it is held back meanwhile. Nothing is drawn yet, so nobody sees the move.
static std::string stack() {
  GtkWidget* parent = gtk_widget_get_parent(portal.view);
  gulong starts = 0;
  GtkWidget* drawing = portal.view;
  const bool runs = gtk_widget_get_realized(portal.view);
  if (runs) {
    while (drawing != nullptr && GTK_IS_CONTAINER(drawing)) {
      g_autoptr(GList) children = gtk_container_get_children(GTK_CONTAINER(drawing));
      drawing = children == nullptr ? nullptr : GTK_WIDGET(children->data);
    }
    starts = drawing == nullptr ? 0 : handler(drawing, "realize");
    if (starts == 0) {
      return "this version of Flutter does not let the portal place portlets: FlView does not start its engine at the signal "
             "\"realize\"";
    }
    g_signal_handler_block(drawing, starts);
  }
  g_object_ref(portal.view);
  gtk_container_remove(GTK_CONTAINER(parent), portal.view);
  portal.overlay = gtk_overlay_new();
  gtk_container_add(GTK_CONTAINER(portal.overlay), portal.view);
  gtk_container_add(GTK_CONTAINER(parent), portal.overlay);
  gtk_widget_show(portal.overlay);
  g_object_unref(portal.view);
  if (runs) {
    // On X11 GTK draws with GLX and Flutter with EGL: none can take its context while one of the other is current.
    gdk_gl_context_clear_current();
    gtk_widget_realize(portal.view);
    eglMakeCurrent(eglGetCurrentDisplay(), EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
    g_signal_handler_unblock(drawing, starts);
  }
  return "";
}

// "" or why the portal does not stay in charge of the end of the app: when the window should close, the view of the app has to
// ask the portal. The views of portlets never ask, see portlet_shell.cc.
static std::string in_charge() {
  if (handler(portal.window, "delete-event") != 0) return "";
  return "this version of Flutter does not let the portal ask about unsaved input: FlView does not hear \"delete-event\" of its "
         "window";
}

static void heard(void* context, const char* json) {
  auto* l = static_cast<Loaded*>(context);
  if (l->portlet == nullptr) l->said = json;
  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "id", fl_value_new_string(l->name.c_str()));
  fl_value_set_string_take(args, "json", fl_value_new_string(json));
  fl_method_channel_invoke_method(portal.channel, "message", args, nullptr, nullptr, nullptr);
}

// The reason in the message `failed`. It is told as well, but this answer may arrive first.
static std::string reason(const std::string& json) {
  g_autoptr(FlJsonMessageCodec) codec = fl_json_message_codec_new();
  g_autoptr(FlValue) message = fl_json_message_codec_decode(codec, json.c_str(), nullptr);
  const bool map = message != nullptr && fl_value_get_type(message) == FL_VALUE_TYPE_MAP;
  const char* why = map ? text(message, "reason") : nullptr;
  return why == nullptr ? "the portlet did not start" : why;
}

// A library stays loaded also if this fails: GTK may still use parts of it.
static FlMethodResponse* load(const std::string& name, const char* folder, const char* library, const char* data) {
  if (portal.loaded.count(name) != 0) return failure("the portlet is loaded already");
  if (portal.window == nullptr) return failure("the app has no window");
  if (!portal.unfit.empty()) return failure(portal.unfit);
  // Else the app would end without a question about unsaved input.
  if (const std::string why = in_charge(); !why.empty()) return failure(why);
  void* handle = dlopen(library, RTLD_NOW | RTLD_LOCAL);
  if (handle == nullptr) {
    const char* why = dlerror();
    return failure(std::string("its library cannot be loaded: ") + (why == nullptr ? "no reason given" : why));
  }
  auto entry = reinterpret_cast<PortdeckEntry>(dlsym(handle, PORTDECK_ENTRY));
  const PortdeckApi* api = entry == nullptr ? nullptr : entry();
  if (api == nullptr) return failure("its library is not that of a portlet");
  if (api->api_version != PORTDECK_API_VERSION) {
    return failure("its library speaks version " + std::to_string(api->api_version) + " of the portlet API, the app version " +
                   std::to_string(PORTDECK_API_VERSION));
  }
  auto* l = new Loaded();
  l->name = name;
  l->api = api;
  l->portlet = api->create(folder, data, heard, l);
  if (l->portlet == nullptr) {
    const std::string why = reason(l->said);
    delete l;
    return failure(why);
  }
  portal.loaded[name] = l;
  return success();
}

static void take_area(Loaded* l, FlValue* args) {
  // Both edges are rounded, so that views side by side leave no gap.
  const double left = number(args, "left"), top = number(args, "top");
  l->area.x = std::lround(left);
  l->area.y = std::lround(top);
  l->area.width = MAX(1, std::lround(left + number(args, "width")) - l->area.x);
  l->area.height = MAX(1, std::lround(top + number(args, "height")) - l->area.y);
}

// A hidden view is not resized: Flutter waits for a picture in the new size, and a hidden view draws none.
static void place(Loaded* l) {
  if (l->view == 0 || !gtk_widget_get_visible(l->box)) return;
  gtk_widget_queue_resize(l->box);
  l->api->resize_view(l->portlet, l->view, l->area.width, l->area.height);
}

static gboolean placed(GtkOverlay*, GtkWidget* box, GdkRectangle* at, gpointer) {
  for (auto& [name, l] : portal.loaded) {
    if (l->box != box) continue;
    *at = l->area;
    return TRUE;
  }
  return FALSE;
}

static FlMethodResponse* open_view(Loaded* l, const char* kind, const char* address) {
  g_autoptr(FlValue) none = fl_value_new_int(0);
  if (l->view != 0) return success(none);
  l->box = gtk_event_box_new();
  gtk_overlay_add_overlay(GTK_OVERLAY(portal.overlay), l->box);
  gtk_widget_show(l->box);
  gtk_widget_realize(l->box);
  l->view = l->api->open_view(l->portlet, kind, address, l->box);
  if (l->view == 0) {
    g_clear_pointer(&l->box, gtk_widget_destroy);
    return success(none);
  }
  g_autoptr(FlValue) view = fl_value_new_int(l->view);
  return success(view);
}

static void show_view(Loaded* l, bool shown) {
  if (l->box == nullptr) return;
  // Else the keys would go on to a view nobody sees.
  if (!shown && has_keyboard(l)) gtk_widget_grab_focus(portal.view);
  gtk_widget_set_visible(l->box, shown);
  if (shown) place(l);
}

static void close_view(Loaded* l) {
  if (l->view != 0) l->api->close_view(l->portlet, l->view);
  l->view = 0;
  g_clear_pointer(&l->box, gtk_widget_destroy);
}

static FlMethodResponse* browse(const char* url) {
  // Asked here once more: a link to a file or a program would start it.
  g_autofree gchar* scheme = url == nullptr ? nullptr : g_uri_parse_scheme(url);
  const bool web = scheme != nullptr && (g_ascii_strcasecmp(scheme, "https") == 0 || g_ascii_strcasecmp(scheme, "http") == 0);
  GtkWindow* window = GTK_WINDOW(portal.window);
  if (web && gtk_show_uri_on_window(window, url, GDK_CURRENT_TIME, nullptr)) return success();
  return failure("the browser did not take it");
}

// The desktop goes by the file it starts the app with; only the window can change while the app runs.
static FlMethodResponse* show_app(const char* name, const char* icon) {
  if (portal.window == nullptr) return failure("the app has no window");
  GtkWindow* window = GTK_WINDOW(portal.window);
  gtk_window_set_title(window, name);
  // On GNOME the runner of Flutter puts a title bar of its own there, with a title of its own.
  GtkWidget* bar = gtk_window_get_titlebar(window);
  if (bar != nullptr && GTK_IS_HEADER_BAR(bar)) gtk_header_bar_set_title(GTK_HEADER_BAR(bar), name);
  if (icon != nullptr && !gtk_window_set_icon_from_file(window, icon, nullptr)) {
    return failure(std::string("there is no picture in ") + icon);
  }
  return success();
}

static FlMethodResponse* answer(const std::string& method, FlValue* args) {
  if (method == "browse") return browse(text(args, "url"));
  if (method == "showApp") return show_app(text(args, "name"), text(args, "icon"));
  const char* id = text(args, "id");
  const std::string name = id == nullptr ? "" : id;
  if (method == "load") return load(name, text(args, "folder"), text(args, "library"), text(args, "data"));
  const auto found = portal.loaded.find(name);
  if (found == portal.loaded.end()) return failure("the portlet is not loaded");
  Loaded* l = found->second;
  if (method == "send") {
    l->api->send(l->portlet, text(args, "json"));
  } else if (method == "openView") {
    take_area(l, args);
    return open_view(l, text(args, "kind"), text(args, "address"));
  } else if (method == "placeView") {
    take_area(l, args);
    place(l);
  } else if (method == "showView") {
    show_view(l, fl_value_get_bool(fl_value_lookup_string(args, "shown")));
  } else if (method == "focusView") {
    if (l->view != 0 && gtk_widget_get_visible(l->box)) focus(l);
  } else if (method == "closeView") {
    close_view(l);
  } else {
    return FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  return success();
}

static void called(FlMethodChannel*, FlMethodCall* call, gpointer) {
  g_autoptr(FlMethodResponse) response = answer(fl_method_call_get_name(call), fl_method_call_get_args(call));
  fl_method_call_respond(call, response, nullptr);
}

// A press gives the keyboard to the side it goes to. A Flutter view alone does not take it.
static void pressed(GtkGesture* gesture, int, double, double, gpointer) {
  const GdkEvent* event = gtk_gesture_get_last_event(gesture, gtk_gesture_get_last_updated_sequence(gesture));
  GtkWidget* at = event == nullptr ? nullptr : gtk_get_event_widget(const_cast<GdkEvent*>(event));
  for (auto& [name, l] : portal.loaded) {
    if (within(at, l->box)) return focus(l);
  }
  if (within(at, portal.view)) gtk_widget_grab_focus(portal.view);
}

static void focus_moved(GtkWindow*, GtkWidget*, gpointer) {
  std::string now;
  for (auto& [name, l] : portal.loaded) {
    if (has_keyboard(l)) now = name;
  }
  if (now == portal.keyboard) return;
  portal.keyboard = now;
  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "id", now.empty() ? fl_value_new_null() : fl_value_new_string(now.c_str()));
  fl_method_channel_invoke_method(portal.channel, "keyboard", args, nullptr, nullptr, nullptr);
}

static void app_ends() {
  std::map<std::string, Loaded*> all;
  all.swap(portal.loaded);
  for (auto& [name, l] : all) {
    l->api->close(l->portlet);
    delete l;
  }
}

void portdeck_plugin_register_with_registrar(FlPluginRegistrar* registrar) {
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  portal.channel = fl_method_channel_new(fl_plugin_registrar_get_messenger(registrar), "portdeck/portlets", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(portal.channel, called, nullptr, nullptr);
  FlView* view = fl_plugin_registrar_get_view(registrar);
  if (view == nullptr) return;
  portal.view = GTK_WIDGET(view);
  GtkWidget* window = gtk_widget_get_toplevel(portal.view);
  if (!GTK_IS_WINDOW(window)) return;
  portal.window = window;
  portal.unfit = stack();
  if (!portal.unfit.empty()) return;
  g_signal_connect(portal.overlay, "get-child-position", G_CALLBACK(placed), nullptr);
  // Before the views get the press, since they do not pass it on.
  portal.clicks = gtk_gesture_multi_press_new(portal.overlay);
  gtk_gesture_single_set_button(GTK_GESTURE_SINGLE(portal.clicks), 0);
  gtk_event_controller_set_propagation_phase(GTK_EVENT_CONTROLLER(portal.clicks), GTK_PHASE_CAPTURE);
  g_signal_connect(portal.clicks, "pressed", G_CALLBACK(pressed), nullptr);
  g_signal_connect_after(portal.window, "set-focus", G_CALLBACK(focus_moved), nullptr);
  // A window that goes would take the views of the portlets with it.
  g_signal_connect(portal.window, "destroy", G_CALLBACK(app_ends), nullptr);
  GApplication* app = g_application_get_default();
  if (app != nullptr) g_signal_connect(app, "shutdown", G_CALLBACK(app_ends), nullptr);
  else g_warning("Portdeck: the app is no GApplication; its portlets are not closed when it ends");
}
