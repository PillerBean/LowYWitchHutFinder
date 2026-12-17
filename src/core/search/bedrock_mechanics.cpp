#include "core/search/bedrock_mechanics.h"

#include <algorithm>

namespace witchfinder {

BedrockSpawnModel bedrockSpawnModel(bool legacySpawn, int simDistance,
                                    bool pre12050HorizontalLimit) {
    BedrockSpawnModel m;
    m.simDistance = std::clamp(simDistance, kMinBedrockSimDistance, kMaxBedrockSimDistance);
    m.legacySpawn = legacySpawn;
    m.innerRadius = 24;
    m.pre12050HorizontalLimit = false;
    if (legacySpawn) {
        m.outerRadius = 54;
        m.chunkTaxicabLimit = 0;
        return m;
    }
    if (m.simDistance <= 4) {
        m.outerRadius = 44;
        m.chunkTaxicabLimit = 0;
    } else {
        m.outerRadius = 128;
        m.chunkTaxicabLimit = m.simDistance - 1;
    }
    // MCPE-102197: only pre-1.20.50 groups, and only at D >= 6. D=5 keeps the
    // earlier D>4 (128 + taxicab) model; modern groups never pass the flag.
    // Legacy groups already returned above (D is ignored for them).
    m.pre12050HorizontalLimit = pre12050HorizontalLimit && m.simDistance >= 6;
    return m;
}

bool bedrockGroupUsesPre12050HorizontalLimit(int bedrockIndex) {
    // bedrockIndex 7/8/9 = 1.16-1.17.41, 1.18, 1.19; see version_registry.cpp.
    return bedrockIndex >= 7 && bedrockIndex <= 9;
}

}  // namespace witchfinder
