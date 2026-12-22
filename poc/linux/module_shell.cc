// The native side of a module drawn by Flutter: an engine and a view of its own, over the module's own compiled app.
#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>
#include <string>
#include <vector>
#include "module_api.h"

struct PocModule {
  FlView* view = nullptr;
  FlBasicMessageChannel* channel = nullptr;
  PocModuleMessage on_message = nullptr;
  void* context = nullptr;
  bool started = false;
  std::vector<std::string> waiting;  // messages of the host before the module's Dart code listens
};

static void post(PocModule* m, const char* json) {
  g_autoptr(FlValue) value = fl_value_new_string(json);
  fl_basic_message_channel_send(m->channel, value, nullptr, nullptr, nullptr);
}

static void heard(FlBasicMessageChannel* channel, FlValue* message, FlBasicMessageChannelResponseHandle* handle,
                  gpointer data) {
  auto* m = static_cast<PocModule*>(data);
  std::string json = fl_value_get_type(message) == FL_VALUE_TYPE_STRING ? fl_value_get_string(message) : "";
  g_autoptr(FlValue) nothing = fl_value_new_string("");
  fl_basic_message_channel_respond(channel, handle, nothing, nullptr);
  if (json == "{\"type\":\"listening\"}") {
    m->started = true;
    for (auto& each : m->waiting) post(m, each.c_str());
    m->waiting.clear();
    return;
  }
  if (!json.empty()) m->on_message(m->context, json.c_str());
}

static void first_frame(PocModule* m) { m->on_message(m->context, "{\"type\":\"ready\"}"); }

static PocModule* create(void* parent, const char* directory, PocModuleMessage on_message, void* context) {
  g_autofree gchar* app = g_build_filename(directory, "lib", "libapp.so", nullptr);
  g_autofree gchar* assets = g_build_filename(directory, "flutter_assets", nullptr);
  if (!g_file_test(app, G_FILE_TEST_IS_REGULAR) || !g_file_test(assets, G_FILE_TEST_IS_DIR)) {
    on_message(context, "{\"type\":\"failed\",\"reason\":\"the module lacks lib/libapp.so or flutter_assets\"}");
    return nullptr;
  }
  // On X11 GTK draws with GLX and Flutter with EGL: while GTK's context is current here, the engine cannot take its own.
  if (g_getenv("POC_KEEP_GL") == nullptr) gdk_gl_context_clear_current();
  auto* m = new PocModule();
  m->on_message = on_message;
  m->context = context;
  g_autoptr(FlDartProject) project = fl_dart_project_new();
  fl_dart_project_set_aot_library_path(project, app);
  fl_dart_project_set_assets_path(project, assets);
  gchar* arguments[] = {const_cast<gchar*>(directory), nullptr};  // main() of the module gets its folder
  fl_dart_project_set_dart_entrypoint_arguments(project, arguments);
  m->view = fl_view_new(project);
  g_autoptr(FlStringCodec) codec = fl_string_codec_new();
  m->channel = fl_basic_message_channel_new(fl_engine_get_binary_messenger(fl_view_get_engine(m->view)), "poc/host",
                                            FL_MESSAGE_CODEC(codec));
  fl_basic_message_channel_set_message_handler(m->channel, heard, m, nullptr);
  g_signal_connect_swapped(m->view, "first-frame", G_CALLBACK(first_frame), m);
  gtk_container_add(GTK_CONTAINER(parent), GTK_WIDGET(m->view));
  gtk_widget_show(GTK_WIDGET(m->view));
  return m;
}

static void resize(PocModule* m, int32_t width, int32_t height) {}  // GTK sizes the view with its parent

static void send(PocModule* m, const char* json) {
  if (m->started) post(m, json);
  else m->waiting.emplace_back(json);
}

static void close_module(PocModule* m) {
  g_signal_handlers_disconnect_by_data(m->view, m);
  fl_basic_message_channel_set_message_handler(m->channel, nullptr, nullptr, nullptr);
  g_object_unref(m->channel);
  gtk_widget_destroy(GTK_WIDGET(m->view));
  delete m;
}

extern "C" __attribute__((visibility("default"))) const PocModuleApi* poc_module_api(void) {
  static const PocModuleApi api = {POC_MODULE_API_VERSION, create, resize, send, close_module};
  return &api;
}
