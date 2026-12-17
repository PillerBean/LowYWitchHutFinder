#pragma once

#include <vector>

#include "core/model/types.h"

namespace witchfinder {

/// One selectable game version group. Groups are separated where the
/// world/biome generation algorithm changes; releases without such a change
/// are merged (labels show the covered official-release range).
struct VersionInfo {
    int id = -1;
    Platform platform = Platform::Java;
    const char* label = "";
    bool approximate = false;   ///< early Bedrock 0.14–0.16 uses a 1.0 biome proxy
    bool legacySpawn = false;   ///< Bedrock <1.18: fixed 24–54 shell, sim distance ignored
    int javaMc = 0;             ///< cubiomes MCVersion enum value (Java only)
    int bedrockIndex = -1;      ///< 0..16 oldest→newest group (Bedrock only)
};

const std::vector<VersionInfo>& allVersions();
const VersionInfo* findVersion(int id);
int defaultVersionId(Platform platform);
std::vector<const VersionInfo*> versionsForPlatform(Platform platform);
const VersionInfo* versionForBedrockIndex(int index);

}  // namespace witchfinder
