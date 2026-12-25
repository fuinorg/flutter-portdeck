// Takes the place of the runner's own in the check. It lets Dart click and type: the events go to GTK as those of the system do,
// so the check needs neither the pointer nor the keyboard of the person.
#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>
#include <cstring>
#include <initializer_list>
#include <map>
#include <string>
#include "my_application.h"

static GtkWidget* window = nullptr;
static GtkWidget* view = nullptr;  // that of the portal

// The first Flutter view in a widget.
static GtkWidget* view_in(GtkWidget* widget) {
  if (FL_IS_VIEW(widget)) return widget;
  if (!GTK_IS_CONTAINER(widget)) return nullptr;
  g_autoptr(GList) children = gtk_container_get_children(GTK_CONTAINER(widget));
  for (GList* each = children; each != nullptr; each = each->next) {
    if (GtkWidget* found = view_in(GTK_WIDGET(each->data))) return found;
  }
  return nullptr;
}

// Flutter tells events apart by their time.
static guint32 now() {
  static guint32 last = 0;
  const auto time = static_cast<guint32>(g_get_monotonic_time() / 1000);
  return last = MAX(time, last + 1);
}

static void put(GdkEvent* event, GdkDevice* device) {
  gdk_event_set_device(event, device);
  gtk_main_do_event(event);
  gdk_event_free(event);
}

// The lowest window at a place, as the system finds it; the place is measured from it then.
static GdkWindow* window_at(GdkWindow* in, double* x, double* y) {
  for (GList* each = gdk_window_peek_children(in); each != nullptr; each = each->next) {
    auto* child = GDK_WINDOW(each->data);
    int left, top;
    gdk_window_get_position(child, &left, &top);
    const bool inside = *x >= left && *y >= top && *x < left + gdk_window_get_width(child) && *y < top + gdk_window_get_height(child);
    if (!inside || !gdk_window_is_visible(child)) continue;
    *x -= left;
    *y -= top;
    return window_at(child, x, y);
  }
  return in;
}

static void click(double x, double y) {
  GdkSeat* seat = gdk_display_get_default_seat(gtk_widget_get_display(window));
  int left, top;
  gtk_widget_translate_coordinates(view, window, 0, 0, &left, &top);
  x += left;
  y += top;
  GdkWindow* at = window_at(gtk_widget_get_window(window), &x, &y);
  for (const auto type : {GDK_BUTTON_PRESS, GDK_BUTTON_RELEASE}) {
    GdkEvent* event = gdk_event_new(type);
    event->button.window = GDK_WINDOW(g_object_ref(at));
    event->button.time = now();
    event->button.x = x;
    event->button.y = y;
    event->button.button = GDK_BUTTON_PRIMARY;
    event->button.state = static_cast<GdkModifierType>(type == GDK_BUTTON_PRESS ? 0 : GDK_BUTTON1_MASK);
    put(event, gdk_seat_get_pointer(seat));
  }
}

static void key(guint value, bool down, guint state) {
  GdkDisplay* display = gtk_widget_get_display(window);
  g_autofree GdkKeymapKey* keys = nullptr;
  int count = 0;
  gdk_keymap_get_entries_for_keyval(gdk_keymap_get_for_display(display), value, &keys, &count);
  GdkEvent* event = gdk_event_new(down ? GDK_KEY_PRESS : GDK_KEY_RELEASE);
  event->key.window = GDK_WINDOW(g_object_ref(gtk_widget_get_window(window)));
  event->key.time = now();
  event->key.keyval = value;
  event->key.state = static_cast<GdkModifierType>(state);
  event->key.hardware_keycode = count == 0 ? 0 : keys[0].keycode;
  event->key.is_modifier = value == GDK_KEY_Control_L;
  event->key.string = g_strdup("");
  put(event, gdk_seat_get_keyboard(gdk_display_get_default_seat(display)));
}

// A window that is in front has the keyboard. Without a window manager, as on a screen for tests, nobody gives it to it.
static void take_keyboard() {
  if (gtk_window_has_toplevel_focus(GTK_WINDOW(window))) return;
  GdkEvent* event = gdk_event_new(GDK_FOCUS_CHANGE);
  event->focus_change.window = GDK_WINDOW(g_object_ref(gtk_widget_get_window(window)));
  event->focus_change.in = TRUE;
  put(event, gdk_seat_get_keyboard(gdk_display_get_default_seat(gtk_widget_get_display(window))));
}

// The color in the middle of the icon, such as "#006a6a".
static gchar* middle() {
  GdkPixbuf* icon = gtk_window_get_icon(GTK_WINDOW(window));
  if (icon == nullptr) return g_strdup("none");
  const guchar* at = gdk_pixbuf_read_pixels(icon) + gdk_pixbuf_get_height(icon) / 2 * gdk_pixbuf_get_rowstride(icon) +
                     gdk_pixbuf_get_width(icon) / 2 * gdk_pixbuf_get_n_channels(icon);
  return g_strdup_printf("#%02x%02x%02x", at[0], at[1], at[2]);
}

// ---- The desktop's part of notifications. The check has a bus of its own, so nothing reaches the person.

static GDBusConnection* bus = nullptr;
static std::map<guint32, std::string> alerts;  // what is shown
static guint32 last_alert = 0;

static void say(const char* signal, GVariant* with) {
  g_dbus_connection_emit_signal(bus, nullptr, "/org/freedesktop/Notifications", "org.freedesktop.Notifications", signal, with,
                                nullptr);
}

static void asked(GDBusConnection*, const char*, const char*, const char*, const char* method, GVariant* with,
                  GDBusMethodInvocation* invocation, gpointer) {
  guint32 id;
  if (strcmp(method, "CloseNotification") == 0) {
    g_variant_get(with, "(u)", &id);
    if (alerts.erase(id) > 0) say("NotificationClosed", g_variant_new("(uu)", id, 3));
    return g_dbus_method_invocation_return_value(invocation, nullptr);
  }
  const char *title, *text;
  g_variant_get_child(with, 1, "u", &id);
  g_variant_get_child(with, 3, "&s", &title);
  g_variant_get_child(with, 4, "&s", &text);
  if (id == 0) id = ++last_alert;
  // As a desktop does, which reads the text as markup.
  g_autofree gchar* plain = nullptr;
  if (!pango_parse_markup(text, -1, 0, nullptr, &plain, nullptr, nullptr)) plain = g_strdup("no markup");
  alerts[id] = std::string(title) + ": " + plain;
  g_dbus_method_invocation_return_value(invocation, g_variant_new("(u)", id));
}

static void own_desktop() {
  bus = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
  if (bus == nullptr) return;
  static GDBusNodeInfo* node = g_dbus_node_info_new_for_xml(
      "<node><interface name='org.freedesktop.Notifications'>"
      "<method name='Notify'><arg type='s' direction='in'/><arg type='u' direction='in'/><arg type='s' direction='in'/>"
      "<arg type='s' direction='in'/><arg type='s' direction='in'/><arg type='as' direction='in'/>"
      "<arg type='a{sv}' direction='in'/><arg type='i' direction='in'/><arg type='u' direction='out'/></method>"
      "<method name='CloseNotification'><arg type='u' direction='in'/></method></interface></node>",
      nullptr);
  static const GDBusInterfaceVTable table = {asked, nullptr, nullptr, {}};
  g_dbus_connection_register_object(bus, "/org/freedesktop/Notifications", node->interfaces[0], &table, nullptr, nullptr,
                                    nullptr);
  g_bus_own_name_on_connection(bus, "org.freedesktop.Notifications", G_BUS_NAME_OWNER_FLAGS_DO_NOT_QUEUE, nullptr, nullptr,
                               nullptr, nullptr);
}

static void called(FlMethodChannel*, FlMethodCall* call, gpointer) {
  const gchar* method = fl_method_call_get_name(call);
  FlValue* args = fl_method_call_get_args(call);
  g_autoptr(FlValue) result = nullptr;
  take_keyboard();
  if (strcmp(method, "app") == 0) {
    result = fl_value_new_list();
    g_autofree gchar* color = middle();
    fl_value_append_take(result, fl_value_new_string(gtk_window_get_title(GTK_WINDOW(window))));
    fl_value_append_take(result, fl_value_new_string(color));
  } else if (strcmp(method, "alerts") == 0) {
    result = fl_value_new_list();
    for (auto& [id, words] : alerts) fl_value_append_take(result, fl_value_new_string(words.c_str()));
  } else if (strcmp(method, "pressAlert") == 0) {
    if (!alerts.empty()) say("ActionInvoked", g_variant_new("(us)", alerts.rbegin()->first, "default"));
  } else if (strcmp(method, "quit") == 0) {
    // What the window gets when the person ends the app from the desktop.
    GdkEvent* event = gdk_event_new(GDK_DELETE);
    event->any.window = GDK_WINDOW(g_object_ref(gtk_widget_get_window(window)));
    gtk_main_do_event(event);
    gdk_event_free(event);
  } else if (strcmp(method, "close") == 0) {
    gtk_window_close(GTK_WINDOW(window));  // as the button in the title bar does
  } else if (fl_value_get_type(args) == FL_VALUE_TYPE_STRING) {
    const guint letter = gdk_unicode_to_keyval(fl_value_get_string(args)[0]);
    // On Linux the Control key does what Command does on macOS.
    const bool command = strcmp(method, "command") == 0;
    const guint held = command ? GDK_CONTROL_MASK : 0;
    if (command) key(GDK_KEY_Control_L, true, 0);
    key(letter, true, held);
    key(letter, false, held);
    if (command) key(GDK_KEY_Control_L, false, held);
  } else {
    // Dart sends a list of doubles, which arrives as one of numbers.
    auto at = [&](int index) { return fl_value_get_float(fl_value_get_list_value(args, index)); };
    click(at(0), at(1));
  }
  g_autoptr(FlMethodResponse) response = FL_METHOD_RESPONSE(fl_method_success_response_new(result));
  fl_method_call_respond(call, response, nullptr);
}

static void started(GtkApplication* app, gpointer) {
  window = GTK_WIDGET(gtk_application_get_windows(app)->data);
  view = view_in(window);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(fl_engine_get_binary_messenger(fl_view_get_engine(FL_VIEW(view))),
                                                   "check/input", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(channel, called, nullptr, nullptr);
  if (g_getenv("PORTDECK_CHECK") != nullptr) own_desktop();
}

int main(int argc, char** argv) {
  g_autoptr(MyApplication) app = my_application_new();
  g_signal_connect_after(app, "activate", G_CALLBACK(started), nullptr);
  return g_application_run(G_APPLICATION(app), argc, argv);
}
