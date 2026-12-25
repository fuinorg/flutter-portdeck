// The native side of a portlet on Linux: a Flutter engine of its own over the portlet's own libapp.so, and at most one view.
// The build compiles it once for each portlet. libflutter_linux_gtk.so is the app's, loaded once for all.
#include <epoxy/egl.h>
#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>
#include <string>
#include <vector>
#include "../macos/portdeck_api.h"

// The signal at which FlView starts its engine, see start. The check builds with another one.
#ifndef PORTDECK_STARTS_AT
#define PORTDECK_STARTS_AT "realize"
#endif

struct PortdeckPortlet {
  FlView* view = nullptr;  // one for the whole life of the portlet, see start
  GtkWidget* shelf = nullptr;  // a window that is never shown; it holds the view while none is open
  FlBasicMessageChannel* channel = nullptr;
  int32_t open = 0;  // the number of the open view, or 0
  int32_t views = 0;
  bool empty = false;  // whether Flutter had no picture when GTK asked for one last
  guint drawn = 0;     // what tells of the first picture, once it is there
  PortdeckMessage on_message = nullptr;
  void* context = nullptr;
  bool hears = false;
  std::vector<std::string> waiting;  // messages of the portal before the portlet hears
};

static std::string json_of(FlValue* message) {
  g_autoptr(FlJsonMessageCodec) codec = fl_json_message_codec_new();
  g_autofree gchar* json = fl_json_message_codec_encode(codec, message, nullptr);
  return json == nullptr ? "" : json;
}

static bool is_ready(const char* json) {
  g_autoptr(FlJsonMessageCodec) codec = fl_json_message_codec_new();
  g_autoptr(FlValue) message = fl_json_message_codec_decode(codec, json, nullptr);
  if (message == nullptr || fl_value_get_type(message) != FL_VALUE_TYPE_MAP) return false;
  FlValue* type = fl_value_lookup_string(message, "type");
  return type != nullptr && fl_value_get_type(type) == FL_VALUE_TYPE_STRING && g_str_equal(fl_value_get_string(type), "ready");
}

// The widget inside a FlView that draws and, once it is realized, starts the engine.
static GtkWidget* drawing_of(FlView* view) {
  GtkWidget* at = GTK_WIDGET(view);
  while (at != nullptr && GTK_IS_CONTAINER(at)) {
    g_autoptr(GList) children = gtk_container_get_children(GTK_CONTAINER(at));
    at = children == nullptr ? nullptr : GTK_WIDGET(children->data);
  }
  return at;
}

// On X11 GTK draws with GLX and Flutter with EGL, and a thread can use only one of them at a time: none can take its
// context while one of the other is current. Flutter leaves its own one behind when its view is realized or ends, and GTK would
// end the app.
static void take_turns() {
  gdk_gl_context_clear_current();
  eglMakeCurrent(eglGetCurrentDisplay(), EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
}

// Whether the engine runs. Flutter only logs a start that failed, but such an engine refuses every message at once.
static bool runs(PortdeckPortlet* p) {
  bool refused = false;
  // With a loop of its own the refusal is here right away, and nothing else happens meanwhile. The answer of an engine that runs
  // comes later; nobody waits for it then.
  GMainContext* loop = g_main_context_new();
  g_main_context_push_thread_default(loop);
  FlBinaryMessenger* messenger = fl_engine_get_binary_messenger(fl_view_get_engine(p->view));
  fl_binary_messenger_send_on_channel(
      messenger, "portdeck/runs", nullptr, nullptr,
      [](GObject* object, GAsyncResult* result, gpointer data) {
        g_autoptr(GError) error = nullptr;
        g_autoptr(GBytes) answer = fl_binary_messenger_send_on_channel_finish(FL_BINARY_MESSENGER(object), result, &error);
        *static_cast<bool*>(data) = error != nullptr;
      },
      &refused);
  while (g_main_context_iteration(loop, FALSE)) {
  }
  g_main_context_pop_thread_default(loop);
  g_main_context_unref(loop);
  return !refused;
}

// Starts the engine without a view anybody sees. "" or why that failed.
//
// Flutter has no public way to do that on Linux. An engine starts when its FlView gets a window, and only this first view shows
// what the portlet draws. So the view gets a window that is never shown, and moves from there into the app when the portal opens
// it. In each new window the view would start its engine again. What does that is taken off once the engine runs. With it goes
// the question of this engine whether the window may close: that is up to the portal.
static std::string start(PortdeckPortlet* p) {
  GtkWidget* drawing = drawing_of(p->view);
  const guint signal = g_signal_lookup(PORTDECK_STARTS_AT, GTK_TYPE_WIDGET);
  const auto match = static_cast<GSignalMatchType>(G_SIGNAL_MATCH_ID | G_SIGNAL_MATCH_DATA);
  const gulong starts =
      drawing == nullptr ? 0 : g_signal_handler_find(drawing, match, signal, 0, nullptr, nullptr, p->view);
  if (starts == 0) {
    return "this version of Flutter has no way to run a portlet without a view: FlView does not start its engine at the signal "
           "\"" PORTDECK_STARTS_AT "\"";
  }
  take_turns();
  gtk_widget_realize(GTK_WIDGET(p->view));
  take_turns();
  g_signal_handler_disconnect(drawing, starts);
  return runs(p) ? "" : "the engine of the portlet did not start";
}

// An engine that ends also ends the EGL display, which the engine of the app and those of the other portlets share, on Wayland
// GTK as well. So the display stays open until the process ends. All of them call it through this pointer of libepoxy.
static void keep_display() {
  epoxy_eglTerminate = [](EGLDisplay) -> EGLBoolean { return EGL_TRUE; };
}

static void send(PortdeckPortlet* p, const char* json) {
  if (!p->hears) {
    p->waiting.emplace_back(json);
    return;
  }
  g_autoptr(FlValue) message = fl_value_new_string(json);
  fl_basic_message_channel_send(p->channel, message, nullptr, nullptr, nullptr);
}

static void heard(FlBasicMessageChannel* channel, FlValue* message, FlBasicMessageChannelResponseHandle* handle, gpointer data) {
  auto* p = static_cast<PortdeckPortlet*>(data);
  const std::string json = fl_value_get_type(message) == FL_VALUE_TYPE_STRING ? fl_value_get_string(message) : "";
  g_autoptr(FlValue) nothing = fl_value_new_string("");
  fl_basic_message_channel_respond(channel, handle, nothing, nullptr);
  if (json.empty()) return;
  if (!p->hears && is_ready(json.c_str())) {
    p->hears = true;
    for (auto& each : p->waiting) send(p, each.c_str());
    p->waiting.clear();
  }
  p->on_message(p->context, json.c_str());
}

// Flutter tells of a first picture only once, and that one may have been drawn on the shelf. But its widget answers GTK's request
// to draw with FALSE as long as it has no picture, and only then what is connected after it is asked.
static gboolean asked(PortdeckPortlet* p) {
  p->empty = false;
  return FALSE;
}

static gboolean had_none(PortdeckPortlet* p) {
  p->empty = true;
  return FALSE;
}

static void unwatch(PortdeckPortlet* p) {
  if (p->drawn != 0) g_source_remove(p->drawn);
  p->drawn = 0;
  g_signal_handlers_disconnect_by_data(p->view, p);
  g_signal_handlers_disconnect_by_data(drawing_of(p->view), p);
}

static gboolean tell_drawn(PortdeckPortlet* p) {
  p->drawn = 0;
  g_autoptr(FlValue) message = fl_value_new_map();
  fl_value_set_string_take(message, "type", fl_value_new_string("drawn"));
  fl_value_set_string_take(message, "view", fl_value_new_int(p->open));
  p->on_message(p->context, json_of(message).c_str());
  return G_SOURCE_REMOVE;
}

// GTK brings the picture to the screen after this. It may also have waited for it for a while; what happened meanwhile is told to
// the portal first, or it would hear of the picture before it knows that the view is open and has the keyboard.
static gboolean answered(PortdeckPortlet* p) {
  if (p->empty) return FALSE;
  unwatch(p);
  p->drawn = g_idle_add(G_SOURCE_FUNC(tell_drawn), p);
  return FALSE;
}

static void move(PortdeckPortlet* p, GtkWidget* to) {
  GtkWidget* view = GTK_WIDGET(p->view);
  take_turns();
  gtk_container_remove(GTK_CONTAINER(gtk_widget_get_parent(view)), view);
  gtk_container_add(GTK_CONTAINER(to), view);
  gtk_widget_realize(view);
  take_turns();
}

// Flutter tells the portlet what becomes of the window its engine started in, and that is the shelf. So what it says of a window
// is said here of the one the view is in, in the same words.
static gboolean window_changed(PortdeckPortlet* p, GdkEvent* event) {
  const int hidden = GDK_WINDOW_STATE_WITHDRAWN | GDK_WINDOW_STATE_ICONIFIED;
  const int now = event->window_state.new_window_state;
  if ((event->window_state.changed_mask & (hidden | GDK_WINDOW_STATE_FOCUSED)) == 0) return FALSE;
  const char* state = (now & hidden) != 0                     ? "AppLifecycleState.hidden"
                      : (now & GDK_WINDOW_STATE_FOCUSED) != 0 ? "AppLifecycleState.resumed"
                                                              : "AppLifecycleState.inactive";
  g_autoptr(FlStringCodec) codec = fl_string_codec_new();
  g_autoptr(FlBasicMessageChannel) channel = fl_basic_message_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(p->view)), "flutter/lifecycle", FL_MESSAGE_CODEC(codec));
  g_autoptr(FlValue) message = fl_value_new_string(state);
  fl_basic_message_channel_send(channel, message, nullptr, nullptr, nullptr);
  return FALSE;
}

static void close_view(PortdeckPortlet* p, int32_t view) {
  if (view == 0 || view != p->open) return;
  unwatch(p);
  g_signal_handlers_disconnect_by_data(gtk_widget_get_toplevel(GTK_WIDGET(p->view)), p);
  move(p, p->shelf);
  p->open = 0;
}

static void close_portlet(PortdeckPortlet* p) {
  close_view(p, p->open);
  fl_basic_message_channel_set_message_handler(p->channel, nullptr, nullptr, nullptr);
  g_object_unref(p->channel);
  take_turns();
  // The engine ends with the view. Its drawing thread may still use the view until then, so that goes last.
  gtk_widget_destroy(p->shelf);
  g_object_unref(p->view);
  take_turns();
  delete p;
}

static PortdeckPortlet* create(const char* folder, const char* data_folder, PortdeckMessage on_message, void* context) {
  auto failed = [&](const std::string& why) -> PortdeckPortlet* {
    g_autoptr(FlValue) message = fl_value_new_map();
    fl_value_set_string_take(message, "type", fl_value_new_string("failed"));
    fl_value_set_string_take(message, "reason", fl_value_new_string(why.c_str()));
    on_message(context, json_of(message).c_str());
    return nullptr;
  };
  g_autofree gchar* code = g_build_filename(folder, "lib", "libapp.so", nullptr);
  g_autofree gchar* assets = g_build_filename(folder, "flutter_assets", nullptr);
  if (!g_file_test(code, G_FILE_TEST_IS_REGULAR) || !g_file_test(assets, G_FILE_TEST_IS_DIR)) {
    return failed("the portlet lacks lib/libapp.so or flutter_assets");
  }
  keep_display();
  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_aot_library_path(project, code);
  fl_dart_project_set_assets_path(project, assets);
  const char* arguments[] = {folder, data_folder == nullptr ? "" : data_folder, nullptr};
  fl_dart_project_set_dart_entrypoint_arguments(project, const_cast<char**>(arguments));

  auto* p = new PortdeckPortlet();
  p->on_message = on_message;
  p->context = context;
  p->view = FL_VIEW(g_object_ref_sink(fl_view_new(project)));
  // Black by default, which would flash up before the first picture.
  const GdkRGBA clear = {0, 0, 0, 0};
  fl_view_set_background_color(p->view, &clear);
  p->shelf = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  gtk_container_add(GTK_CONTAINER(p->shelf), GTK_WIDGET(p->view));
  gtk_widget_show(GTK_WIDGET(p->view));
  g_autoptr(FlStringCodec) codec = fl_string_codec_new();
  p->channel = fl_basic_message_channel_new(fl_engine_get_binary_messenger(fl_view_get_engine(p->view)), "portdeck/portal",
                                            FL_MESSAGE_CODEC(codec));
  fl_basic_message_channel_set_message_handler(p->channel, heard, p, nullptr);
  const std::string why = start(p);
  if (!why.empty()) {
    close_portlet(p);
    return failed(why);
  }
  return p;
}

static int32_t open_view(PortdeckPortlet* p, const char* kind, const char* address, void* parent) {
  if (p->open != 0 || parent == nullptr) return 0;
  p->open = ++p->views;
  g_autoptr(FlValue) message = fl_value_new_map();
  fl_value_set_string_take(message, "type", fl_value_new_string("view"));
  fl_value_set_string_take(message, "kind", fl_value_new_string(kind));
  if (address != nullptr) fl_value_set_string_take(message, "address", fl_value_new_string(address));
  send(p, json_of(message).c_str());
  g_signal_connect_swapped(p->view, "draw", G_CALLBACK(asked), p);
  g_signal_connect_data(drawing_of(p->view), "draw", G_CALLBACK(had_none), p, nullptr,
                        static_cast<GConnectFlags>(G_CONNECT_SWAPPED | G_CONNECT_AFTER));
  g_signal_connect_data(p->view, "draw", G_CALLBACK(answered), p, nullptr,
                        static_cast<GConnectFlags>(G_CONNECT_SWAPPED | G_CONNECT_AFTER));
  move(p, GTK_WIDGET(parent));
  g_signal_connect_swapped(gtk_widget_get_toplevel(GTK_WIDGET(parent)), "window-state-event", G_CALLBACK(window_changed), p);
  return p->open;
}

// GTK sizes the view with its parent.
static void resize_view(PortdeckPortlet*, int32_t, int32_t, int32_t) {}

extern "C" __attribute__((visibility("default"))) const PortdeckApi* portdeck_portlet_api(void) {
  static const PortdeckApi api = {PORTDECK_API_VERSION, create, open_view, resize_view, close_view, send, close_portlet};
  return &api;
}
