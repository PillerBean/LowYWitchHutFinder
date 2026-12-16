cmake_minimum_required(VERSION 3.21)

project(LowYWitchHutFinder VERSION 0.1.0 LANGUAGES C CXX)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

option(LYWH_BUILD_GUI "Build the Qt 6 desktop application" ON)
option(LYWH_BUILD_TESTS "Build native tests" ON)

# ---------------------------------------------------------------------------
# cubiomes algorithm port (v0.1; see src/core/worldgen/cubiomes_port/PORT_NOTES.md)
# This is compiled in as an independently maintained C11 unit. reference/cubiomes
# is only a read-only submodule and is NOT built.
# ---------------------------------------------------------------------------
set(CUBIOMES_PORT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/src/core/worldgen/cubiomes_port")
add_library(lysh_cubiomes_port STATIC
  "${CUBIOMES_PORT_DIR}/biomes.c"
  "${CUBIOMES_PORT_DIR}/biomenoise.c"
  "${CUBIOMES_PORT_DIR}/generator.c"
  "${CUBIOMES_PORT_DIR}/layers.c"
  "${CUBIOMES_PORT_DIR}/noise.c"
  "${CUBIOMES_PORT_DIR}/terrainnoise.c"
  "${CUBIOMES_PORT_DIR}/sin.c"
  "${CUBIOMES_PORT_DIR}/xrms.c"
)
target_include_directories(lysh_cubiomes_port PUBLIC "${CUBIOMES_PORT_DIR}")
if(MSVC)
  target_compile_definitions(lysh_cubiomes_port PRIVATE _CRT_SECURE_NO_WARNINGS)
  target_compile_options(lysh_cubiomes_port PRIVATE /W0 /fp:precise /source-charset:utf-8)
else()
  target_compile_options(lysh_cubiomes_port PRIVATE -O2 -ffp-contract=off -w)
endif()

# ---------------------------------------------------------------------------
# core: pure C++20, no Qt
# ---------------------------------------------------------------------------
add_library(lywh_core STATIC
  src/core/model/types.cpp
  src/core/worldgen/cubiomes_adapter.cpp
  src/core/search/search_engine.cpp
)
target_include_directories(lywh_core PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/src")
target_link_libraries(lywh_core PUBLIC lysh_cubiomes_port)
find_package(Threads REQUIRED)
target_link_libraries(lywh_core PUBLIC Threads::Threads)
if(MSVC)
  target_compile_options(lywh_core PRIVATE /W4 /utf-8 /fp:precise)
else()
  target_compile_options(lywh_core PRIVATE -Wall -Wextra -O2)
endif()

# ---------------------------------------------------------------------------
# app: application/use-case layer, also no Qt
# ---------------------------------------------------------------------------
add_library(lywh_app STATIC
  src/app/search_job.cpp
)
target_link_libraries(lywh_app PUBLIC lywh_core)
if(MSVC)
  target_compile_options(lywh_app PRIVATE /W4 /utf-8 /fp:precise)
else()
  target_compile_options(lywh_app PRIVATE -Wall -Wextra -O2)
endif()

# ---------------------------------------------------------------------------
# Tests (console, no Qt)
# ---------------------------------------------------------------------------
if(LYWH_BUILD_TESTS AND EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/tests/test_core.cpp")
  enable_testing()
  add_executable(lywh_tests tests/test_core.cpp)
  target_link_libraries(lywh_tests PRIVATE lywh_app)
  set_target_properties(lywh_tests PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
  )
  if(MSVC)
    target_compile_options(lywh_tests PRIVATE /utf-8 /W3)
  endif()
  add_test(NAME lywh_core_tests COMMAND lywh_tests)
endif()

# ---------------------------------------------------------------------------
# Qt 6 desktop application (minimal v0.1 UI)
# ---------------------------------------------------------------------------
if(LYWH_BUILD_GUI)
  find_package(Qt6 6.7 REQUIRED COMPONENTS Widgets LinguistTools)
  set(CMAKE_AUTOMOC ON)
  set(CMAKE_AUTORCC ON)

  file(GLOB LYWH_UI_SOURCES CONFIGURE_DEPENDS
    "${CMAKE_CURRENT_SOURCE_DIR}/src/ui/*.cpp"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/ui/*.h"
  )

  qt_add_executable(LowYWitchHutFinder WIN32
    src/main.cpp
    ${LYWH_UI_SOURCES}
  )
  target_link_libraries(LowYWitchHutFinder PRIVATE lywh_app Qt6::Widgets)
  target_compile_options(LowYWitchHutFinder PRIVATE /utf-8)
  target_include_directories(LowYWitchHutFinder PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/src")
  set_target_properties(LowYWitchHutFinder PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
    WIN32_EXECUTABLE TRUE
  )
  if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/resources/app.rc")
    target_sources(LowYWitchHutFinder PRIVATE resources/app.rc)
  endif()
  if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/resources/resources.qrc")
    target_sources(LowYWitchHutFinder PRIVATE resources/resources.qrc)
  endif()

  # External translations: compile .ts -> .qm and copy next to the executable.
  # The .qm files are deliberately NOT embedded in the binary.
  file(GLOB LYWH_I18N_TS CONFIGURE_DEPENDS "${CMAKE_CURRENT_SOURCE_DIR}/i18n/*.ts")
  if(LYWH_I18N_TS)
    set(LYWH_I18N_QM_FILES)
    foreach(ts_file IN LISTS LYWH_I18N_TS)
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
      list(APPEND LYWH_I18N_QM_FILES "${qm_file}")
    endforeach()
    add_custom_target(lywh_i18n ALL DEPENDS ${LYWH_I18N_QM_FILES})
    add_dependencies(LowYWitchHutFinder lywh_i18n)
    add_custom_command(TARGET LowYWitchHutFinder POST_BUILD
      COMMAND ${CMAKE_COMMAND} -E make_directory "$<TARGET_FILE_DIR:LowYWitchHutFinder>/i18n"
      COMMAND ${CMAKE_COMMAND} -E copy_if_different ${LYWH_I18N_QM_FILES}
              "$<TARGET_FILE_DIR:LowYWitchHutFinder>/i18n/"
      COMMENT "Copy external translations"
      VERBATIM
    )
  endif()
endif()
