// What the portal knows of a portlet: one exported function and the calls below. Nothing here names Flutter.
// All calls and the callback happen on the main thread. Texts are UTF-8 and the callee's to copy.
#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

// The same number as `apiVersion` in Dart.
#define PORTDECK_API_VERSION 1

typedef struct PortdeckPortlet PortdeckPortlet;

// A message of the portlet: a JSON object with the field `type`.
typedef void (*PortdeckMessage)(void* context, const char* json);

typedef struct {
  uint32_t api_version;
  // Starts the portlet in `folder`, without a view. `data_folder` is where it may keep its own data; it can be NULL.
  // NULL if it cannot start; a message `failed` with the reason comes first.
  PortdeckPortlet* (*create)(const char* folder, const char* data_folder, PortdeckMessage on_message, void* context);
  // Opens a view of the kind `page`, `settings` or `help` in `parent`, and returns its number. `parent` is an NSView* on macOS,
  // a GtkContainer* on Linux and an HWND on Windows. `address` can be NULL. 0 if a view is open already, since a portlet has
  // one at a time. After its first picture comes the message `drawn`.
  int32_t (*open_view)(PortdeckPortlet* portlet, const char* kind, const char* address, void* parent);
  void (*resize_view)(PortdeckPortlet* portlet, int32_t view, int32_t width, int32_t height);
  // The portlet goes on without a view, and another one can be opened.
  void (*close_view)(PortdeckPortlet* portlet, int32_t view);
  // A message for the portlet. It waits until the portlet hears.
  void (*send)(PortdeckPortlet* portlet, const char* json);
  // Only when the app ends.
  void (*close)(PortdeckPortlet* portlet);
} PortdeckApi;

typedef const PortdeckApi* (*PortdeckEntry)(void);
#define PORTDECK_ENTRY "portdeck_portlet_api"

#ifdef __cplusplus
}
#endif
