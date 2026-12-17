#include "core/search/bedrock_mechanics.h"

#include <algorithm>

namespace witchfinder {

BedrockSpawnModel bedrockSpawnModel(bool legacySpawn, int simDistance) {
    BedrockSpawnModel m;
    m.simDistance = std::clamp(simDistance, kMinBedrockSimDistance, kMaxBedrockSimDistance);
    m.legacySpawn = legacySpawn;
    m.innerRadius = 24;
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
    return m;
}

}  // namespace witchfinder
