/*
 * WitchFinderBedrock.dll — small, stable C ABI around the vendored
 * cubiomes-bedrock library (MIT; see cubiomes_bedrock_port/LICENSE).
 *
 * Why a separate DLL?
 *   The main application's Java cubiomes port is compiled as C++ and exposes
 *   global C symbols (setupGenerator, applySeed, getBiomeAt, ...).  The Bedrock
 *   port is C and uses the very same symbol names, so linking the two into one
 *   binary is not possible.  WitchFinderBedrock.dll is built as an isolated C
 *   shared library and exports ONLY the wf_bedrock_* functions below; no
 *   cubiomes symbol is exported.
 *
 * Public header contract:
 *   - plain C11, also usable from C++ (extern "C"); does NOT include any
 *     cubiomes-bedrock header;
 *   - all strings returned are static literals owned by the DLL (never free);
 *   - functions taking a WfBedrockGen* are NOT thread-safe on the same handle.
 *     Create one handle per worker thread.  The library's RNG state is
 *     thread-local, so distinct threads do not interfere with each other.
 *     wf_bedrock_version_*, wf_bedrock_biome_name and wf_bedrock_destroy are
 *     safe from any thread (destroy only when no other thread uses that handle).
 *
 * Version grouping follows docs/research/v0.3-contract-draft.md (Bedrock).
 * The enum values are the same 0..16 `bedrockIndex` used by the main app's
 * version registry (oldest -> newest).
 */
#ifndef WITCHFINDER_CUBIOMES_BEDROCK_API_H
#define WITCHFINDER_CUBIOMES_BEDROCK_API_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(_WIN32) || defined(__CYGWIN__)
#  if defined(WF_BEDROCK_BUILDING_DLL)
#    define WF_BEDROCK_API __declspec(dllexport)
#  elif defined(WF_BEDROCK_STATIC)
#    define WF_BEDROCK_API
#  else
#    define WF_BEDROCK_API __declspec(dllimport)
#  endif
#elif defined(WF_BEDROCK_BUILDING_DLL) && (defined(__GNUC__) || defined(__clang__))
#  define WF_BEDROCK_API __attribute__((visibility("default")))
#else
#  define WF_BEDROCK_API
#endif

#define WF_BEDROCK_API_VERSION 1

/* Bedrock region size used by Swamp_Hut in cubiomes-bedrock: 32 chunks. */
#define WF_BEDROCK_REGION_SIZE_CHUNKS 32
#define WF_BEDROCK_REGION_SIZE_BLOCKS 512

/*
 * Bedrock version groups, oldest -> newest.  Values match the main app's
 * core `bedrockIndex` (0..16).  See docs/research/v0.3-contract-draft.md.
 *
 * WF_BEDROCK_0_14_0_16 is an APPROXIMATION: cubiomes-bedrock's biome tables
 * start at 1.0, so 0.14–0.16 uses the MC_1_0 generator for biomes.  Swamp hut
 * placement uses the same structure config for every Bedrock version.
 */
typedef enum WfBedrockVersion
{
    WF_BEDROCK_0_14_0_16 = 0,   /* 0.14–0.16 (MC_1_0 proxy, approximate) */
    WF_BEDROCK_1_0,             /* 1.0 */
    WF_BEDROCK_1_1,             /* 1.1 */
    WF_BEDROCK_1_2_1_3,         /* 1.2–1.3 */
    WF_BEDROCK_1_4_1_6,         /* 1.4–1.6 */
    WF_BEDROCK_1_7_1_13,        /* 1.7–1.13 */
    WF_BEDROCK_1_14_1_15,       /* 1.14–1.15 */
    WF_BEDROCK_1_16_1_17_30,    /* 1.16–1.17.30 */
    WF_BEDROCK_1_18,            /* 1.18 */
    WF_BEDROCK_1_19,            /* 1.19 */
    WF_BEDROCK_1_20_1_21,       /* 1.20–1.21 */
    WF_BEDROCK_1_21_50,         /* 1.21.50 */
    WF_BEDROCK_1_21_60_26_10,   /* 1.21.60–26.10 */
    WF_BEDROCK_26_20,           /* 26.20 */
    WF_BEDROCK_26_30,           /* 26.30 */
    WF_BEDROCK_26_40_26_50,     /* 26.40–26.50 */
    WF_BEDROCK_26_60_26_66,     /* 26.60–26.66 */
    WF_BEDROCK_VERSION_COUNT
} WfBedrockVersion;

/* Opaque per-seed, per-version generator (one per worker thread). */
typedef struct WfBedrockGen WfBedrockGen;

/* ---- version helpers (no handle needed; thread-safe) --------------------- */

/* Returns 1 if wfVersion is one of the enum values above, else 0. */
WF_BEDROCK_API int wf_bedrock_version_supported(int wfVersion);

/*
 * Returns the cubiomes-bedrock MCVersion enum integer used for wfVersion
 * (provenance / diagnostics only; callers must not depend on the numeric
 * value).  Returns -1 for an unsupported wfVersion.
 *
 * Mapping (wfVersion -> upstream MCVersion):
 *   0 0.14–0.16 -> MC_1_0 (proxy)        9 1.19          -> MC_1_19
 *   1 1.0       -> MC_1_0                10 1.20–1.21    -> MC_1_20
 *   2 1.1       -> MC_1_1                11 1.21.50      -> MC_1_21_50
 *   3 1.2–1.3   -> MC_1_2                12 1.21.60–26.10-> MC_1_21_60
 *   4 1.4–1.6   -> MC_1_4                13 26.20        -> MC_26_20
 *   5 1.7–1.13  -> MC_1_7                14 26.30        -> MC_26_30
 *   6 1.14–1.15 -> MC_1_14               15 26.40–26.50  -> MC_26_40
 *   7 1.16–1.17.30 -> MC_1_16            16 26.60–26.66  -> MC_26_60
 *   8 1.18      -> MC_1_18
 */
WF_BEDROCK_API int wf_bedrock_version_mc(int wfVersion);

/*
 * Returns the upstream static biome name for (wfVersion, biomeId), e.g.
 * "swamp", "plains", "river"; NULL if wfVersion is unsupported or the id is
 * unknown for that version.  The returned pointer is a static string literal.
 */
WF_BEDROCK_API const char *wf_bedrock_biome_name(int wfVersion, int biomeId);

/* ---- generator lifecycle ------------------------------------------------- */

/*
 * Creates an Overworld generator for `seed` at version group `wfVersion`
 * (setupGenerator + applySeed).  `seed` is interpreted as an unsigned 64-bit
 * world seed; pass a signed int64_t via a two's-complement cast (e.g.
 * (uint64_t)(int64_t)-143551518615525778LL).  Only the low 48 bits affect
 * structure placement, exactly as in cubiomes-bedrock.
 *
 * Returns NULL if wfVersion is unsupported or allocation fails.
 */
WF_BEDROCK_API WfBedrockGen *wf_bedrock_create(int wfVersion, uint64_t seed);

/* Destroys a handle.  NULL is a no-op. */
WF_BEDROCK_API void wf_bedrock_destroy(WfBedrockGen *gen);

/* ---- Swamp_Hut structure placement --------------------------------------- */

/*
 * Swamp_Hut structure generation attempt for Bedrock region (regionX, regionZ)
 * — one region is 32 chunks = 512 blocks (WF_BEDROCK_REGION_SIZE_*).
 * Wraps getStructurePos(Swamp_Hut, mc, seed, regionX, regionZ, &pos).
 *
 * On success writes the feature origin in BLOCK coordinates to *outX/*outZ
 * and returns 1.  Returns 0 on failure (bad handle, NULL output, unsupported
 * version); *outX/*outZ are set to 0 when they are non-NULL.
 *
 * NOTE: this is only the placement attempt.  A hut actually generates there
 * only when wf_bedrock_is_viable_swamp_hut() also returns non-zero.
 * Structure placement is identical across all Bedrock version groups (same
 * Swamp_Hut salt, region size, chunk range and BEDROCK_RANDOM RNG), so a
 * position obtained for one version group is valid for all of them.
 */
WF_BEDROCK_API int wf_bedrock_structure_pos(
    WfBedrockGen *gen, int regionX, int regionZ, int *outX, int *outZ);

/*
 * Biome gate for a Swamp_Hut at block coordinates (blockX, blockZ) — pass the
 * position returned by wf_bedrock_structure_pos().  Wraps
 * isViableStructurePos(Swamp_Hut, &g, blockX, blockZ, 0) and normalizes the
 * result: returns 1 if a swamp hut can generate there, 0 otherwise (bad
 * handle included).  Accepts the raw (un-rounded) structure origin; internally
 * cubiomes maps it to the relevant chunk / biome sample.
 *
 * NOTE: only the biome requirement is modelled here (as in upstream
 * cubiomes-bedrock); terrain height etc. are not part of the Swamp_Hut gate.
 */
WF_BEDROCK_API int wf_bedrock_is_viable_swamp_hut(
    WfBedrockGen *gen, int blockX, int blockZ);

/* ---- biome lookup for the map / legend ----------------------------------- */

/*
 * Biome id at BLOCK coordinates (blockX, blockY, blockZ), scale 1.
 * Wraps getBiomeAt(&g, 1, blockX, blockY, blockZ).
 *
 * Y semantics (see generator.h / biomenoise.c in the vendored port):
 *   - Bedrock < 1.18: biomes are 2-D; Y is ignored (pass 63).
 *   - Bedrock >= 1.18: biomes vary vertically through 4x4x4 cell noise; Y is a
 *     real block Y.  For a surface-looking map sample y = 63 like the rest of
 *     the app.  This is a single vertical slice, not a surface height map.
 *
 * Returns the cubiomes BiomeID (>= 0), or -1 ("none") on failure/bad handle.
 * Use wf_bedrock_biome_name() for a legend label.
 */
WF_BEDROCK_API int wf_bedrock_biome_at(
    WfBedrockGen *gen, int blockX, int blockY, int blockZ);

#ifdef __cplusplus
}
#endif

#endif /* WITCHFINDER_CUBIOMES_BEDROCK_API_H */
