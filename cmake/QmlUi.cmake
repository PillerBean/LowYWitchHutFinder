# QML desktop UI target. The layout/visual language is adapted from SlimeFinder's
# QML interface (same author), recoloured with a purple witch theme and rewired
# to WitchFinder's own QmlBridge.
find_package(Qt6 6.7 REQUIRED COMPONENTS Quick QuickControls2 QuickLayouts Svg Network LinguistTools)

set(CMAKE_AUTOMOC ON)

set(WF_QML_DIR "${CMAKE_CURRENT_SOURCE_DIR}/src/ui/qml")

# Relative paths are required here: qt_add_qml_module embeds them into the
# module's resource tree, so the file list must be relative to the source dir
# (absolute paths trigger a QT_RESOURCE_ALIAS error).
file(GLOB WF_QML_TOP CONFIGURE_DEPENDS RELATIVE "${CMAKE_CURRENT_SOURCE_DIR}" "${WF_QML_DIR}/*.qml")
file(GLOB WF_QML_COMPONENTS CONFIGURE_DEPENDS RELATIVE "${CMAKE_CURRENT_SOURCE_DIR}" "${WF_QML_DIR}/components/*.qml")
file(GLOB WF_QML_PAGES CONFIGURE_DEPENDS RELATIVE "${CMAKE_CURRENT_SOURCE_DIR}" "${WF_QML_DIR}/pages/*.qml")
set(WF_QML_FILES ${WF_QML_TOP} ${WF_QML_COMPONENTS} ${WF_QML_PAGES})
if(NOT EXISTS "${WF_QML_DIR}/Main.qml")
  message(FATAL_ERROR "WitchFinder QML UI is missing: ${WF_QML_DIR}/Main.qml")
endif()
set_source_files_properties("${WF_QML_DIR}/Theme.qml" PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_executable(WitchFinderApp WIN32
  src/main.cpp
  src/ui/qml_bridge.cpp
  src/ui/qml_bridge.h
  src/ui/i18n.cpp
  src/ui/i18n.h
  src/ui/resource_monitor.cpp
  src/ui/resource_monitor.h
  resources/app.rc
)

set_target_properties(WitchFinderApp PROPERTIES
  OUTPUT_NAME "WitchFinder"
  WIN32_EXECUTABLE TRUE
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
)

# QML files are compiled into the module. External translations are NOT put in
# the QML module: i18n/*.qm stay as plain files next to the exe.
qt_add_qml_module(WitchFinderApp
  URI WitchFinder
  VERSION 1.0
  NO_IMPORT_SCAN
  QML_FILES ${WF_QML_FILES}
)

# loadFromModule()/import "WitchFinder" resolves the module's qmldir from the
# import paths; copy the generated module metadata next to the executable (the
# QML files themselves remain embedded in the resource system).
add_custom_command(TARGET WitchFinderApp POST_BUILD
  COMMAND ${CMAKE_COMMAND} -E copy_directory
          "${CMAKE_BINARY_DIR}/WitchFinder"
          "$<TARGET_FILE_DIR:WitchFinderApp>/WitchFinder"
  COMMENT "Copy WitchFinder QML module metadata next to executable"
  VERBATIM
)

# Vector icons (light/dark/muted) + the purple brand mark.
file(GLOB WF_ICON_FILES CONFIGURE_DEPENDS
  "${WF_QML_DIR}/assets/icons/*.svg" "${WF_QML_DIR}/assets/icons/*.png")
file(GLOB WF_ICON_WHITE_FILES CONFIGURE_DEPENDS "${WF_QML_DIR}/assets/icons-white/*.svg")
file(GLOB WF_ICON_MUTED_FILES CONFIGURE_DEPENDS "${WF_QML_DIR}/assets/icons-muted/*.svg")
qt_add_resources(WitchFinderApp "wf_icons"
  PREFIX "/icons"
  BASE "${WF_QML_DIR}/assets/icons"
  FILES ${WF_ICON_FILES})
qt_add_resources(WitchFinderApp "wf_icons_white"
  PREFIX "/icons-white"
  BASE "${WF_QML_DIR}/assets/icons-white"
  FILES ${WF_ICON_WHITE_FILES})
qt_add_resources(WitchFinderApp "wf_icons_muted"
  PREFIX "/icons-muted"
  BASE "${WF_QML_DIR}/assets/icons-muted"
  FILES ${WF_ICON_MUTED_FILES})

target_include_directories(WitchFinderApp PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/src")
target_link_libraries(WitchFinderApp PRIVATE
  witchfinder_app
  Qt6::Quick
  Qt6::QuickControls2
  Qt6::QuickLayouts
  Qt6::Svg
  Qt6::Network
  Qt6::Gui
)
if(MSVC)
  target_compile_options(WitchFinderApp PRIVATE /utf-8 /W3)
endif()
if(WIN32)
  target_link_libraries(WitchFinderApp PRIVATE pdh)
endif()

# External translations: compile .ts -> .qm and copy next to the executable.
# The .qm files are deliberately NOT embedded in the binary or QML module.
file(GLOB WITCHFINDER_I18N_TS CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/i18n/*.ts")
if(WITCHFINDER_I18N_TS)
  set(WITCHFINDER_I18N_QM_FILES)
  foreach(ts_file IN LISTS WITCHFINDER_I18N_TS)
    get_filename_component(ts_name "${ts_file}" NAME_WE)
    set(qm_file "${CMAKE_BINARY_DIR}/i18n/${ts_name}.qm")
    add_custom_command(
      OUTPUT "${qm_file}"
      COMMAND ${CMAKE_COMMAND} -E make_directory "${CMAKE_BINARY_DIR}/i18n"
      COMMAND Qt6::lrelease "${ts_file}" -qm "${qm_file}"
      DEPENDS "${ts_file}"
      COMMENT "lrelease ${ts_name}.ts"
      VERBATIM
    )
    list(APPEND WITCHFINDER_I18N_QM_FILES "${qm_file}")
  endforeach()
  add_custom_target(witchfinder_i18n ALL DEPENDS ${WITCHFINDER_I18N_QM_FILES})
  add_dependencies(WitchFinderApp witchfinder_i18n)
  add_custom_command(TARGET WitchFinderApp POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E make_directory "$<TARGET_FILE_DIR:WitchFinderApp>/i18n"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different ${WITCHFINDER_I18N_QM_FILES}
            "$<TARGET_FILE_DIR:WitchFinderApp>/i18n/"
    COMMENT "Copy external translations"
    VERBATIM
  )
endif()
