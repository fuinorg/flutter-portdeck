# The names portdeck_plugin and portdeck_bundled_libraries are those Flutter's build expects.
cmake_minimum_required(VERSION 3.10)
project(portdeck LANGUAGES CXX)

add_library(portdeck_plugin SHARED portdeck_plugin.cc)
apply_standard_settings(portdeck_plugin)
target_compile_features(portdeck_plugin PRIVATE cxx_std_17)
set_target_properties(portdeck_plugin PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(portdeck_plugin PRIVATE FLUTTER_PLUGIN_IMPL)
target_include_directories(portdeck_plugin INTERFACE "${CMAKE_CURRENT_SOURCE_DIR}/include")
pkg_check_modules(EPOXY REQUIRED IMPORTED_TARGET epoxy)
target_link_libraries(portdeck_plugin PRIVATE flutter PkgConfig::GTK PkgConfig::EPOXY ${CMAKE_DL_LIBS})

set(portdeck_bundled_libraries "" PARENT_SCOPE)
