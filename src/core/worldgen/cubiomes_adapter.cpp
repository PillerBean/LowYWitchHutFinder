#include "core/worldgen/cubiomes_adapter.h"

#include <cstdint>
#include <cstring>
#include <memory>

extern "C" {
#include "cubiomes_port/biomes.h"
#include "cubiomes_port/generator.h"
#include "cubiomes_port/rng.h"
#include "cubiomes_port/terrainnoise.h"
}

namespace witchfinder {
namespace {

constexpr int kMcVersion = MC_26_3;
constexpr int kWorldMinY = -64;
constexpr int kColYMin = 0;
constexpr int kColYMax = 48;

// Swamp_Hut structure config for 1.13+ (WorldGen 26.3 uses the same values).
constexpr std::uint64_t kSwampHutSalt = 14357620ULL;
constexpr std::uint64_t kStructureSpacing = 32ULL;
constexpr std::uint64_t kStructureSeparation = 24ULL;

int floorDiv(int value, int divisor) {
    int q = value / divisor;
    int r = value % divisor;
    if (r != 0 && ((r < 0) != (divisor < 0))) --q;
    return q;
}

// Port of cubiomes' getFeatureChunkInRegion + getFeaturePos for the
// Swamp_Hut config. All arithmetic deliberately follows the unsigned
// 64-bit LCG behavior of the Java/cubiomes implementation.
StructurePosition swampHutPosition(std::int64_t worldSeed, int regX, int regZ) {
    const std::uint64_t K = 0x5deece66dULL;
    const std::uint64_t M = (1ULL << 48) - 1;
    const std::uint64_t b = 0xbULL;

    std::uint64_t s = static_cast<std::uint64_t>(worldSeed);
    s += static_cast<std::uint64_t>(static_cast<std::int64_t>(regX)) * 341873128712ULL;
    s += static_cast<std::uint64_t>(static_cast<std::int64_t>(regZ)) * 132897987541ULL;
    s += kSwampHutSalt;
    s = (s ^ K);
    s = (s * K + b) & M;

    int chunkOffsetX;
    int chunkOffsetZ;
    const std::uint64_t r = kStructureSeparation;
    if ((r & (r - 1)) != 0) {
        chunkOffsetX = static_cast<int>((s >> 17) % r);
        s = (s * K + b) & M;
        chunkOffsetZ = static_cast<int>((s >> 17) % r);
    } else {
        chunkOffsetX = static_cast<int>((r * (s >> 17)) >> 31);
        s = (s * K + b) & M;
        chunkOffsetZ = static_cast<int>((r * (s >> 17)) >> 31);
    }

    const std::uint64_t chunkX =
        static_cast<std::uint64_t>(static_cast<std::int64_t>(regX)) * kStructureSpacing +
        static_cast<std::uint64_t>(chunkOffsetX);
    const std::uint64_t chunkZ =
        static_cast<std::uint64_t>(static_cast<std::int64_t>(regZ)) * kStructureSpacing +
        static_cast<std::uint64_t>(chunkOffsetZ);

    StructurePosition pos;
    pos.x = static_cast<std::int32_t>(static_cast<std::uint32_t>(chunkX << 4));
    pos.z = static_cast<std::int32_t>(static_cast<std::uint32_t>(chunkZ << 4));
    return pos;
}

// Orientation used by the SwampHut piece placement (Java WorldgenRandom
// setLargeFeatureSeed(worldSeed, chunkX, chunkZ).nextInt(4), with
// 0=N, 1=E, 2=S, 3=W). This is the same construction as cubiomes'
// chunkGenerateRnd(), followed by nextInt(4).
int hutOrientation(std::int64_t worldSeed, int x, int z) {
    const std::uint64_t seed = static_cast<std::uint64_t>(worldSeed);
    const int chunkX = floorDiv(x, 16);
    const int chunkZ = floorDiv(z, 16);
    std::uint64_t rng;
    setSeed(&rng, seed);
    const std::uint64_t a = nextLong(&rng);
    const std::uint64_t b = nextLong(&rng);
    rng = (a * static_cast<std::uint64_t>(chunkX)) ^
          (b * static_cast<std::uint64_t>(chunkZ)) ^ seed;
    setSeed(&rng, rng);
    return nextInt(&rng, 4);
}

}  // namespace

struct CubiomesWorldGen::State {
    Generator biome;
    TerrainNoise terrain;
    std::int64_t seed = 0;
};

CubiomesWorldGen::CubiomesWorldGen(std::int64_t seed) : state_(std::make_unique<State>()) {
    state_->seed = seed;
    const std::uint64_t worldSeed = static_cast<std::uint64_t>(seed);

    setupGenerator(&state_->biome, kMcVersion, 0);
    applySeed(&state_->biome, DIM_OVERWORLD, worldSeed);

    // Zero-initialize the terrain noise before setup, as required by cubiomes.
    std::memset(&state_->terrain, 0, sizeof(state_->terrain));
    setupTerrainNoise(&state_->terrain, kMcVersion, 0);
    initTerrainNoise(&state_->terrain, worldSeed, DIM_OVERWORLD);
}

CubiomesWorldGen::~CubiomesWorldGen() = default;

StructurePosition CubiomesWorldGen::structurePosition(int regionX, int regionZ) const {
    return swampHutPosition(state_->seed, regionX, regionZ);
}

bool CubiomesWorldGen::isViableSwampHut(int x, int z) const {
    // Equivalent to cubiomes' 26.3 Swamp_Hut viability check: sample the
    // multi-noise biome at the chunk centre, quart coordinates (chunk*4+2),
    // at y-quart 319>>2, and require swamp.
    const int chunkX = floorDiv(x, 16);
    const int chunkZ = floorDiv(z, 16);
    const int quartX = chunkX * 4 + 2;
    const int quartY = 319 >> 2;
    const int quartZ = chunkZ * 4 + 2;
    const int biome =
        sampleBiomeNoise(&state_->biome.bn, nullptr, quartX, quartY, quartZ, nullptr, 0);
    return biome == swamp;
}

int CubiomesWorldGen::estimateFrameY(int x, int z) const {
    // v0.1 approximation: average the terrain-noise surface height over the
    // oriented footprint anchored at the hut origin. dir 0/2 -> 7(x) x 9(z),
    // dir 1/3 -> 9(x) x 7(z). A footprint can span up to four chunks; generate
    // each required chunk's 16x16 column heights once.
    const int direction = hutOrientation(state_->seed, x, z);
    const int sizeX = (direction == 0 || direction == 2) ? 7 : 9;
    const int sizeZ = (direction == 0 || direction == 2) ? 9 : 7;

    using HeightMap = int[16 * 16];
    HeightMap maps[2][2];
    bool loaded[2][2] = {{false, false}, {false, false}};

    const int baseChunkX = floorDiv(x, 16);
    const int baseChunkZ = floorDiv(z, 16);
    const int maxChunkX = floorDiv(x + sizeX - 1, 16);
    const int maxChunkZ = floorDiv(z + sizeZ - 1, 16);
    const int nx = maxChunkX - baseChunkX + 1;
    const int nz = maxChunkZ - baseChunkZ + 1;

    for (int ix = 0; ix < nx; ++ix) {
        for (int iz = 0; iz < nz; ++iz) {
            generateRegion(&state_->terrain, baseChunkX + ix, baseChunkZ + iz, 1, 1,
                           nullptr, kColYMin, kColYMax, maps[ix][iz], 1);
            loaded[ix][iz] = true;
        }
    }

    std::int64_t sum = 0;
    for (int bx = 0; bx < sizeX; ++bx) {
        for (int bz = 0; bz < sizeZ; ++bz) {
            const int wx = x + bx;
            const int wz = z + bz;
            const int cx = floorDiv(wx, 16);
            const int cz = floorDiv(wz, 16);
            const int ix = cx - baseChunkX;
            const int iz = cz - baseChunkZ;
            const int lx = wx - cx * 16;
            const int lz = wz - cz * 16;
            (void)loaded;  // all required maps were generated above
            sum += maps[ix][iz][lx * 16 + lz];
        }
    }
    return static_cast<int>(sum / (sizeX * sizeZ));
}

std::unique_ptr<WorldGenAdapter> makeCubiomesWorldGen(std::int64_t seed) {
    return std::make_unique<CubiomesWorldGen>(seed);
}

}  // namespace witchfinder
