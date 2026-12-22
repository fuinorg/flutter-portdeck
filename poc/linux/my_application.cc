// The host's window: its own Flutter view over the whole window, and above it one container per loaded module.
#include "my_application.h"
#include <dlfcn.h>
#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>
#include <map>
#include <string>
#include "flutter/generated_plugin_registrant.h"
#include "module_api.h"

struct _MyApplication {
  GtkApplication parent_instance;
};
G_DEFINE_TYPE(MyApplication, my_application, GTK_TYPE_APPLICATION)

struct Loaded {
  std::string id;
  GtkWidget* box = nullptr;
  PocModule* module = nullptr;
  const PocModuleApi* api = nullptr;
  gint64 began = 0;
};
static std::map<std::string, Loaded*> loaded;
static FlMethodChannel* channel = nullptr;
static GtkWidget* overlay = nullptr;
static FlView* host_view = nullptr;
static double inset_left = 0, inset_top = 0, inset_right = 0, inset_bottom = 0;

static void tell(const char* method, const std::string& id, const char* text) {
  g_autoptr(FlValue) args = fl_value_new_map();
  fl_value_set_string_take(args, "id", fl_value_new_string(id.c_str()));
  fl_value_set_string_take(args, "text", fl_value_new_string(text));
  fl_method_channel_invoke_method(channel, method, args, nullptr, nullptr, nullptr);
}

static void on_module_message(void* context, const char* json) {
  auto* l = static_cast<Loaded*>(context);
  if (g_str_equal(json, "{\"type\":\"ready\"}")) {
    g_autofree gchar* took = g_strdup_printf("%.1f", (g_get_monotonic_time() - l->began) / 1000.0);
    g_printerr("POC first frame of %s after %s ms\n", l->id.c_str(), took);
    tell("ready", l->id, took);
    return;
  }
  tell("message", l->id, json);
}

static gboolean place(GtkOverlay*, GtkWidget*, GdkRectangle* at, gpointer) {
  int w = gtk_widget_get_allocated_width(overlay), h = gtk_widget_get_allocated_height(overlay);
  at->x = inset_left;
  at->y = inset_top;
  at->width = MAX(1, w - inset_left - inset_right);
  at->height = MAX(1, h - inset_top - inset_bottom);
  return TRUE;
}

static void sized(GtkWidget*, GdkRectangle* at, gpointer data) {
  auto* l = static_cast<Loaded*>(data);
  if (l->module != nullptr) l->api->resize(l->module, at->width, at->height);
}

static std::string load(const std::string& id, const std::string& directory, const std::string& library) {
  auto* l = new Loaded();
  l->id = id;
  l->began = g_get_monotonic_time();
  void* handle = dlopen(library.c_str(), RTLD_NOW | RTLD_LOCAL | (g_getenv("POC_DEEPBIND") ? RTLD_DEEPBIND : 0));
  if (handle == nullptr) {
    std::string why = dlerror();
    delete l;
    return why;
  }
  auto entry = reinterpret_cast<PocModuleEntry>(dlsym(handle, POC_MODULE_ENTRY));
  l->api = entry == nullptr ? nullptr : entry();
  if (l->api == nullptr || l->api->api_version != POC_MODULE_API_VERSION) {
    delete l;
    dlclose(handle);
    return "the library is no module of this host's API version";
  }
  l->box = gtk_event_box_new();
  gtk_overlay_add_overlay(GTK_OVERLAY(overlay), l->box);
  g_signal_connect(l->box, "size-allocate", G_CALLBACK(sized), l);
  gtk_widget_show(l->box);
  l->module = l->api->create(l->box, directory.c_str(), on_module_message, l);
  g_printerr("POC create of %s returned after %.1f ms\n", l->id.c_str(), (g_get_monotonic_time() - l->began) / 1000.0);
  if (l->module == nullptr) {
    gtk_widget_destroy(l->box);
    delete l;
    return "the module did not start";
  }
  loaded[id] = l;
  return "";
}

static void show_only(const std::string& id) {
  for (auto& [each, l] : loaded) gtk_widget_set_visible(l->box, each == id);
  auto it = loaded.find(id);
  if (it != loaded.end()) gtk_widget_child_focus(it->second->box, GTK_DIR_TAB_FORWARD);
  else gtk_widget_grab_focus(GTK_WIDGET(host_view));
}

static bool within(GtkWidget* widget, GtkWidget* parent) {
  return widget != nullptr && (widget == parent || gtk_widget_is_ancestor(widget, parent));
}

// A click into the host or into a module moves GTK's keyboard focus there; a Flutter view alone does not take it.
static void any_event(GdkEvent* event, gpointer) {
  if (event->type == GDK_BUTTON_PRESS && g_getenv("POC_NO_FOCUS") == nullptr) {
    GtkWidget* at = gtk_get_event_widget(event);
    GtkWidget* top = gtk_widget_get_toplevel(overlay);
    GtkWidget* focus = GTK_IS_WINDOW(top) ? gtk_window_get_focus(GTK_WINDOW(top)) : nullptr;
    if (within(at, GTK_WIDGET(host_view))) {
      if (!within(focus, GTK_WIDGET(host_view))) gtk_widget_grab_focus(GTK_WIDGET(host_view));
    } else {
      for (auto& [id, l] : loaded)
        if (within(at, l->box) && !within(focus, l->box)) gtk_widget_child_focus(l->box, GTK_DIR_TAB_FORWARD);
    }
  }
  gtk_main_do_event(event);
}

static void called(FlMethodChannel*, FlMethodCall* call, gpointer) {
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  auto text = [&](const char* key) -> std::string { return fl_value_get_string(fl_value_lookup_string(args, key)); };
  auto number = [&](const char* key) { return fl_value_get_float(fl_value_lookup_string(args, key)); };
  g_autoptr(FlMethodResponse) reply = nullptr;
  if (g_str_equal(method, "load")) {
    std::string why = load(text("id"), text("directory"), text("library"));
    reply = why.empty() ? FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr))
                        : FL_METHOD_RESPONSE(fl_method_error_response_new("module", why.c_str(), nullptr));
  } else if (g_str_equal(method, "show")) {
    show_only(text("id"));
  } else if (g_str_equal(method, "send")) {
    auto it = loaded.find(text("id"));
    if (it != loaded.end()) it->second->api->send(it->second->module, text("json").c_str());
  } else if (g_str_equal(method, "close")) {
    auto it = loaded.find(text("id"));
    if (it != loaded.end()) {
      Loaded* l = it->second;
      loaded.erase(it);
      l->api->close(l->module);
      l->module = nullptr;
      gtk_widget_destroy(l->box);
      delete l;  // the library stays mapped: its code may still be named by GTK
    }
    gtk_widget_grab_focus(GTK_WIDGET(host_view));
  } else if (g_str_equal(method, "insets")) {
    inset_left = number("left"), inset_top = number("top");
    inset_right = number("right"), inset_bottom = number("bottom");
    gtk_widget_queue_resize(overlay);
  } else {
    reply = FL_METHOD_RESPONSE(fl_method_not_implemented_response_new());
  }
  if (reply == nullptr) reply = FL_METHOD_RESPONSE(fl_method_success_response_new(nullptr));
  fl_method_call_respond(call, reply, nullptr);
}

static void my_application_activate(GApplication* application) {
  GtkWindow* window = GTK_WINDOW(gtk_application_window_new(GTK_APPLICATION(application)));
  gtk_window_set_title(window, "Module trial");
  gtk_window_set_default_size(window, 1100, 720);
  // An engine that ends terminates the EGL display the whole process shares, on Wayland GTK's own too: kept open here.
  using Terminate = unsigned (*)(void*);
  auto* terminate = static_cast<Terminate*>(dlsym(RTLD_DEFAULT, "epoxy_eglTerminate"));
  if (terminate != nullptr && g_getenv("POC_EGL_TERMINATE") == nullptr) *terminate = [](void*) -> unsigned { return 1; };
  overlay = gtk_overlay_new();
  gdk_event_handler_set(any_event, nullptr, nullptr);
  gtk_container_add(GTK_CONTAINER(window), overlay);
  g_signal_connect(overlay, "get-child-position", G_CALLBACK(place), nullptr);
  g_autoptr(FlDartProject) project = fl_dart_project_new();
  host_view = fl_view_new(project);
  gtk_container_add(GTK_CONTAINER(overlay), GTK_WIDGET(host_view));
  fl_register_plugins(FL_PLUGIN_REGISTRY(host_view));
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  channel = fl_method_channel_new(fl_engine_get_binary_messenger(fl_view_get_engine(host_view)), "poc/modules",
                                  FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, called, nullptr, nullptr);
  gtk_widget_show_all(GTK_WIDGET(window));
  gtk_widget_grab_focus(GTK_WIDGET(host_view));
}

static void my_application_class_init(MyApplicationClass* klass) {
  G_APPLICATION_CLASS(klass)->activate = my_application_activate;
}
static void my_application_init(MyApplication*) {}
MyApplication* my_application_new() {
  g_set_prgname(APPLICATION_ID);
  return MY_APPLICATION(g_object_new(my_application_get_type(), "application-id", APPLICATION_ID, "flags",
                                     G_APPLICATION_NON_UNIQUE, nullptr));
}
