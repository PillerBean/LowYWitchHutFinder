/*
 * WitchFinderBedrock.dll implementation — thin C wrapper around the vendored
 * cubiomes-bedrock port.  Keep this file boring: all Minecraft logic lives in
 * cubiomes_bedrock_port/ (upstream MIT code, unmodified).
 *
 * Only functions declared in cubiomes_bedrock_api.h are exported (the header
 * marks them __declspec(dllexport) while WF_BEDROCK_BUILDING_DLL is defined;
 * cmake/Bedrock.cmake disables CMake's export-all-symbols behaviour).
 */
#include "cubiomes_bedrock_api.h"

#include "finders.h"
#include "generator.h"
#include "biomes.h"
#include "util.h"

#include <stdlib.h>

/* Opaque handle: a fully seeded Overworld Generator plus its version group.
 * One handle per worker thread. */
struct WfBedrockGen
{
    Generator g;
    uint64_t seed;
    int wfVersion;
    int mc;
};

/*
 * wfVersion -> cubiomes-bedrock MCVersion.  Must stay in sync with the enum in
 * the public header and with core/worldgen/version_registry.cpp (bedrockIndex).
 *
 * Grouping follows docs/research/v0.3-contract-draft.md and SlimeFinder's
 * BedrockBiomeVersions table: 1.16–1.17.30 is represented by MC_1_16,
 * 1.20–1.21 by MC_1_20, and early 0.14–0.16 uses MC_1_0 as a biome proxy.
 */
static int wf_bedrock_mc_for_version(int wfVersion)
{
    switch (wfVersion)
    {
    case WF_BEDROCK_0_14_0_16:      return MC_1_0;
    case WF_BEDROCK_1_0:            return MC_1_0;
    case WF_BEDROCK_1_1:            return MC_1_1;
    case WF_BEDROCK_1_2_1_3:        return MC_1_2;
    case WF_BEDROCK_1_4_1_6:        return MC_1_4;
    case WF_BEDROCK_1_7_1_13:       return MC_1_7;
    case WF_BEDROCK_1_14_1_15:      return MC_1_14;
    case WF_BEDROCK_1_16_1_17_30:   return MC_1_16;
    case WF_BEDROCK_1_18:           return MC_1_18;
    case WF_BEDROCK_1_19:           return MC_1_19;
    case WF_BEDROCK_1_20_1_21:      return MC_1_20;
    case WF_BEDROCK_1_21_50:        return MC_1_21_50;
    case WF_BEDROCK_1_21_60_26_10:  return MC_1_21_60;
    case WF_BEDROCK_26_20:          return MC_26_20;
    case WF_BEDROCK_26_30:          return MC_26_30;
    case WF_BEDROCK_26_40_26_50:    return MC_26_40;
    case WF_BEDROCK_26_60_26_66:    return MC_26_60;
    default:                        return -1;
    }
}

int wf_bedrock_version_supported(int wfVersion)
{
    return wf_bedrock_mc_for_version(wfVersion) >= 0 ? 1 : 0;
}

int wf_bedrock_version_mc(int wfVersion)
{
    return wf_bedrock_mc_for_version(wfVersion);
}

const char *wf_bedrock_biome_name(int wfVersion, int biomeId)
{
    int mc = wf_bedrock_mc_for_version(wfVersion);
    if (mc < 0)
        return NULL;
    /* biome2str returns static string literals, or NULL for unknown ids. */
    return biome2str(mc, biomeId);
}

WfBedrockGen *wf_bedrock_create(int wfVersion, uint64_t seed)
{
    int mc = wf_bedrock_mc_for_version(wfVersion);
    if (mc < 0)
        return NULL;

    WfBedrockGen *gen = (WfBedrockGen *)calloc(1, sizeof(*gen));
    if (!gen)
        return NULL;

    gen->wfVersion = wfVersion;
    gen->mc = mc;
    gen->seed = seed;

    /* Normal world (flags = 0); the app does not model Bedrock large biomes. */
    setupGenerator(&gen->g, mc, 0);
    applySeed(&gen->g, DIM_OVERWORLD, seed);
    return gen;
}

void wf_bedrock_destroy(WfBedrockGen *gen)
{
    free(gen);
}

int wf_bedrock_structure_pos(
    WfBedrockGen *gen, int regionX, int regionZ, int *outX, int *outZ)
{
    if (outX)
        *outX = 0;
    if (outZ)
        *outZ = 0;
    if (!gen || !outX || !outZ)
        return 0;

    Pos pos;
    if (!getStructurePos(Swamp_Hut, gen->mc, gen->seed, regionX, regionZ, &pos))
        return 0;
    *outX = pos.x;
    *outZ = pos.z;
    return 1;
}

int wf_bedrock_is_viable_swamp_hut(WfBedrockGen *gen, int blockX, int blockZ)
{
    if (!gen)
        return 0;
    /* Upstream can return a biome id here; normalize to a 1/0 gate.  It only
     * temporarily mutates the per-handle generator and restores it on return. */
    return isViableStructurePos(Swamp_Hut, &gen->g, blockX, blockZ, 0) ? 1 : 0;
}

int wf_bedrock_biome_at(WfBedrockGen *gen, int blockX, int blockY, int blockZ)
{
    if (!gen)
        return -1;
    /* scale 1 = block coordinates for every supported version.  For < 1.18
     * Y is ignored by the layered generator; for >= 1.18 it selects a
     * vertical biome-noise slice. */
    return getBiomeAt(&gen->g, 1, blockX, blockY, blockZ);
}
