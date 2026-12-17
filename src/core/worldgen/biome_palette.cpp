// Biome palette for the WitchFinder map. Derived from the same-author
// SlimeFinder palette (PN project) plus its newer id overrides; see
// THIRD_PARTY_NOTICES.md. Names are canonical cubiomes-style English names.
#include "core/worldgen/biome_palette.h"

#include <algorithm>

namespace witchfinder {
namespace {
struct Entry { int id; const char* name; unsigned rgb; };
const Entry kEntries[] = {
    {0, "ocean", 0x3D6FBEu},
    {1, "plains", 0x8DB360u},
    {2, "desert", 0xE0C878u},
    {3, "mountains", 0x8A8A8Au},
    {4, "forest", 0x2F7A44u},
    {5, "taiga", 0x2F6B4Fu},
    {6, "swamp", 0x4B6B3Au},
    {7, "river", 0x4C7FD0u},
    {8, "nether_wastes", 0x7A2B2Bu},
    {9, "the_end", 0xD9D6B8u},
    {10, "frozen_ocean", 0x4E7C9Eu},
    {11, "frozen_river", 0x4C7FD0u},
    {12, "snowy_tundra", 0xEFF4F8u},
    {13, "snowy_mountains", 0xEFF4F8u},
    {14, "mushroom_fields", 0xB98CB8u},
    {15, "mushroom_field_shore", 0xB98CB8u},
    {16, "beach", 0xE4DC9Au},
    {17, "desert_hills", 0xE0C878u},
    {18, "wooded_hills", 0x35704Au},
    {19, "taiga_hills", 0x2F6B4Fu},
    {20, "mountain_edge", 0x8A8A8Au},
    {21, "jungle", 0x1F7A3Du},
    {22, "jungle_hills", 0x1F7A3Du},
    {23, "jungle_edge", 0x1F7A3Du},
    {24, "deep_ocean", 0x1B3E7Au},
    {25, "stone_shore", 0x6F6F6Fu},
    {26, "snowy_beach", 0xE4DC9Au},
    {27, "birch_forest", 0x7FAE63u},
    {28, "birch_forest_hills", 0x7FAE63u},
    {29, "dark_forest", 0x2F7A44u},
    {30, "snowy_taiga", 0xEFF4F8u},
    {31, "snowy_taiga_hills", 0xEFF4F8u},
    {32, "giant_tree_taiga", 0x2F6B4Fu},
    {33, "giant_tree_taiga_hills", 0x2F6B4Fu},
    {34, "wooded_mountains", 0x35704Au},
    {35, "savanna", 0xB9A64Bu},
    {36, "savanna_plateau", 0xB9A64Bu},
    {37, "badlands", 0xC06A3Eu},
    {38, "wooded_badlands_plateau", 0xC06A3Eu},
    {39, "badlands_plateau", 0xC06A3Eu},
    {40, "small_end_islands", 0x9A9A9Au},
    {41, "end_midlands", 0x9A9A9Au},
    {42, "end_highlands", 0x9A9A9Au},
    {43, "end_barrens", 0x9A9A9Au},
    {44, "warm_ocean", 0x2E86B8u},
    {45, "lukewarm_ocean", 0x2E86B8u},
    {46, "cold_ocean", 0x3A6E96u},
    {47, "deep_warm_ocean", 0x2E86B8u},
    {48, "deep_lukewarm_ocean", 0x2E86B8u},
    {49, "deep_cold_ocean", 0x3A6E96u},
    {50, "deep_frozen_ocean", 0x4E7C9Eu},
    {51, "seasonal_forest", 0x2F7A44u},
    {52, "rainforest", 0x2F7A44u},
    {53, "shrubland", 0x9A9A9Au},
    {127, "the_void", 0x101014u},
    {129, "sunflower_plains", 0xC8C94Eu},
    {130, "desert_lakes", 0xE6D08Cu},
    {131, "gravelly_mountains", 0x9C9C9Cu},
    {132, "flower_forest", 0x6FA84Fu},
    {133, "taiga_mountains", 0x3A6F52u},
    {134, "swamp_hills", 0x516B3Cu},
    {135, "ice_spikes", 0xDFF2FAu},
    {136, "modified_jungle", 0x2C7A3Fu},
    {137, "modified_jungle_edge", 0x3F8A50u},
    {138, "tall_birch_forest", 0x5E9A5Au},
    {139, "tall_birch_hills", 0x548E52u},
    {140, "ice_spikes", 0xDFF2FAu},
    {141, "snowy_taiga_mountains", 0x4C7C7Au},
    {142, "giant_spruce_taiga", 0x3F6B4Au},
    {143, "giant_spruce_taiga_hills", 0x37603Fu},
    {144, "modified_gravelly_mountains", 0xA8A8A8u},
    {145, "shattered_savanna", 0xC9A75Bu},
    {146, "shattered_savanna_plateau", 0xBF9C4Eu},
    {147, "eroded_badlands", 0xD98B45u},
    {148, "modified_wooded_badlands_plateau", 0xB5763Au},
    {149, "modified_jungle", 0x2C7A3Fu},
    {150, "bamboo_jungle", 0x4F9B3Eu},
    {151, "modified_jungle_edge", 0x3F8A50u},
    {155, "old_growth_birch_forest", 0x5E9A5Au},
    {156, "tall_birch_hills", 0x548E52u},
    {157, "dark_forest_hills", 0x2A5B3Au},
    {158, "snowy_taiga_mountains", 0x4C7C7Au},
    {160, "old_growth_spruce_taiga", 0x3F6B4Au},
    {161, "giant_spruce_taiga_hills", 0x37603Fu},
    {162, "windswept_gravelly_hills", 0xA8A8A8u},
    {163, "windswept_savanna", 0xC9A75Bu},
    {164, "shattered_savanna_plateau", 0xBF9C4Eu},
    {165, "eroded_badlands", 0xD98B45u},
    {166, "modified_wooded_badlands_plateau", 0xB5763Au},
    {167, "modified_badlands_plateau", 0xCC7F3Du},
    {168, "bamboo_jungle", 0x1F7A3Du},
    {169, "bamboo_jungle_hills", 0x1F7A3Du},
    {170, "soul_sand_valley", 0x5B4A44u},
    {171, "crimson_forest", 0x8E2F45u},
    {172, "warped_forest", 0x3E7A6Eu},
    {173, "basalt_deltas", 0x55555Eu},
    {174, "dripstone_caves", 0x6E5B4Bu},
    {175, "lush_caves", 0x3F7A4Eu},
    {176, "snowy_plains_legacy", 0xE8EEF2u},
    {177, "meadow", 0x8FC46Au},
    {178, "grove", 0x54806Au},
    {179, "snowy_slopes", 0xEFF4F8u},
    {180, "jagged_peaks", 0xB9B9B9u},
    {181, "frozen_peaks", 0xDCE6EEu},
    {182, "stony_peaks", 0x777777u},
    {183, "deep_dark", 0x2B2B33u},
    {184, "mangrove_swamp", 0x4B6B3Au},
    {185, "cherry_grove", 0x54806Au},
    {186, "pale_garden", 0x8A8F8Au},
    {187, "sulfur_caves", 0xC8D232u},
    {188, "dappled_forest", 0xEB9234u},
    {189, "ice_caves", 0x37C5C8u},
};

}  // namespace

std::uint32_t biomeColor(int biomeId) {
    for (const Entry& e : kEntries) if (e.id == biomeId) return e.rgb;
    if (biomeId < 0) return 0x2A2A2Au;
    // Stable fallback colour per unknown id (never all-grey).
    const std::uint32_t h = static_cast<std::uint32_t>(biomeId) * 2654435761u;
    const int r = 70 + static_cast<int>((h >> 8) % 150);
    const int g = 90 + static_cast<int>((h >> 16) % 130);
    const int b = 70 + static_cast<int>((h >> 24) % 150);
    return (static_cast<std::uint32_t>(r) << 16) | (static_cast<std::uint32_t>(g) << 8) | static_cast<std::uint32_t>(b);
}

const char* biomeName(int biomeId) {
    for (const Entry& e : kEntries) if (e.id == biomeId) return e.name;
    return "unknown";
}

}  // namespace witchfinder
