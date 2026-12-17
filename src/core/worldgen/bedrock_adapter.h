#pragma once

#include <cstdint>
#include <memory>

#include "core/worldgen/world_gen_adapter.h"

namespace witchfinder {

/// Creates a Bedrock adapter backed by the isolated WitchFinderBedrock DLL
/// (cubiomes-bedrock, MIT). Returns nullptr if the registry id is not a
/// Bedrock group or the DLL/generator cannot be initialized.
std::unique_ptr<WorldGenAdapter> makeBedrockWorldGen(std::int64_t seed, int versionId);

/// Returns true when the Bedrock generator DLL is available in this process.
bool bedrockRuntimeAvailable();

}  // namespace witchfinder
