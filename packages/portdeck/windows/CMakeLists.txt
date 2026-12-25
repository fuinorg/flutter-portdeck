cmake_minimum_required(VERSION 3.14)
project(portdeck LANGUAGES CXX)

# Flutter goes by this name.
set(PLUGIN_NAME "portdeck_plugin")

add_library(${PLUGIN_NAME} SHARED portdeck_plugin.cpp)
apply_standard_settings(${PLUGIN_NAME})
set_target_properties(${PLUGIN_NAME} PROPERTIES CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)
target_include_directories(${PLUGIN_NAME} INTERFACE "${CMAKE_CURRENT_SOURCE_DIR}/include")
# portdeck_api.h lies with the plugin for macOS; there is one in each package.
target_include_directories(${PLUGIN_NAME} PRIVATE
  "${CMAKE_CURRENT_SOURCE_DIR}/include" "${CMAKE_CURRENT_SOURCE_DIR}/../macos/portdeck/Sources/portdeck")
target_link_libraries(${PLUGIN_NAME} PRIVATE flutter flutter_wrapper_plugin comctl32 ole32 runtimeobject shell32
  windowscodecs)

set(portdeck_bundled_libraries "" PARENT_SCOPE)
