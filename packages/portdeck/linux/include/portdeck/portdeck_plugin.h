#pragma once
#include <flutter_linux/flutter_linux.h>

G_BEGIN_DECLS

// Called by the code Flutter generates for the app.
__attribute__((visibility("default"))) void portdeck_plugin_register_with_registrar(FlPluginRegistrar* registrar);

G_END_DECLS
