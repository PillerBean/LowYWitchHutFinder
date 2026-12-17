#pragma once

#include "core/model/types.h"

namespace witchfinder {

/// Pre-1.20.50 horizontal spawn limit (Mojira MCPE-102197, Wiki): for the
/// affected old versions with simulation distance D >= 6, a swamp hut only
/// spawns if its chunk's NW-centre block (chunkX*16+7, chunkZ*16+7) is within
/// Euclidean distance 96 blocks of the player's integer block position
/// (boundary inclusive). 1.20.50 removed this check. See Mojira MCPE-102197,
/// the Wiki, and docs/research/v0.3-versions-and-bedrock-mechanics.md.
inline constexpr int kPre12050HorizontalRadius = 96;

/// Horizontal-projection spawn-shell model used for the Bedrock max-coverage
/// search. Y is not modelled (Bedrock has no low-Y requirement): the shell is
/// evaluated on the same surface layer, matching SlimeFinder's 2D farm model.
struct BedrockSpawnModel {
    int innerRadius = 24;
    int outerRadius = 128;
    int chunkTaxicabLimit = 0;  ///< 0 = no chunk-taxicab constraint
    bool legacySpawn = false;   ///< legacy proxy groups (1.14 and earlier): fixed 24..54 sphere, sim distance ignored
    int simDistance = kDefaultBedrockSimDistance;
    /// True only for the pre-1.20.50 groups (1.16.100.57-1.20.41) when
    /// simulation distance D >= 6: additionally require the hut chunk's
    /// NW-centre block (floorDiv(x,16)*16+7, floorDiv(z,16)*16+7) to lie
    /// within Euclidean distance 96 blocks of the AFK center (inclusive).
    /// Always false for legacy proxy groups / D<=5 / modern (1.20.50+) models.
    /// Resolve it via bedrockSpawnModel(..., pre12050HorizontalLimit).
    bool pre12050HorizontalLimit = false;

    bool modernSimDistance() const { return !legacySpawn; }
    bool usesChunkTaxicab() const { return chunkTaxicabLimit > 0; }
    bool usesPre12050HorizontalLimit() const { return pre12050HorizontalLimit; }
};

/// Resolves the Bedrock spawn model for a version group and simulation
/// distance. See docs/research/v0.3-versions-and-bedrock-mechanics.md:
///   legacySpawn (1.14 and earlier proxies): 24..54, sim distance ignored
///                    (legacy, 1.16.40 evidence; earlier releases approximated
///                    by the same legacy shell);
///   1.16-1.17.41 / 1.18 / 1.19 / 1.20+ with D=4: 24..44, no extra chunk constraint;
///   same with D>4:  24..128 && player/hut chunk taxicab <= D-1.
/// Pre-1.20.50 groups (1.16.100.57-1.20.41): pass
/// pre12050HorizontalLimit=true for bedrockIndex 7/8/9 (the 1.16-1.17.41,
/// 1.18 and 1.19 groups). The flag is applied only for non-legacy models with
/// D >= 6; D=5 keeps the existing D>4 model (128 + taxicab) and legacy groups
/// ignore it. The mixed 1.20-1.21.44 group stays modern (1.20.50+ rule; the
/// 1.20-1.20.41 subset is documented as not modelled).
BedrockSpawnModel bedrockSpawnModel(bool legacySpawn, int simDistance,
                                    bool pre12050HorizontalLimit = false);

/// True for the three version groups that lie fully inside the affected
/// release window 1.16.100.57-1.20.41 (1.20.50 fixed MCPE-102197):
///   bedrockIndex 7 = 1.16-1.17.41, 8 = 1.18, 9 = 1.19.
/// The mixed 1.20-1.21.44 group (index 10) stays modern; its 1.20-1.20.41
/// subset is documented as not modelled. Wire as:
///   bedrockSpawnModel(version->legacySpawn, config.bedrockSimDistance,
///                     bedrockGroupUsesPre12050HorizontalLimit(version->bedrockIndex))
bool bedrockGroupUsesPre12050HorizontalLimit(int bedrockIndex);

}  // namespace witchfinder
