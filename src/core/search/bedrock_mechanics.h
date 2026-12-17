#pragma once

#include "core/model/types.h"

namespace witchfinder {

/// Horizontal-projection spawn-shell model used for the Bedrock max-coverage
/// search. Y is not modelled (Bedrock has no low-Y requirement): the shell is
/// evaluated on the same surface layer, matching SlimeFinder's 2D farm model.
struct BedrockSpawnModel {
    int innerRadius = 24;
    int outerRadius = 128;
    int chunkTaxicabLimit = 0;  ///< 0 = no chunk-taxicab constraint
    bool legacySpawn = false;   ///< <1.18: fixed 24..54 sphere, simulation distance ignored
    int simDistance = kDefaultBedrockSimDistance;

    bool modernSimDistance() const { return !legacySpawn; }
    bool usesChunkTaxicab() const { return chunkTaxicabLimit > 0; }
};

/// Resolves the Bedrock spawn model for a version group and simulation
/// distance. See docs/research/v0.3-versions-and-bedrock-mechanics.md:
///   version < 1.18: 24..54, sim distance ignored (legacy, 1.16.40 evidence;
///                    earlier releases approximated by the same legacy shell);
///   1.18+ D=4:      24..44, no extra chunk constraint;
///   1.18+ D>4:      24..128 && player/hut chunk taxicab <= D-1.
BedrockSpawnModel bedrockSpawnModel(bool legacySpawn, int simDistance);

}  // namespace witchfinder
