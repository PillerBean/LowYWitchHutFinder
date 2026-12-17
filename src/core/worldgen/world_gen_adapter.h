#pragma once

#include <cstdint>
#include <memory>

namespace witchfinder {

struct StructurePosition {
    int x = 0;
    int z = 0;
};

/// Boundary between the search/ranking logic and the world-generation
/// implementation. v0.1 uses an independent cubiomes-algorithm port; later
/// accuracy milestones can replace the implementation without touching the UI.
class WorldGenAdapter {
public:
    virtual ~WorldGenAdapter() = default;

    /// Candidate swamp-hut chunk origin for structure region (regionX, regionZ).
    virtual StructurePosition structurePosition(int regionX, int regionZ) const = 0;

    /// Biome gate: whether the candidate is in a swamp biome (26.3 normal world).
    virtual bool isViableSwampHut(int x, int z) const = 0;

    /// Approximate footprint average terrain height for v0.1 ranking.
    virtual int estimateFrameY(int x, int z) const = 0;
};

/// Creates the v0.1 adapter for Minecraft Java 26.3, normal world preset.
std::unique_ptr<WorldGenAdapter> makeCubiomesWorldGen(std::int64_t seed);

}  // namespace witchfinder
