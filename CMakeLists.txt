cmake_minimum_required(VERSION 3.21)

project(WitchFinder VERSION 0.2.0 LANGUAGES C CXX)

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
  set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

option(WITCHFINDER_BUILD_GUI "Build the Qt 6 QML desktop application" ON)
option(WITCHFINDER_BUILD_TESTS "Build native tests" ON)

# ---------------------------------------------------------------------------
# cubiomes algorithm port (MIT; see src/core/worldgen/cubiomes_port/PORT_NOTES.md)
# This is compiled in as an independently maintained C11 unit. reference/cubiomes
# is only a read-only submodule and is NOT built.
# ---------------------------------------------------------------------------
set(CUBIOMES_PORT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/src/core/worldgen/cubiomes_port")
add_library(witchfinder_cubiomes_port STATIC
  "${CUBIOMES_PORT_DIR}/biomes.c"
  "${CUBIOMES_PORT_DIR}/biomenoise.c"
  "${CUBIOMES_PORT_DIR}/generator.c"
  "${CUBIOMES_PORT_DIR}/layers.c"
  "${CUBIOMES_PORT_DIR}/noise.c"
  "${CUBIOMES_PORT_DIR}/terrainnoise.c"
  "${CUBIOMES_PORT_DIR}/sin.c"
  "${CUBIOMES_PORT_DIR}/xrms.c"
)
target_include_directories(witchfinder_cubiomes_port PUBLIC "${CUBIOMES_PORT_DIR}")
if(MSVC)
  target_compile_definitions(witchfinder_cubiomes_port PRIVATE _CRT_SECURE_NO_WARNINGS)
  target_compile_options(witchfinder_cubiomes_port PRIVATE /W0 /fp:precise /source-charset:utf-8)
else()
  target_compile_options(witchfinder_cubiomes_port PRIVATE -O2 -ffp-contract=off -w)
endif()

# ---------------------------------------------------------------------------
# core: pure C++20, no Qt
# ---------------------------------------------------------------------------
add_library(witchfinder_core STATIC
  src/core/model/types.cpp
  src/core/worldgen/cubiomes_adapter.cpp
  src/core/search/search_engine.cpp
)
target_include_directories(witchfinder_core PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}/src")
target_link_libraries(witchfinder_core PUBLIC witchfinder_cubiomes_port)
find_package(Threads REQUIRED)
target_link_libraries(witchfinder_core PUBLIC Threads::Threads)
if(MSVC)
  target_compile_options(witchfinder_core PRIVATE /W4 /utf-8 /fp:precise)
else()
  target_compile_options(witchfinder_core PRIVATE -Wall -Wextra -O2)
endif()

# ---------------------------------------------------------------------------
# app: application/use-case layer, also no Qt
# ---------------------------------------------------------------------------
add_library(witchfinder_app STATIC
  src/app/search_job.cpp
)
target_link_libraries(witchfinder_app PUBLIC witchfinder_core)
if(MSVC)
  target_compile_options(witchfinder_app PRIVATE /W4 /utf-8 /fp:precise)
else()
  target_compile_options(witchfinder_app PRIVATE -Wall -Wextra -O2)
endif()

# ---------------------------------------------------------------------------
# Tests (console, no Qt)
# ---------------------------------------------------------------------------
if(WITCHFINDER_BUILD_TESTS AND EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/tests/test_core.cpp")
  enable_testing()
  add_executable(witchfinder_tests tests/test_core.cpp)
  target_link_libraries(witchfinder_tests PRIVATE witchfinder_app)
  set_target_properties(witchfinder_tests PROPERTIES
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
  )
  if(MSVC)
    target_compile_options(witchfinder_tests PRIVATE /utf-8 /W3)
  endif()
  add_test(NAME witchfinder_core_tests COMMAND witchfinder_tests)
endif()

# ---------------------------------------------------------------------------
# Qt 6 QML desktop application (WitchFinder v0.2)
# ---------------------------------------------------------------------------
if(WITCHFINDER_BUILD_GUI)
  include(cmake/QmlUi.cmake)
endif()
