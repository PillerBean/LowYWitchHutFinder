#pragma once

#include <cstdint>
#include <memory>

#include "core/worldgen/world_gen_adapter.h"

namespace witchfinder {

/// v0.1 WorldGenAdapter backed by the independently compiled cubiomes port in
/// cubiomes_port/. Construct one per worker thread to avoid sharing mutable
/// state between threads.
class CubiomesWorldGen final : public WorldGenAdapter {
public:
    explicit CubiomesWorldGen(std::int64_t seed);
    ~CubiomesWorldGen() override;

    CubiomesWorldGen(const CubiomesWorldGen&) = delete;
    CubiomesWorldGen& operator=(const CubiomesWorldGen&) = delete;

    StructurePosition structurePosition(int regionX, int regionZ) const override;
    bool isViableSwampHut(int x, int z) const override;
    int estimateFrameY(int x, int z) const override;

private:
    struct State;
    std::unique_ptr<State> state_;
};

}  // namespace witchfinder
