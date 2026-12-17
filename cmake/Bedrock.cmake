# ============================================================================
# WitchFinderBedrock.dll — isolated Bedrock cubiomes port (MIT)
#
# Usage from the top-level CMakeLists.txt (after `project(... LANGUAGES C CXX)`):
#
#     include(cmake/Bedrock.cmake)
#     target_link_libraries(witchfinder_core PUBLIC WitchFinderBedrock)
#
#   * `WitchFinderBedrock` is a SHARED library built from C sources only.  It
#     must never be compiled as C++ or merged into a target that also contains
#     the Java cubiomes port: both libraries define the same global C symbols
#     (setupGenerator, applySeed, getBiomeAt, ...), while this DLL only exports
#     the wf_bedrock_* API (cubiomes_bedrock_api.h).
#   * The DLL is written to ${CMAKE_BINARY_DIR}/bin (multi-config generators:
#     bin/<CONFIG>/WitchFinderBedrock.dll), next to WitchFinder.exe and the
#     native tests.  For a portable/install package, copy
#     $<TARGET_FILE:WitchFinderBedrock> next to the executable as well.
#   * `witchfinder_bedrock_copy_dll(<target>)` is an optional convenience that
#     adds a build dependency and copies the DLL next to an executable target
#     whose output directory is not ${CMAKE_BINARY_DIR}/bin.
#   * Consumers need the import library; linking the target (PUBLIC or
#     PRIVATE on a static library that is linked into the exe) is enough.
#     Source files only need `#include "core/worldgen/cubiomes_bedrock_api.h"`
#     (or "cubiomes_bedrock_api.h" via the PUBLIC include directory).
#
# MSVC: WINDOWS_EXPORT_ALL_SYMBOLS is explicitly OFF; the only exports are the
# __declspec(dllexport) functions in cubiomes_bedrock_api.c.
# MinGW/Unix: symbols are hidden and only the same WF_BEDROCK_API functions are
# exported.
# ============================================================================

if(TARGET WitchFinderBedrock)
  return()
endif()

get_filename_component(WF_BEDROCK_REPO_ROOT "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)
set(WF_BEDROCK_PORT_DIR "${WF_BEDROCK_REPO_ROOT}/src/core/worldgen/cubiomes_bedrock_port")
set(WF_BEDROCK_API_DIR  "${WF_BEDROCK_REPO_ROOT}/src/core/worldgen")
set(WF_BEDROCK_API_C    "${WF_BEDROCK_API_DIR}/cubiomes_bedrock_api.c")
set(WF_BEDROCK_API_H    "${WF_BEDROCK_API_DIR}/cubiomes_bedrock_api.h")

if(NOT EXISTS "${WF_BEDROCK_API_C}" OR NOT EXISTS "${WF_BEDROCK_API_H}")
  message(FATAL_ERROR "Bedrock port sources are missing under ${WF_BEDROCK_API_DIR}")
endif()

# Upstream cubiomes-bedrock files compiled into the DLL.  NOTE: this fork's
# finders.c (dungeon placement) calls initTerrainCache()/isSolidCached() from
# cave.c, so cave.c MUST be linked even though the upstream CMake target list
# omits it (upstream makefile includes cave.o).  tests.c has its own main and
# is deliberately not vendored.
set(WF_BEDROCK_PORT_SOURCES
  "${WF_BEDROCK_PORT_DIR}/biomenoise.c"
  "${WF_BEDROCK_PORT_DIR}/biomes.c"
  "${WF_BEDROCK_PORT_DIR}/cave.c"
  "${WF_BEDROCK_PORT_DIR}/finders.c"
  "${WF_BEDROCK_PORT_DIR}/generator.c"
  "${WF_BEDROCK_PORT_DIR}/jigsaw.c"
  "${WF_BEDROCK_PORT_DIR}/layers.c"
  "${WF_BEDROCK_PORT_DIR}/mt.c"
  "${WF_BEDROCK_PORT_DIR}/noise.c"
  "${WF_BEDROCK_PORT_DIR}/quadbase.c"
  "${WF_BEDROCK_PORT_DIR}/util.c"
)

add_library(WitchFinderBedrock SHARED
  "${WF_BEDROCK_API_C}"
  ${WF_BEDROCK_PORT_SOURCES}
)

# Public header stays free of cubiomes includes; only this compile definition
# switches the WF_BEDROCK_API macro to dllexport for the DLL itself.
target_compile_definitions(WitchFinderBedrock PRIVATE WF_BEDROCK_BUILDING_DLL)
target_include_directories(WitchFinderBedrock
  PUBLIC  "${WF_BEDROCK_API_DIR}"
  PRIVATE "${WF_BEDROCK_PORT_DIR}"
)

if(MSVC)
  target_compile_definitions(WitchFinderBedrock PRIVATE
    _CRT_SECURE_NO_WARNINGS
    _CRT_NONSTDC_NO_DEPRECATE
  )
  # Upstream C is warning-noisy; keep our own API clean via review, not /WX.
  target_compile_options(WitchFinderBedrock PRIVATE /W0 /fp:precise /utf-8)
else()
  target_compile_options(WitchFinderBedrock PRIVATE
    -O2 -w -fwrapv -ffp-contract=off
  )
endif()

if(MINGW)
  # Keep MinGW's linker from auto-exporting every cubiomes symbol; explicit
  # __declspec(dllexport) functions (WF_BEDROCK_API) remain exported.
  target_link_options(WitchFinderBedrock PRIVATE -Wl,--exclude-all-symbols)
endif()
if(NOT WIN32)
  target_link_libraries(WitchFinderBedrock PRIVATE m)
endif()

set_target_properties(WitchFinderBedrock PROPERTIES
  OUTPUT_NAME "WitchFinderBedrock"
  PREFIX ""
  WINDOWS_EXPORT_ALL_SYMBOLS OFF
  C_VISIBILITY_PRESET hidden
  VISIBILITY_INLINES_HIDDEN YES
  POSITION_INDEPENDENT_CODE ON
  RUNTIME_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
  LIBRARY_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
  ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/bin"
)

# Keep C11 for this target even if included before the top-level standard
# settings.  (cubiomes-bedrock uses C11 features such as _Thread_local.)
set_target_properties(WitchFinderBedrock PROPERTIES
  C_STANDARD 11
  C_STANDARD_REQUIRED ON
  C_EXTENSIONS OFF
)

# Optional convenience: make sure the DLL is built and sits next to <target>'s
# executable.  Safe when the target already outputs into ${CMAKE_BINARY_DIR}/bin.
function(witchfinder_bedrock_copy_dll target)
  if(NOT TARGET "${target}")
    message(WARNING "witchfinder_bedrock_copy_dll: target '${target}' does not exist")
    return()
  endif()
  add_dependencies("${target}" WitchFinderBedrock)
  add_custom_command(TARGET "${target}" POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
            "$<TARGET_FILE:WitchFinderBedrock>"
            "$<TARGET_FILE_DIR:${target}>"
    COMMENT "Copy WitchFinderBedrock.dll next to ${target}"
    VERBATIM
  )
endfunction()
