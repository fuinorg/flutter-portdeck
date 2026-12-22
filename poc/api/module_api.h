// What a host knows of a module: one exported function and four calls. Nothing here names Flutter.
// `parent` is a GtkContainer* on Linux, an HWND on Windows, an NSView* on macOS. Paths are UTF-8.
#pragma once
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
#define POC_MODULE_API_VERSION 1
typedef struct PocModule PocModule;
// Called on the host's main thread only. `json` is one object with a `type`; it is the callee's to copy.
typedef void (*PocModuleMessage)(void* context, const char* json);
typedef struct {
  uint32_t api_version;
  // Starts the module in `parent`, with the files in `directory`. NULL and a message of type "failed" when it cannot.
  PocModule* (*create)(void* parent, const char* directory, PocModuleMessage on_message, void* context);
  void (*resize)(PocModule* module, int32_t width, int32_t height);
  void (*send)(PocModule* module, const char* json);
  void (*close)(PocModule* module);
} PocModuleApi;
typedef const PocModuleApi* (*PocModuleEntry)(void);
#define POC_MODULE_ENTRY "poc_module_api"
#ifdef __cplusplus
}
#endif
