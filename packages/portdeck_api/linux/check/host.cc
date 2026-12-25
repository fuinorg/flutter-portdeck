// Loads built portlets as an app does and checks what they answer.
// usage: check <portlet one> <portlet two> <library that finds no start of the engine> <portlet with broken code>
#include <dlfcn.h>
#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>
#include <cstdio>
#include <functional>
#include <string>
#include <utility>
#include <vector>
#include "../../macos/portdeck_api.h"

struct Loaded {
  std::vector<std::string> heard;
  const PortdeckApi* api = nullptr;
  PortdeckPortlet* portlet = nullptr;
};

static int faults = 0;

static bool until(const std::function<bool()>& done) {
  const gint64 end = g_get_monotonic_time() + 8 * G_USEC_PER_SEC;
  while (!done()) {
    if (g_get_monotonic_time() > end) return false;
    if (!g_main_context_iteration(nullptr, FALSE)) g_usleep(1000);
  }
  return true;
}

static void check(const char* what, bool good) {
  printf("%s  %s\n", good ? "ok   " : "FAULT", what);
  fflush(stdout);
  if (!good) faults++;
}

static bool has(const Loaded& l, std::vector<std::string> parts) {
  for (auto& each : l.heard) {
    bool all = true;
    for (auto& part : parts) all = all && each.find(part) != std::string::npos;
    if (all) return true;
  }
  return false;
}

static void load(Loaded& l, const std::string& folder, const std::string& library) {
  void* handle = dlopen(library.c_str(), RTLD_NOW | RTLD_LOCAL);
  auto entry = handle ? reinterpret_cast<PortdeckEntry>(dlsym(handle, PORTDECK_ENTRY)) : nullptr;
  if (!entry) {
    printf("%s\n", dlerror());
    return;
  }
  l.api = entry();
  l.portlet = l.api->create(folder.c_str(), "/tmp/data of it", [](void* context, const char* json) {
    static_cast<Loaded*>(context)->heard.push_back(json);
  }, &l);
}

static bool holds_a_view(GtkWidget* box) {
  g_autoptr(GList) children = gtk_container_get_children(GTK_CONTAINER(box));
  return children != nullptr;
}

// What a window gets when the person leaves the app, comes back or minimizes it.
static void change(GtkWidget* window, GdkWindowState mask, GdkWindowState now) {
  GdkEvent* event = gdk_event_new(GDK_WINDOW_STATE);
  event->window_state.window = GDK_WINDOW(g_object_ref(gtk_widget_get_window(window)));
  event->window_state.changed_mask = mask;
  event->window_state.new_window_state = now;
  gtk_main_do_event(event);
  gdk_event_free(event);
}

int main(int count, char** arguments) {
  if (count != 5) return 2;
  gtk_init(nullptr, nullptr);
  const std::string one_folder = arguments[1], two_folder = arguments[2];

  // The app's own Dart code is in the process first, as in a real app.
  GtkWidget* window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  gtk_window_set_default_size(GTK_WINDOW(window), 800, 300);
  GtkWidget* halves = gtk_box_new(GTK_ORIENTATION_HORIZONTAL, 0);
  gtk_box_set_homogeneous(GTK_BOX(halves), TRUE);
  GtkWidget *left = gtk_event_box_new(), *right = gtk_event_box_new();
  gtk_box_pack_start(GTK_BOX(halves), left, TRUE, TRUE, 0);
  gtk_box_pack_start(GTK_BOX(halves), right, TRUE, TRUE, 0);
  gtk_container_add(GTK_CONTAINER(window), halves);
  GtkWidget* own_window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  g_autoptr(FlDartProject) project = fl_dart_project_new();
  FlView* own = fl_view_new(project);
  g_autoptr(FlStringCodec) codec = fl_string_codec_new();
  g_autoptr(FlBasicMessageChannel) channel = fl_basic_message_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(own)), "portdeck/portal", FL_MESSAGE_CODEC(codec));
  Loaded app;
  fl_basic_message_channel_set_message_handler(
      channel,
      [](FlBasicMessageChannel*, FlValue* message, FlBasicMessageChannelResponseHandle*, gpointer data) {
        static_cast<Loaded*>(data)->heard.push_back(fl_value_get_string(message));
      },
      &app, nullptr);
  gtk_container_add(GTK_CONTAINER(own_window), GTK_WIDGET(own));
  gtk_widget_realize(GTK_WIDGET(own));
  check("the app's own engine runs", until([&] { return has(app, {"\"host\""}); }));

  Loaded gone, empty, broken, one, two;
  load(gone, one_folder, arguments[3]);
  check("without the internal signal it does not start and says why",
        gone.api && !gone.portlet && has(gone, {"\"failed\"", "no way to run a portlet without a view"}));
  load(empty, "/tmp", two_folder + "/module.so");
  check("without its code it does not start and says why", !empty.portlet && has(empty, {"lacks lib/libapp.so"}));
  load(broken, arguments[4], two_folder + "/module.so");
  check("with broken code it does not start and says why", !broken.portlet && has(broken, {"the engine of the portlet did not start"}));

  load(one, one_folder, one_folder + "/module.so");
  load(two, two_folder, two_folder + "/module.so");
  if (!one.portlet || !two.portlet) {
    check("both portlets start", false);
    return 1;
  }
  // Sent before the portlet hears: it must wait.
  one.api->send(one.portlet, "{\"type\":\"list\",\"name\":\"a\"}");
  two.api->send(two.portlet, "{\"type\":\"list\",\"name\":\"a\"}");
  check("one answers without a view, with its own code", until([&] { return has(one, {"items", "\"who\":\"one\""}); }));
  check("two answers without a view, with its own code", until([&] { return has(two, {"items", "\"who\":\"two\""}); }));
  check("it knows its folders", has(one, {one_folder, "/tmp/data of it"}));

  gtk_widget_show_all(window);
  const int32_t first = one.api->open_view(one.portlet, "page", "probe:7", left);
  const int32_t other = two.api->open_view(two.portlet, "page", "probe:8", right);
  check("nothing is drawn yet", !has(one, {"\"drawn\""}) && !has(two, {"\"drawn\""}));
  check("a view opened later draws", first == 1 && until([&] { return has(one, {"\"drawn\"", "\"view\":1"}); }));
  check("so does the one of the other portlet", other == 1 && until([&] { return has(two, {"\"drawn\""}); }));
  check("the portlet knows what to show", until([&] { return has(one, {"place", "one: page probe:7"}); }) &&
                                              until([&] { return has(two, {"place", "two: page probe:8"}); }));
  check("a second view at the same time is refused", one.api->open_view(one.portlet, "help", nullptr, right) == 0);
  g_autoptr(GList) views = gtk_container_get_children(GTK_CONTAINER(left));
  check("a view has the size of its parent", gtk_widget_get_allocated_width(GTK_WIDGET(views->data)) == 400 &&
                                                 gtk_widget_get_allocated_height(GTK_WIDGET(views->data)) == 300);

  const auto none = static_cast<GdkWindowState>(0);
  const std::pair<GdkWindowState, GdkWindowState> changes[] = {{GDK_WINDOW_STATE_FOCUSED, none},
                                                               {GDK_WINDOW_STATE_ICONIFIED, GDK_WINDOW_STATE_ICONIFIED},
                                                               {GDK_WINDOW_STATE_ICONIFIED, GDK_WINDOW_STATE_FOCUSED}};
  const char* states[] = {"\"inactive\"", "\"hidden\"", "\"resumed\""};
  for (int i = 0; i < 3; i++) {
    one.heard.clear();
    change(window, changes[i].first, changes[i].second);
    const std::string what = std::string("the portlet hears that the app is ") + states[i];
    check(what.c_str(), until([&] { return has(one, {"\"state\"", states[i]}); }));
  }

  check("no portlet ran the code of the app", !has(one, {"\"host\""}) && !has(two, {"\"host\""}));
  one.api->close_view(one.portlet, first);
  check("a closed view is gone", !holds_a_view(left));
  one.heard.clear();
  one.api->send(one.portlet, "{\"type\":\"list\",\"name\":\"b\"}");
  check("without its view the portlet goes on", until([&] { return has(one, {"items", "\"b\""}); }));
  const int32_t again = one.api->open_view(one.portlet, "settings", nullptr, left);
  check("another view can be opened", again == 2 && until([&] { return has(one, {"\"drawn\"", "\"view\":2"}); }) &&
                                          until([&] { return has(one, {"place", "one: settings null"}); }));

  one.api->close(one.portlet);
  two.api->close_view(two.portlet, other);
  two.heard.clear();
  const int32_t alone = two.api->open_view(two.portlet, "page", "probe:9", right);
  check("when one ends the other goes on drawing", alone == 2 && until([&] { return has(two, {"\"drawn\"", "\"view\":2"}); }));
  two.api->close(two.portlet);
  check("both close", true);

  // The drawing thread of Flutter still works then, and must not lose what it draws into.
  for (int i = 0; i < 5; i++) {
    Loaded turning, beside;
    load(turning, one_folder, one_folder + "/module.so");
    load(beside, two_folder, two_folder + "/module.so");
    turning.api->open_view(turning.portlet, "page", "probe:turn", left);
    beside.api->open_view(beside.portlet, "page", "probe:10", right);
    int pictures = 0;
    const gulong counts = g_signal_connect_swapped(left, "draw", G_CALLBACK(+[](int* number) {
      ++*number;
      return FALSE;
    }), &pictures);
    const bool turns = until([&] { return has(turning, {"\"drawn\""}) && has(beside, {"\"drawn\""}) && pictures > 20; });
    g_signal_handler_disconnect(left, counts);
    turning.api->close(turning.portlet);
    beside.api->close(beside.portlet);
    check("a portlet ends while it draws", turns);
  }
  printf(faults == 0 ? "All good.\n" : "%d faults.\n", faults);
  return faults == 0 ? 0 : 1;
}
