#include "core/worldgen/bedrock_adapter.h"

#include <climits>
#include <cstdint>
#include <memory>

#include "core/worldgen/cubiomes_bedrock_api.h"
#include "core/worldgen/version_registry.h"

namespace witchfinder {
namespace {

/// Bedrock adapter backed by WitchFinderBedrock.dll (cubiomes-bedrock, MIT).
/// The DLL is isolated because upstream uses the same global C symbols as the
/// Java cubiomes port; only wf_bedrock_* is exported.
class BedrockWorldGen final : public WorldGenAdapter {
public:
    BedrockWorldGen(std::int64_t seed, int bedrockIndex, int versionId)
        : versionId_(versionId), bedrockIndex_(bedrockIndex) {
        gen_ = wf_bedrock_create(bedrockIndex, static_cast<std::uint64_t>(seed));
        if (!gen_) {
            failed_ = true;
            return;
        }
        // A cheap sanity query: if the loaded DLL is incompatible, treat the
        // adapter as unavailable rather than silently returning bad positions.
        if (!wf_bedrock_version_supported(bedrockIndex)) failed_ = true;
    }

    ~BedrockWorldGen() override {
        if (gen_) wf_bedrock_destroy(gen_);
    }

    BedrockWorldGen(const BedrockWorldGen&) = delete;
    BedrockWorldGen& operator=(const BedrockWorldGen&) = delete;

    bool ok() const { return gen_ != nullptr && !failed_; }

    StructurePosition structurePosition(int regionX, int regionZ) const override {
        StructurePosition p{INT_MIN / 2, INT_MIN / 2};
        if (!gen_) return p;
        int x = 0, z = 0;
        if (!wf_bedrock_structure_pos(gen_, regionX, regionZ, &x, &z)) return p;
        p.x = x;
        p.z = z;
        return p;
    }

    bool isViableSwampHut(int x, int z) const override {
        if (!gen_) return false;
        return wf_bedrock_is_viable_swamp_hut(gen_, x, z) != 0;
    }

    int estimateFrameY(int x, int z, int earlyStopAbove = 0x7fffffff) const override {
        // Bedrock has no low-Y objective; the search never calls this.
        (void)x;
        (void)z;
        (void)earlyStopAbove;
        return 0;
    }

    int biomeAt(int blockX, int blockY, int blockZ) const override {
        if (!gen_) return -1;
        return wf_bedrock_biome_at(gen_, blockX, blockY, blockZ);
    }

    int versionId() const { return versionId_; }
    int bedrockIndex() const { return bedrockIndex_; }

private:
    WfBedrockGen* gen_ = nullptr;
    int versionId_ = -1;
    int bedrockIndex_ = -1;
    bool failed_ = false;
};

}  // namespace

bool bedrockRuntimeAvailable() {
    return wf_bedrock_version_supported(WF_BEDROCK_VERSION_COUNT - 1) != 0 &&
           wf_bedrock_version_supported(0) != 0;
}

std::unique_ptr<WorldGenAdapter> makeBedrockWorldGen(std::int64_t seed, int versionId) {
    const VersionInfo* info = findVersion(versionId);
    if (!info || info->platform != Platform::Bedrock) return nullptr;
    if (!wf_bedrock_version_supported(info->bedrockIndex)) return nullptr;
    auto adapter = std::make_unique<BedrockWorldGen>(seed, info->bedrockIndex, versionId);
    if (!adapter->ok()) return nullptr;
    return adapter;
}

}  // namespace witchfinder
