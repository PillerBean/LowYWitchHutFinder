# ============================================================================
# WitchFinderLowYSwampHut — vendored MIT LowYSwampHutFinderBase 2.0.3 C core
#
# Usage from the top-level CMakeLists.txt (after `project(... LANGUAGES C CXX)`):
#
#     include(cmake/LowYSwampHut.cmake)
#     target_link_libraries(witchfinder_core PUBLIC WitchFinderLowYSwampHut)
#
#   * Static C11 library built from the 17 upstream `.c` files plus the headers
#     and data tables they include (see third_party/lowyswamphut/VENDORED.md).
#     Upstream `main.c` / `jni_bridge.c` are not vendored and never built.
#   * Used only by the Java exact precision tier in
#     src/core/search/lowyswamphut_engine.cpp.  It is NOT linked into
#     WitchFinderBedrock.dll and adds no dependency to the Bedrock path.
#   * No extra link dependencies are needed on Windows (the core has no thread
#     or math library dependency beyond the C runtime).  Elsewhere link `m`.
#
# Floating-point discipline: the upstream world-generation math must stay
# bit-reproducible.  MSVC uses /fp:precise (never /fp:fast); other compilers
# use -ffp-contract=off.  AVX2 is intentionally NOT required (the archive's
# -mavx2 was an optional speed-only flag) and no LTO is enabled here.  On MSVC
# /source-charset:utf-8 is mandatory: the upstream sources contain UTF-8
# Chinese comments, which the default ANSI code page would mis-decode.
# ============================================================================

if(TARGET WitchFinderLowYSwampHut)
  return()
endif()

get_filename_component(WF_LYSH_REPO_ROOT "${CMAKE_CURRENT_LIST_DIR}/.." ABSOLUTE)
set(WF_LYSH_DIR "${WF_LYSH_REPO_ROOT}/third_party/lowyswamphut")
set(WF_LYSH_SRC_DIR "${WF_LYSH_DIR}/src")

if(NOT EXISTS "${WF_LYSH_SRC_DIR}/eval.c" OR NOT EXISTS "${WF_LYSH_SRC_DIR}/search.c")
  message(FATAL_ERROR
    "LowYSwampHut sources are missing under ${WF_LYSH_SRC_DIR}. "
    "See third_party/lowyswamphut/VENDORED.md.")
endif()

# Same 17 translation units as the upstream LowYSwampHutFinderBase_core target.
set(WF_LYSH_SOURCES
  "${WF_LYSH_SRC_DIR}/rng.c"
  "${WF_LYSH_SRC_DIR}/noise.c"
  "${WF_LYSH_SRC_DIR}/structure.c"
  "${WF_LYSH_SRC_DIR}/climate.c"
  "${WF_LYSH_SRC_DIR}/caves.c"
  "${WF_LYSH_SRC_DIR}/phase1.c"
  "${WF_LYSH_SRC_DIR}/biome.c"
  "${WF_LYSH_SRC_DIR}/spline.c"
  "${WF_LYSH_SRC_DIR}/terrain.c"
  "${WF_LYSH_SRC_DIR}/column_top.c"
  "${WF_LYSH_SRC_DIR}/density.c"
  "${WF_LYSH_SRC_DIR}/interp_noise.c"
  "${WF_LYSH_SRC_DIR}/aquifer.c"
  "${WF_LYSH_SRC_DIR}/carver.c"
  "${WF_LYSH_SRC_DIR}/phase2.c"
  "${WF_LYSH_SRC_DIR}/eval.c"
  "${WF_LYSH_SRC_DIR}/search.c"
)

add_library(WitchFinderLowYSwampHut STATIC ${WF_LYSH_SOURCES})
target_include_directories(WitchFinderLowYSwampHut PUBLIC "${WF_LYSH_SRC_DIR}")

set_target_properties(WitchFinderLowYSwampHut PROPERTIES
  C_STANDARD 11
  C_STANDARD_REQUIRED ON
  C_EXTENSIONS OFF
  POSITION_INDEPENDENT_CODE ON
)

if(MSVC)
  target_compile_definitions(WitchFinderLowYSwampHut PRIVATE _CRT_SECURE_NO_WARNINGS)
  # Upstream C is warning-noisy; /W0 keeps our build log clean without touching
  # the source.  /fp:precise is required for reproducible terrain math.
  target_compile_options(WitchFinderLowYSwampHut PRIVATE
    /W0
    /fp:precise
    /source-charset:utf-8
  )
else()
  # -ffp-contract=off is mandatory (no FMA contraction); -O2 is sufficient
  # (upstream's -O3 -mavx2 was speed-only and is not required).
  target_compile_options(WitchFinderLowYSwampHut PRIVATE
    -O2
    -w
    -ffp-contract=off
  )
endif()

if(NOT WIN32)
  target_link_libraries(WitchFinderLowYSwampHut PUBLIC m)
endif()
