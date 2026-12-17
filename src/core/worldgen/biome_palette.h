#pragma once

#include <cstdint>

namespace witchfinder {

/// Approximate Minecraft biome map colour (0xRRGGBB) for a cubiomes BiomeID.
std::uint32_t biomeColor(int biomeId);
/// Canonical English biome name for a cubiomes BiomeID ("unknown" if absent).
const char* biomeName(int biomeId);

}  // namespace witchfinder
