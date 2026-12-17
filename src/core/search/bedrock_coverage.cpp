#include "core/search/bedrock_coverage.h"

#include <algorithm>
#include <cmath>
#include <cstddef>
#include <cstdint>
#include <limits>
#include <utility>
#include <vector>

namespace witchfinder {
namespace {

// ---------------------------------------------------------------------------
// Small integer / hashing helpers
// ---------------------------------------------------------------------------

constexpr double kPi = 3.14159265358979323846;

// NOTE: avoid signed `%` here. MSVC 14.52 at /O2 miscompiles the remainder
// for negative multiples of a power of two (observed: -192 % 16 == -16), which
// silently breaks floor-division for chunk boundaries (-192, -256, ...).
// The comparison q*b > a checks whether truncating division rounded toward
// zero without needing a remainder, and C++20 guarantees arithmetic right
// shift for signed integers, so /16 is exactly a >> 4.
inline std::int32_t floorDiv32(std::int32_t a, std::int32_t b) {
    const std::int64_t q = static_cast<std::int64_t>(a) / b;
    return static_cast<std::int32_t>(q * b > a ? q - 1 : q);
}

inline std::int64_t floorDiv64(std::int64_t a, std::int64_t b) {
    const std::int64_t q = a / b;
    return q * b > a ? q - 1 : q;
}

inline std::int32_t floorDiv16(std::int32_t a) { return a >> 4; }

inline std::int64_t floorSqrt64(std::int64_t v) {
    if (v <= 0) return 0;
    std::int64_t r = static_cast<std::int64_t>(std::sqrt(static_cast<double>(v)));
    while ((r + 1) * (r + 1) <= v) ++r;
    while (r * r > v) --r;
    return r;
}

inline std::int64_t ceilSqrt64(std::int64_t v) {
    if (v <= 0) return 0;
    const std::int64_t r = floorSqrt64(v);
    return (r * r == v) ? r : r + 1;
}

inline std::uint64_t mix64(std::uint64_t x) {
    x += 0x9e3779b97f4a7c15ULL;
    x = (x ^ (x >> 30)) * 0xbf58476d1ce4e5b9ULL;
    x = (x ^ (x >> 27)) * 0x94d049bb133111ebULL;
    return x ^ (x >> 31);
}

// Cell keys use a bias so that UINT64_MAX is an impossible "empty" sentinel
// for any cell coordinate reachable from world-border block coordinates.
inline std::uint64_t cellKey(std::int64_t cx, std::int64_t cz) {
    const std::uint32_t a = static_cast<std::uint32_t>(static_cast<std::int32_t>(cx));
    const std::uint32_t b = static_cast<std::uint32_t>(static_cast<std::int32_t>(cz));
    return (static_cast<std::uint64_t>(a + 0x40000000u) << 32) |
           static_cast<std::uint64_t>(b + 0x40000000u);
}

inline std::int32_t cellCoordX(std::uint64_t key) {
    return static_cast<std::int32_t>(static_cast<std::uint32_t>(key >> 32) - 0x40000000u);
}

inline std::int32_t cellCoordZ(std::uint64_t key) {
    return static_cast<std::int32_t>(static_cast<std::uint32_t>(key) - 0x40000000u);
}

// Center packing: XOR the sign bit so ascending unsigned order equals the
// signed lexicographic (x, then z) order. Used to sort candidate lists.
inline std::uint64_t packCenter(std::int32_t x, std::int32_t z) {
    return (static_cast<std::uint64_t>(static_cast<std::uint32_t>(x) ^ 0x80000000u) << 32) |
           static_cast<std::uint64_t>(static_cast<std::uint32_t>(z) ^ 0x80000000u);
}

inline void unpackCenter(std::uint64_t key, std::int32_t& x, std::int32_t& z) {
    x = static_cast<std::int32_t>(static_cast<std::uint32_t>(key >> 32) ^ 0x80000000u);
    z = static_cast<std::int32_t>(static_cast<std::uint32_t>(key) ^ 0x80000000u);
}

inline std::int64_t abs64(std::int64_t v) { return v < 0 ? -v : v; }

inline int absInt(int v) { return v < 0 ? -v : v; }

std::vector<int> sampleEvenly(const std::vector<int>& source, std::size_t count) {
    if (count == 0) return {};
    if (count >= source.size()) return source;
    std::vector<int> out;
    out.reserve(count);
    for (std::size_t i = 0; i < count; ++i) {
        out.push_back(source[(i * source.size()) / count]);
    }
    return out;
}

// ---------------------------------------------------------------------------
// Model / local hut representation
// ---------------------------------------------------------------------------

struct ModelData {
    int inner = 24;
    int outer = 128;
    int limit = 0;  // chunk-taxicab limit; 0 = disabled
    std::int64_t inner2 = 0;
    std::int64_t outer2 = 0;
    bool taxicab = false;
    // Pre-1.20.50 horizontal limit (MCPE-102197): chunk NW-centre block
    // (chunkX*16+7, chunkZ*16+7) must be within horizontalRadius blocks of
    // the AFK center, Euclidean, boundary inclusive.
    bool horizontal = false;
    int horizontalRadius = 0;
    std::int64_t horizontal2 = 0;
};

ModelData makeModelData(const BedrockSpawnModel& m) {
    ModelData d;
    d.inner = m.innerRadius < 0 ? 0 : m.innerRadius;
    d.outer = m.outerRadius < 0 ? 0 : m.outerRadius;
    d.limit = m.chunkTaxicabLimit < 0 ? 0 : m.chunkTaxicabLimit;
    d.inner2 = static_cast<std::int64_t>(d.inner) * d.inner;
    d.outer2 = static_cast<std::int64_t>(d.outer) * d.outer;
    d.taxicab = d.limit > 0;
    d.horizontal = m.pre12050HorizontalLimit;
    if (d.horizontal) {
        d.horizontalRadius = kPre12050HorizontalRadius;
        d.horizontal2 =
            static_cast<std::int64_t>(d.horizontalRadius) * d.horizontalRadius;
    }
    return d;
}

struct LocalHut {
    std::int32_t x = 0;
    std::int32_t z = 0;
    std::int32_t chunkX = 0;
    std::int32_t chunkZ = 0;
    std::int32_t chunkCenterX = 0;  // chunkX*16+7 (NW-centre block)
    std::int32_t chunkCenterZ = 0;  // chunkZ*16+7
};

inline LocalHut makeLocalHut(const BedrockHut& h) {
    const std::int32_t cx = floorDiv16(h.x);
    const std::int32_t cz = floorDiv16(h.z);
    return LocalHut{h.x, h.z, cx, cz, cx * 16 + 7, cz * 16 + 7};
}

inline bool coversHut(const LocalHut& h, std::int32_t cx, std::int32_t cz,
                      const ModelData& md, std::int32_t centerChunkX,
                      std::int32_t centerChunkZ) {
    const std::int64_t dx = static_cast<std::int64_t>(cx) - h.x;
    const std::int64_t dz = static_cast<std::int64_t>(cz) - h.z;
    const std::int64_t d2 = dx * dx + dz * dz;
    if (d2 < md.inner2 || d2 > md.outer2) return false;
    if (md.horizontal) {
        const std::int64_t hdx = static_cast<std::int64_t>(cx) - h.chunkCenterX;
        const std::int64_t hdz = static_cast<std::int64_t>(cz) - h.chunkCenterZ;
        if (hdx * hdx + hdz * hdz > md.horizontal2) return false;
    }
    if (md.taxicab) {
        const int man = absInt(h.chunkX - centerChunkX) + absInt(h.chunkZ - centerChunkZ);
        if (man > md.limit) return false;
    }
    return true;
}

// ---------------------------------------------------------------------------
// Tiny flat hash map: cell key -> cell index (deterministic, no std::unordered)
// ---------------------------------------------------------------------------

class CellMap {
public:
    static constexpr std::uint64_t kEmpty = std::numeric_limits<std::uint64_t>::max();

    void build(const std::vector<std::uint64_t>& keys) {
        std::size_t cap = 8;
        while (cap < keys.size() * 2 + 1) cap <<= 1;
        keys_.assign(cap, kEmpty);
        values_.assign(cap, 0);
        mask_ = cap - 1;
        for (std::size_t i = 0; i < keys.size(); ++i) {
            std::size_t p = static_cast<std::size_t>(mix64(keys[i])) & mask_;
            while (keys_[p] != kEmpty) p = (p + 1) & mask_;
            keys_[p] = keys[i];
            values_[p] = static_cast<std::uint32_t>(i);
        }
    }

    std::int32_t find(std::uint64_t key) const {
        if (keys_.empty()) return -1;
        std::size_t p = static_cast<std::size_t>(mix64(key)) & mask_;
        for (;;) {
            const std::uint64_t k = keys_[p];
            if (k == key) return static_cast<std::int32_t>(values_[p]);
            if (k == kEmpty) return -1;
            p = (p + 1) & mask_;
        }
    }

private:
    std::vector<std::uint64_t> keys_;
    std::vector<std::uint32_t> values_;
    std::size_t mask_ = 0;
};

// ---------------------------------------------------------------------------
// Spatial index for large clusters (cell size = outer radius)
// ---------------------------------------------------------------------------

struct SpatialGrid {
    std::int64_t cellSize = 1;
    std::uint32_t n = 0;
    std::vector<std::uint32_t> order;
    struct Cell {
        std::uint32_t begin = 0;
        std::uint32_t end = 0;
        std::uint64_t key = 0;
    };
    std::vector<Cell> cells;
    CellMap map;

    void build(const std::vector<LocalHut>& lh, std::int64_t cs) {
        cellSize = cs < 1 ? 1 : cs;
        n = static_cast<std::uint32_t>(lh.size());
        struct Entry {
            std::uint64_t key;
            std::uint32_t idx;
        };
        std::vector<Entry> entries;
        entries.reserve(n);
        for (std::uint32_t i = 0; i < n; ++i) {
            entries.push_back({cellKey(floorDiv64(lh[i].x, cellSize),
                                       floorDiv64(lh[i].z, cellSize)),
                               i});
        }
        std::sort(entries.begin(), entries.end(), [](const Entry& a, const Entry& b) {
            if (a.key != b.key) return a.key < b.key;
            return a.idx < b.idx;
        });
        order.resize(n);
        cells.clear();
        cells.reserve(n);
        std::vector<std::uint64_t> keys;
        keys.reserve(n);
        std::uint32_t pos = 0;
        while (pos < n) {
            std::uint32_t end = pos;
            const std::uint64_t key = entries[pos].key;
            Cell cell;
            cell.begin = pos;
            cell.key = key;
            while (end < n && entries[end].key == key) {
                order[end] = entries[end].idx;
                ++end;
            }
            cell.end = end;
            cells.push_back(cell);
            keys.push_back(key);
            pos = end;
        }
        map.build(keys);
    }
};

// ---------------------------------------------------------------------------
// Candidate evaluation state for one cluster (cutoff-aware counting)
// ---------------------------------------------------------------------------

struct EvalState {
    const std::vector<LocalHut>* lh = nullptr;
    const ModelData* md = nullptr;
    BlockBounds bounds{};
    int n = 0;
    bool useIndex = false;
    SpatialGrid grid;
    int bestCount = 0;
    std::int32_t bestX = 0;
    std::int32_t bestZ = 0;
    int maxTarget = 0;
    bool stop = false;
    struct Improvement {
        std::int32_t x;
        std::int32_t z;
        int count;
    };
    std::vector<Improvement> improvements;

    // Returns the exact count when it is greater than `cutoff`; otherwise any
    // value <= cutoff (the caller only cares about beating the cutoff). This
    // lets large-cluster queries abort as soon as the remaining huts cannot
    // lift the count above the current best.
    int countAt(std::int32_t cx, std::int32_t cz, int cutoff) const {
        const ModelData& m = *md;
        const std::int32_t cxc = m.taxicab ? floorDiv16(cx) : 0;
        const std::int32_t czc = m.taxicab ? floorDiv16(cz) : 0;
        const LocalHut* p = lh->data();
        if (!useIndex) {
            const int total = n;
            if (total <= cutoff) return 0;
            int count = 0;
            for (int i = 0; i < total; ++i) {
                if (coversHut(p[i], cx, cz, m, cxc, czc)) ++count;
                if (count + (total - 1 - i) <= cutoff) return count;
            }
            return count;
        }
        const std::int64_t R = m.outer;
        const std::int64_t cs = grid.cellSize;
        const std::int64_t ax0 = floorDiv64(static_cast<std::int64_t>(cx) - R, cs);
        const std::int64_t ax1 = floorDiv64(static_cast<std::int64_t>(cx) + R, cs);
        const std::int64_t az0 = floorDiv64(static_cast<std::int64_t>(cz) - R, cs);
        const std::int64_t az1 = floorDiv64(static_cast<std::int64_t>(cz) + R, cs);
        struct Range {
            std::uint32_t begin;
            std::uint32_t end;
        };
        // With cell size == outerRadius the interval spans at most 3 cells per
        // axis (9 ranges); allow a few more for safety.
        Range ranges[32];
        int rangeCount = 0;
        int total = 0;
        for (std::int64_t ax = ax0; ax <= ax1; ++ax) {
            for (std::int64_t az = az0; az <= az1; ++az) {
                const std::int32_t ci = grid.map.find(cellKey(ax, az));
                if (ci < 0) continue;
                const SpatialGrid::Cell& cell = grid.cells[static_cast<std::size_t>(ci)];
                total += static_cast<int>(cell.end - cell.begin);
                if (rangeCount < 32) ranges[rangeCount++] = {cell.begin, cell.end};
            }
        }
        if (total <= cutoff) return 0;
        int count = 0;
        int processed = 0;
        for (int ri = 0; ri < rangeCount; ++ri) {
            for (std::uint32_t k = ranges[ri].begin; k < ranges[ri].end; ++k) {
                const LocalHut& h = p[grid.order[k]];
                if (coversHut(h, cx, cz, m, cxc, czc)) ++count;
            }
            processed += static_cast<int>(ranges[ri].end - ranges[ri].begin);
            if (count + (total - processed) <= cutoff) return count;
        }
        return count;
    }

    bool consider(std::int32_t x, std::int32_t z) {
        if (stop) return false;
        if (x < bounds.minX || x > bounds.maxX || z < bounds.minZ || z > bounds.maxZ) return false;
        const int c = countAt(x, z, bestCount);
        if (c > bestCount) {
            bestCount = c;
            bestX = x;
            bestZ = z;
            improvements.push_back({x, z, c});
            if (improvements.size() > 24) improvements.erase(improvements.begin());
            if (bestCount >= maxTarget) stop = true;
            return true;
        }
        return false;
    }
};

inline bool checkCancel(const std::atomic<bool>* cancel, bool& cancelSeen, EvalState* st) {
    if (cancel && cancel->load(std::memory_order_relaxed)) {
        cancelSeen = true;
        if (st) st->stop = true;
        return true;
    }
    return false;
}

// ---------------------------------------------------------------------------
// Exact column sweep for a cluster domain
// ---------------------------------------------------------------------------

struct ExactResult {
    int count = 0;
    std::int32_t x = 0;
    std::int32_t z = 0;
    bool found = false;
};

// Scans every integer center in [x0,x1] x [z0,z1] exactly using a difference
// array per column: O(widthX * (widthZ + n)). Centers are visited in
// ascending x, then ascending z, and only strictly greater counts replace
// the current best (first-wins ties).
ExactResult runExactSweep(const std::vector<LocalHut>& lh, const ModelData& md,
                          std::int32_t x0, std::int32_t x1, std::int32_t z0,
                          std::int32_t z1, int maxTarget,
                          const std::atomic<bool>* cancel, bool& cancelSeen) {
    ExactResult res;
    const std::size_t wZ = static_cast<std::size_t>(z1 - z0 + 1);
    std::vector<std::int32_t> diff(wZ + 1, 0);
    const bool tax = md.taxicab;
    const std::int64_t outer2 = md.outer2;
    const std::int64_t inner2 = md.inner2;
    for (std::int32_t x = x0; x <= x1; ++x) {
        if (cancel && ((x - x0) & 15) == 0 && cancel->load(std::memory_order_relaxed)) {
            cancelSeen = true;
            break;
        }
        std::fill(diff.begin(), diff.end(), 0);
        const std::int32_t centerChunkX = tax ? floorDiv16(x) : 0;
        for (const LocalHut& h : lh) {
            const std::int64_t dx = static_cast<std::int64_t>(x) - h.x;
            const std::int64_t dx2 = dx * dx;
            if (dx2 > outer2) continue;
            const std::int64_t zHi = floorSqrt64(outer2 - dx2);
            const std::int64_t innerRem = inner2 - dx2;
            const std::int64_t zLo = innerRem > 0 ? ceilSqrt64(innerRem) : 0;
            if (zLo > zHi) continue;
            std::int64_t lo = z0;
            std::int64_t hi = z1;
            if (tax) {
                const std::int64_t rem = static_cast<std::int64_t>(md.limit) -
                                         absInt(h.chunkX - centerChunkX);
                if (rem < 0) continue;
                lo = std::max(lo, (static_cast<std::int64_t>(h.chunkZ) - rem) * 16);
                hi = std::min(hi, (static_cast<std::int64_t>(h.chunkZ) + rem) * 16 + 15);
                if (lo > hi) continue;
            }
            if (md.horizontal) {
                // MCPE-102197: the hut chunk's NW-centre block must be within
                // horizontalRadius (96) blocks of the center. For this x
                // column that is a contiguous z interval.
                const std::int64_t cdx = static_cast<std::int64_t>(x) - h.chunkCenterX;
                if (cdx * cdx > md.horizontal2) continue;
                const std::int64_t cdzHi = floorSqrt64(md.horizontal2 - cdx * cdx);
                lo = std::max(lo, static_cast<std::int64_t>(h.chunkCenterZ) - cdzHi);
                hi = std::min(hi, static_cast<std::int64_t>(h.chunkCenterZ) + cdzHi);
                if (lo > hi) continue;
            }
            if (zLo == 0) {
                // Inner hole does not cut this column: one contiguous band
                // [hz - zHi, hz + zHi] (zLo == 0 means |dz| may be zero).
                const std::int64_t a = std::max(lo, static_cast<std::int64_t>(h.z) - zHi);
                const std::int64_t b = std::min(hi, static_cast<std::int64_t>(h.z) + zHi);
                if (a <= b) {
                    ++diff[static_cast<std::size_t>(a - z0)];
                    --diff[static_cast<std::size_t>(b - z0 + 1)];
                }
            } else {
                // Lower z band: [hz - zHi, hz - zLo].
                {
                    const std::int64_t a = std::max(lo, static_cast<std::int64_t>(h.z) - zHi);
                    const std::int64_t b = std::min(hi, static_cast<std::int64_t>(h.z) - zLo);
                    if (a <= b) {
                        ++diff[static_cast<std::size_t>(a - z0)];
                        --diff[static_cast<std::size_t>(b - z0 + 1)];
                    }
                }
                // Upper z band: [hz + zLo, hz + zHi].
                {
                    const std::int64_t a = std::max(lo, static_cast<std::int64_t>(h.z) + zLo);
                    const std::int64_t b = std::min(hi, static_cast<std::int64_t>(h.z) + zHi);
                    if (a <= b) {
                        ++diff[static_cast<std::size_t>(a - z0)];
                        --diff[static_cast<std::size_t>(b - z0 + 1)];
                    }
                }
            }
        }
        std::int32_t cur = 0;
        for (std::size_t j = 0; j < wZ; ++j) {
            cur += diff[j];
            if (cur > res.count) {
                res.count = cur;
                res.x = x;
                res.z = static_cast<std::int32_t>(z0 + static_cast<std::int32_t>(j));
                res.found = true;
                if (cur >= maxTarget) return res;
            }
        }
    }
    return res;
}

// ---------------------------------------------------------------------------
// Single-hut cluster: lexicographically smallest feasible center, exact
// ---------------------------------------------------------------------------

bool findFirstFeasibleCenterForSingleHut(const BedrockHut& h, const ModelData& md,
                                         const BlockBounds& bounds,
                                         std::int32_t& outX, std::int32_t& outZ) {
    const LocalHut lhut = makeLocalHut(h);
    const std::int32_t hx = h.x;
    const std::int32_t hz = h.z;
    const std::int32_t hutChunkX = floorDiv16(hx);
    const std::int32_t hutChunkZ = floorDiv16(hz);
    std::int64_t xLo = std::max<std::int64_t>(bounds.minX, static_cast<std::int64_t>(hx) - md.outer);
    std::int64_t xHi = std::min<std::int64_t>(bounds.maxX, static_cast<std::int64_t>(hx) + md.outer);
    if (md.taxicab) {
        xLo = std::max<std::int64_t>(
            xLo, (static_cast<std::int64_t>(hutChunkX) - md.limit) * 16);
        xHi = std::min<std::int64_t>(
            xHi, (static_cast<std::int64_t>(hutChunkX) + md.limit) * 16 + 15);
    }
    if (md.horizontal) {
        xLo = std::max<std::int64_t>(
            xLo, static_cast<std::int64_t>(lhut.chunkCenterX) - md.horizontalRadius);
        xHi = std::min<std::int64_t>(
            xHi, static_cast<std::int64_t>(lhut.chunkCenterX) + md.horizontalRadius);
        if (xLo > xHi) return false;
    }
    for (std::int64_t x = xLo; x <= xHi; ++x) {
        const std::int64_t dx = x - hx;
        const std::int64_t dx2 = dx * dx;
        if (dx2 > md.outer2) continue;
        const std::int64_t zHi = floorSqrt64(md.outer2 - dx2);
        const std::int64_t innerRem = md.inner2 - dx2;
        const std::int64_t zLo = innerRem > 0 ? ceilSqrt64(innerRem) : 0;
        if (zLo > zHi) continue;
        std::int64_t lo = bounds.minZ;
        std::int64_t hi = bounds.maxZ;
        if (md.taxicab) {
            const std::int32_t centerChunkX = floorDiv16(static_cast<std::int32_t>(x));
            const std::int64_t rem = static_cast<std::int64_t>(md.limit) -
                                     absInt(hutChunkX - centerChunkX);
            if (rem < 0) continue;
            lo = std::max(lo, (static_cast<std::int64_t>(hutChunkZ) - rem) * 16);
            hi = std::min(hi, (static_cast<std::int64_t>(hutChunkZ) + rem) * 16 + 15);
            if (lo > hi) continue;
        }
        if (md.horizontal) {
            const std::int64_t cdx = x - lhut.chunkCenterX;
            if (cdx * cdx > md.horizontal2) continue;
            const std::int64_t cdzHi = floorSqrt64(md.horizontal2 - cdx * cdx);
            lo = std::max(lo, static_cast<std::int64_t>(lhut.chunkCenterZ) - cdzHi);
            hi = std::min(hi, static_cast<std::int64_t>(lhut.chunkCenterZ) + cdzHi);
            if (lo > hi) continue;
        }
        if (zLo == 0) {
            // No inner hole on this column: one band [hz - zHi, hz + zHi].
            const std::int64_t a = std::max(lo, static_cast<std::int64_t>(hz) - zHi);
            const std::int64_t b = std::min(hi, static_cast<std::int64_t>(hz) + zHi);
            if (a <= b) {
                outX = static_cast<std::int32_t>(x);
                outZ = static_cast<std::int32_t>(a);
                return true;
            }
        } else {
            {
                const std::int64_t a = std::max(lo, static_cast<std::int64_t>(hz) - zHi);
                const std::int64_t b = std::min(hi, static_cast<std::int64_t>(hz) - zLo);
                if (a <= b) {
                    outX = static_cast<std::int32_t>(x);
                    outZ = static_cast<std::int32_t>(a);
                    return true;
                }
            }
            {
                const std::int64_t a = std::max(lo, static_cast<std::int64_t>(hz) + zLo);
                const std::int64_t b = std::min(hi, static_cast<std::int64_t>(hz) + zHi);
                if (a <= b) {
                    outX = static_cast<std::int32_t>(x);
                    outZ = static_cast<std::int32_t>(a);
                    return true;
                }
            }
        }
    }
    return false;
}

// ---------------------------------------------------------------------------
// Clustering: connected components under Chebyshev distance 2*outerRadius
// ---------------------------------------------------------------------------

struct ClusterInfo {
    std::uint32_t begin = 0;     // into clusterHutIdx
    std::uint32_t end = 0;       // into clusterHutIdx (exclusive)
    std::uint32_t firstHut = 0;  // global hut index of the lexicographically first origin
};

struct CellData {
    std::int32_t cx = 0;
    std::int32_t cz = 0;
    std::int32_t minX = 0;
    std::int32_t maxX = 0;
    std::int32_t minZ = 0;
    std::int32_t maxZ = 0;
};

// Builds clusters and fills clusterHutIdx; each cluster's hut indices are
// sorted ascending, i.e. by (x, z), because hs itself is sorted that way.
void buildClusters(const std::vector<BedrockHut>& hs, std::int64_t cellSize,
                   std::vector<ClusterInfo>& clusters,
                   std::vector<std::uint32_t>& clusterHutIdx) {
    const std::uint32_t n = static_cast<std::uint32_t>(hs.size());
    struct Entry {
        std::uint64_t key;
        std::uint32_t idx;
    };
    std::vector<Entry> entries(n);
    std::vector<std::int32_t> cellX(n);
    std::vector<std::int32_t> cellZ(n);
    for (std::uint32_t i = 0; i < n; ++i) {
        cellX[i] = static_cast<std::int32_t>(floorDiv64(hs[i].x, cellSize));
        cellZ[i] = static_cast<std::int32_t>(floorDiv64(hs[i].z, cellSize));
        entries[i] = {cellKey(cellX[i], cellZ[i]), i};
    }
    std::sort(entries.begin(), entries.end(), [](const Entry& a, const Entry& b) {
        if (a.key != b.key) return a.key < b.key;
        return a.idx < b.idx;
    });
    std::vector<CellData> cells;
    cells.reserve(n);
    std::vector<std::uint32_t> cellOfHut(n);
    for (std::uint32_t p = 0; p < n;) {
        const std::uint64_t key = entries[p].key;
        CellData cell;
        cell.cx = cellCoordX(key);
        cell.cz = cellCoordZ(key);
        cell.minX = std::numeric_limits<std::int32_t>::max();
        cell.maxX = std::numeric_limits<std::int32_t>::min();
        cell.minZ = std::numeric_limits<std::int32_t>::max();
        cell.maxZ = std::numeric_limits<std::int32_t>::min();
        const std::uint32_t cellIndex = static_cast<std::uint32_t>(cells.size());
        std::uint32_t q = p;
        while (q < n && entries[q].key == key) {
            const std::uint32_t idx = entries[q].idx;
            cellOfHut[idx] = cellIndex;
            const BedrockHut& h = hs[idx];
            cell.minX = std::min(cell.minX, h.x);
            cell.maxX = std::max(cell.maxX, h.x);
            cell.minZ = std::min(cell.minZ, h.z);
            cell.maxZ = std::max(cell.maxZ, h.z);
            ++q;
        }
        cells.push_back(cell);
        p = q;
    }
    entries.clear();
    entries.shrink_to_fit();

    const std::uint32_t numCells = static_cast<std::uint32_t>(cells.size());
    std::vector<std::uint64_t> keys(numCells);
    for (std::uint32_t i = 0; i < numCells; ++i) keys[i] = cellKey(cells[i].cx, cells[i].cz);
    CellMap map;
    map.build(keys);

    std::vector<std::uint32_t> parent(numCells);
    std::vector<std::uint32_t> dsuSize(numCells, 1);
    for (std::uint32_t i = 0; i < numCells; ++i) parent[i] = i;
    auto findRoot = [&parent](std::uint32_t a) {
        while (parent[a] != a) {
            parent[a] = parent[parent[a]];
            a = parent[a];
        }
        return a;
    };
    auto unite = [&parent, &dsuSize, &findRoot](std::uint32_t a, std::uint32_t b) {
        a = findRoot(a);
        b = findRoot(b);
        if (a == b) return;
        if (dsuSize[a] < dsuSize[b]) std::swap(a, b);
        parent[b] = a;
        dsuSize[a] += dsuSize[b];
    };
    // Two huts can be covered by one center only if their Chebyshev distance
    // is <= 2*outerRadius == cellSize. Adjacent cells are linked when their
    // bounding boxes are within that span on both axes.
    const std::int64_t span = cellSize;
    static const int kDX[4] = {1, 1, 1, 0};
    static const int kDZ[4] = {-1, 0, 1, 1};
    for (std::uint32_t ci = 0; ci < numCells; ++ci) {
        const CellData& c = cells[ci];
        for (int k = 0; k < 4; ++k) {
            const std::int32_t ni = map.find(cellKey(c.cx + kDX[k], c.cz + kDZ[k]));
            if (ni < 0) continue;
            const CellData& d = cells[static_cast<std::size_t>(ni)];
            const std::int64_t gapX = std::max<std::int64_t>(
                0, std::max(static_cast<std::int64_t>(d.minX) - c.maxX,
                            static_cast<std::int64_t>(c.minX) - d.maxX));
            if (gapX > span) continue;
            const std::int64_t gapZ = std::max<std::int64_t>(
                0, std::max(static_cast<std::int64_t>(d.minZ) - c.maxZ,
                            static_cast<std::int64_t>(c.minZ) - d.maxZ));
            if (gapZ > span) continue;
            unite(ci, static_cast<std::uint32_t>(ni));
        }
    }

    std::vector<std::uint32_t> rootCluster(numCells, std::numeric_limits<std::uint32_t>::max());
    std::vector<std::uint32_t> cellCluster(numCells);
    std::uint32_t clusterCount = 0;
    for (std::uint32_t ci = 0; ci < numCells; ++ci) {
        const std::uint32_t r = findRoot(ci);
        if (rootCluster[r] == std::numeric_limits<std::uint32_t>::max()) {
            rootCluster[r] = clusterCount++;
        }
        cellCluster[ci] = rootCluster[r];
    }
    std::vector<std::uint32_t> counts(clusterCount, 0);
    for (std::uint32_t i = 0; i < n; ++i) ++counts[cellCluster[cellOfHut[i]]];
    std::vector<std::uint32_t> start(clusterCount + 1, 0);
    for (std::uint32_t c = 0; c < clusterCount; ++c) start[c + 1] = start[c] + counts[c];
    clusterHutIdx.resize(n);
    std::vector<std::uint32_t> cursor(start.begin(), start.begin() + clusterCount);
    for (std::uint32_t i = 0; i < n; ++i) {
        const std::uint32_t cid = cellCluster[cellOfHut[i]];
        clusterHutIdx[cursor[cid]++] = i;
    }
    clusters.resize(clusterCount);
    for (std::uint32_t c = 0; c < clusterCount; ++c) {
        clusters[c].begin = start[c];
        clusters[c].end = start[c + 1];
        clusters[c].firstHut = clusterHutIdx[start[c]];
    }
    std::sort(clusters.begin(), clusters.end(), [](const ClusterInfo& a, const ClusterInfo& b) {
        const std::uint32_t sa = a.end - a.begin;
        const std::uint32_t sb = b.end - b.begin;
        if (sa != sb) return sa > sb;
        return a.firstHut < b.firstHut;
    });
}

// Valid upper bound on any center's coverage inside the cluster: every center
// covers only huts inside a 2x2 block of cells of size `cellSize`. Callers
// pass the same cell size used for clustering: 2*outerRadius normally, or
// min(2*outerRadius, 208) with the pre-1.20.50 96-block horizontal limit
// (two covered huts have chunk NW-centres at most 192 blocks apart per axis;
// for arbitrary origins inside a chunk the origin slack adds up to 15 blocks,
// so the safe covered-pair span is 207 -> cell 208; tighter than 2*128=256).
int clusterUpperBound(const std::vector<LocalHut>& lh, std::int64_t cellSize) {
    const std::size_t n = lh.size();
    if (n <= 1 || cellSize <= 0) return static_cast<int>(n);
    const std::int64_t cs = cellSize;
    std::vector<std::uint64_t> keys;
    keys.reserve(n);
    for (const LocalHut& h : lh) {
        keys.push_back(cellKey(floorDiv64(h.x, cs), floorDiv64(h.z, cs)));
    }
    std::sort(keys.begin(), keys.end());
    std::vector<std::uint64_t> ukeys;
    std::vector<int> ucount;
    ukeys.reserve(keys.size());
    ucount.reserve(keys.size());
    for (std::size_t i = 0; i < keys.size();) {
        std::size_t j = i + 1;
        while (j < keys.size() && keys[j] == keys[i]) ++j;
        ukeys.push_back(keys[i]);
        ucount.push_back(static_cast<int>(j - i));
        i = j;
    }
    auto countAtCell = [&ukeys, &ucount](std::int32_t cx, std::int32_t cz) -> int {
        const std::uint64_t key = cellKey(cx, cz);
        const auto it = std::lower_bound(ukeys.begin(), ukeys.end(), key);
        if (it == ukeys.end() || *it != key) return 0;
        return ucount[static_cast<std::size_t>(it - ukeys.begin())];
    };
    int best = 0;
    for (std::size_t i = 0; i < ukeys.size(); ++i) {
        const std::int32_t cx = cellCoordX(ukeys[i]);
        const std::int32_t cz = cellCoordZ(ukeys[i]);
        for (int ox = 0; ox <= 1; ++ox) {
            for (int oz = 0; oz <= 1; ++oz) {
                const std::int32_t ax = cx - ox;
                const std::int32_t az = cz - oz;
                const int sum = countAtCell(ax, az) + countAtCell(ax + 1, az) +
                                countAtCell(ax, az + 1) + countAtCell(ax + 1, az + 1);
                if (sum > best) best = sum;
            }
        }
    }
    return std::min(best, static_cast<int>(n));
}

// ---------------------------------------------------------------------------
// Local refinement helpers
// ---------------------------------------------------------------------------

// Steepest-ascent over the 8-neighbourhood (1-block steps). Only strictly
// improving moves are taken, so the first-seen tie rule is preserved.
void hillClimb(EvalState& st, std::int32_t startX, std::int32_t startZ,
               const std::atomic<bool>* cancel, bool& cancelSeen) {
    static const int kDX[8] = {-1, 0, 1, -1, 1, -1, 0, 1};
    static const int kDZ[8] = {-1, -1, -1, 0, 0, 1, 1, 1};
    if (st.stop) return;
    std::int32_t curX = startX;
    std::int32_t curZ = startZ;
    int cur = st.countAt(curX, curZ, -1);
    for (int step = 0; step < 64; ++step) {
        if (checkCancel(cancel, cancelSeen, &st)) return;
        int bestNext = cur;
        std::int32_t nextX = curX;
        std::int32_t nextZ = curZ;
        for (int k = 0; k < 8; ++k) {
            const std::int32_t nx = curX + kDX[k];
            const std::int32_t nz = curZ + kDZ[k];
            if (nx < st.bounds.minX || nx > st.bounds.maxX || nz < st.bounds.minZ ||
                nz > st.bounds.maxZ) {
                continue;
            }
            const int c = st.countAt(nx, nz, cur);
            if (c > bestNext) {
                bestNext = c;
                nextX = nx;
                nextZ = nz;
            }
        }
        if (bestNext <= cur) break;
        cur = bestNext;
        curX = nextX;
        curZ = nextZ;
        if (cur > st.bestCount) {
            st.bestCount = cur;
            st.bestX = curX;
            st.bestZ = curZ;
            st.improvements.push_back({curX, curZ, cur});
            if (st.improvements.size() > 24) st.improvements.erase(st.improvements.begin());
            if (st.bestCount >= st.maxTarget) {
                st.stop = true;
                return;
            }
        }
    }
}

// Exhaustively evaluates the integer window around the current best center.
void localWindow(EvalState& st, int radius, const std::atomic<bool>* cancel,
                 bool& cancelSeen) {
    if (st.stop) return;
    const std::int32_t cx = st.bestX;
    const std::int32_t cz = st.bestZ;
    for (int dx = -radius; dx <= radius; ++dx) {
        if (checkCancel(cancel, cancelSeen, &st)) return;
        const std::int64_t x64 = static_cast<std::int64_t>(cx) + dx;
        if (x64 < st.bounds.minX || x64 > st.bounds.maxX) continue;
        for (int dz = -radius; dz <= radius; ++dz) {
            const std::int64_t z64 = static_cast<std::int64_t>(cz) + dz;
            if (z64 < st.bounds.minZ || z64 > st.bounds.maxZ) continue;
            st.consider(static_cast<std::int32_t>(x64), static_cast<std::int32_t>(z64));
            if (st.stop) return;
        }
    }
}

// ---------------------------------------------------------------------------
// Heuristic cluster solver (large / over-budget clusters)
// ---------------------------------------------------------------------------

struct HeuristicOutcome {
    int count = 0;
    std::int32_t x = 0;
    std::int32_t z = 0;
};

HeuristicOutcome solveClusterHeuristically(const std::vector<LocalHut>& lh,
                                           const ModelData& md, const BlockBounds& bounds,
                                           int clusterMax, const std::atomic<bool>* cancel,
                                           bool& cancelSeen) {
    HeuristicOutcome outcome;
    const int n = static_cast<int>(lh.size());
    if (n <= 0) return outcome;

    EvalState st;
    st.lh = &lh;
    st.md = &md;
    st.bounds = bounds;
    st.n = n;
    st.maxTarget = std::max(1, clusterMax);

    // Bounding box (for budgets / edge candidates).
    std::int32_t minX = lh[0].x, maxX = lh[0].x, minZ = lh[0].z, maxZ = lh[0].z;
    for (const LocalHut& h : lh) {
        minX = std::min(minX, h.x);
        maxX = std::max(maxX, h.x);
        minZ = std::min(minZ, h.z);
        maxZ = std::max(maxZ, h.z);
    }

    st.useIndex = n > 128;
    if (st.useIndex) st.grid.build(lh, std::max<std::int64_t>(1, md.outer));

    // Candidate work budget: keep the estimated number of covered-hut checks
    // bounded regardless of cluster density. `candCap` is a deterministic cap
    // on how many distinct candidate centers the heuristic will generate.
    const double bboxArea =
        std::max(1.0, static_cast<double>(maxX - minX + 1) *
                          static_cast<double>(maxZ - minZ + 1));
    const double avgCoverage = static_cast<double>(n) * kPi *
                               static_cast<double>(md.outer) *
                               static_cast<double>(md.outer) / bboxArea;
    const double perQuery = st.useIndex ? std::max(1.0, avgCoverage * 1.7)
                                        : static_cast<double>(n);
    constexpr double kOpBudget = 100000000.0;
    std::size_t candCap = static_cast<std::size_t>(
        std::min(1000000.0, std::max(30000.0, kOpBudget / perQuery)));

    // Anchors: all huts when small, evenly sampled otherwise.
    std::size_t anchorTarget = std::min<std::size_t>(
        static_cast<std::size_t>(n),
        std::min<std::size_t>(4096, std::max<std::size_t>(24, candCap / 70)));
    std::vector<int> anchors;
    anchors.reserve(anchorTarget);
    if (anchorTarget == static_cast<std::size_t>(n)) {
        for (int i = 0; i < n; ++i) anchors.push_back(i);
    } else {
        for (std::size_t i = 0; i < anchorTarget; ++i) {
            anchors.push_back(static_cast<int>((i * static_cast<std::size_t>(n)) / anchorTarget));
        }
    }
    const int ringAngles = n <= 32 ? 32 : (anchorTarget <= 512 ? 16 : 8);
    std::vector<double> cosv(static_cast<std::size_t>(ringAngles));
    std::vector<double> sinv(static_cast<std::size_t>(ringAngles));
    for (int i = 0; i < ringAngles; ++i) {
        const double a = 2.0 * kPi * i / ringAngles;
        cosv[static_cast<std::size_t>(i)] = std::cos(a);
        sinv[static_cast<std::size_t>(i)] = std::sin(a);
    }

    std::vector<std::uint64_t> cand;
    cand.reserve(std::min<std::size_t>(candCap * 2, 2000000));
    auto pushClamped = [&cand, &bounds](std::int64_t x, std::int64_t z) {
        if (x < bounds.minX) x = bounds.minX;
        else if (x > bounds.maxX) x = bounds.maxX;
        if (z < bounds.minZ) z = bounds.minZ;
        else if (z > bounds.maxZ) z = bounds.maxZ;
        cand.push_back(packCenter(static_cast<std::int32_t>(x), static_cast<std::int32_t>(z)));
    };
    auto pushOffsets = [&pushClamped](std::int64_t x, std::int64_t z, int off) {
        for (int ox = -off; ox <= off; ++ox) {
            for (int oz = -off; oz <= off; ++oz) {
                pushClamped(x + ox, z + oz);
            }
        }
    };
    auto pushRounded = [&pushOffsets](double x, double z, int off) {
        pushOffsets(static_cast<std::int64_t>(std::llround(x)),
                    static_cast<std::int64_t>(std::llround(z)), off);
    };
    auto cancelRequested = [cancel]() {
        return cancel && cancel->load(std::memory_order_relaxed);
    };
    auto stopForCancel = [&]() {
        if (cancelRequested()) {
            cancelSeen = true;
            outcome.count = st.bestCount;
            outcome.x = st.bestX;
            outcome.z = st.bestZ;
            return true;
        }
        return false;
    };

    // Circles bounding one hut's feasible center region: the spawn-annulus
    // boundaries around the hut origin (24 / outer), plus - when the
    // pre-1.20.50 horizontal limit is active - the 96-block circle around
    // the hut's chunk NW-centre block. At most 3 circles per hut.
    struct GeomCircle {
        double x;
        double z;
        double r;
    };
    auto makeCircles = [&md](const LocalHut& h, GeomCircle* out) -> int {
        int count = 0;
        out[count++] = {static_cast<double>(h.x), static_cast<double>(h.z),
                        static_cast<double>(md.inner)};
        if (md.outer != md.inner) {
            out[count++] = {static_cast<double>(h.x), static_cast<double>(h.z),
                            static_cast<double>(md.outer)};
        }
        if (md.horizontal) {
            out[count++] = {static_cast<double>(h.chunkCenterX),
                            static_cast<double>(h.chunkCenterZ),
                            static_cast<double>(md.horizontalRadius)};
        }
        return count;
    };

    // ---- Phase A: square / cluster base candidates ------------------------
    {
        const std::int64_t sx0 = bounds.minX, sx1 = bounds.maxX;
        const std::int64_t sz0 = bounds.minZ, sz1 = bounds.maxZ;
        const std::int64_t scx = (sx0 + sx1) / 2;
        const std::int64_t scz = (sz0 + sz1) / 2;
        pushClamped(sx0, sz0);
        pushClamped(sx0, sz1);
        pushClamped(sx1, sz0);
        pushClamped(sx1, sz1);
        pushClamped(scx, scz);
        pushClamped(scx, sz0);
        pushClamped(scx, sz1);
        pushClamped(sx0, scz);
        pushClamped(sx1, scz);
        pushClamped(sx0 + (sx1 - sx0) / 4, scz);
        pushClamped(sx0 + (sx1 - sx0) * 3 / 4, scz);
        pushClamped(scx, sz0 + (sz1 - sz0) / 4);
        pushClamped(scx, sz0 + (sz1 - sz0) * 3 / 4);
        pushClamped((static_cast<std::int64_t>(minX) + maxX) / 2,
                    (static_cast<std::int64_t>(minZ) + maxZ) / 2);
        pushClamped(minX, minZ);
        pushClamped(maxX, maxZ);
        pushClamped(minX, maxZ);
        pushClamped(maxX, minZ);
        pushClamped(static_cast<std::int64_t>(minX) - md.outer, minZ);
        pushClamped(static_cast<std::int64_t>(maxX) + md.outer, maxZ);
        pushClamped(minX, static_cast<std::int64_t>(minZ) - md.outer);
        pushClamped(maxX, static_cast<std::int64_t>(maxZ) + md.outer);
    }

    // ---- Phase B: per-hut ring points, projections, square-edge hits ------
    {
        struct Target {
            double x;
            double z;
        };
        std::vector<Target> targets;
        targets.push_back({(static_cast<double>(bounds.minX) + bounds.maxX) * 0.5,
                           (static_cast<double>(bounds.minZ) + bounds.maxZ) * 0.5});
        targets.push_back({static_cast<double>(bounds.minX), static_cast<double>(bounds.minZ)});
        targets.push_back({static_cast<double>(bounds.minX), static_cast<double>(bounds.maxZ)});
        targets.push_back({static_cast<double>(bounds.maxX), static_cast<double>(bounds.minZ)});
        targets.push_back({static_cast<double>(bounds.maxX), static_cast<double>(bounds.maxZ)});
        targets.push_back({(static_cast<double>(minX) + maxX) * 0.5,
                           (static_cast<double>(minZ) + maxZ) * 0.5});
        double projRadii[3] = {static_cast<double>(md.inner),
                               (static_cast<double>(md.inner) + md.outer) * 0.5,
                               static_cast<double>(md.outer)};
        int projCount = 3;
        if (md.inner == md.outer) projCount = 1;
        std::vector<double> ringRadii;
        ringRadii.push_back(static_cast<double>(md.inner));
        if (md.outer != md.inner) ringRadii.push_back(static_cast<double>(md.outer));
        if (n <= 64 && md.outer != md.inner) {
            ringRadii.push_back((static_cast<double>(md.inner) + md.outer) * 0.5);
        }
        for (int ai : anchors) {
            const LocalHut& h = lh[static_cast<std::size_t>(ai)];
            for (int k = 0; k < ringAngles; ++k) {
                for (double r : ringRadii) {
                    pushRounded(h.x + r * cosv[static_cast<std::size_t>(k)],
                                h.z + r * sinv[static_cast<std::size_t>(k)], 0);
                }
            }
            if (md.horizontal) {
                // MCPE-102197 disk boundary: circle of radius 96 around the
                // hut chunk's NW-centre block.
                for (int k = 0; k < ringAngles; ++k) {
                    pushRounded(static_cast<double>(h.chunkCenterX) +
                                    md.horizontalRadius * cosv[static_cast<std::size_t>(k)],
                                static_cast<double>(h.chunkCenterZ) +
                                    md.horizontalRadius * sinv[static_cast<std::size_t>(k)],
                                0);
                }
            }
            for (const Target& t : targets) {
                const double vx = t.x - h.x;
                const double vz = t.z - h.z;
                const double len = std::sqrt(vx * vx + vz * vz);
                if (len < 1e-9) continue;
                const double ux = vx / len;
                const double uz = vz / len;
                for (int ri = 0; ri < projCount; ++ri) {
                    const double r = projRadii[ri];
                    pushRounded(h.x + ux * r, h.z + uz * r, 0);
                }
            }
        }

        // Circle / square-edge intersections for anchors whose annulus or
        // 96-block horizontal circle is clipped by the search square.
        std::vector<int> edgeCandidates;
        for (int ai : anchors) {
            const LocalHut& h = lh[static_cast<std::size_t>(ai)];
            bool clipped = static_cast<std::int64_t>(h.x) - md.outer <= bounds.minX ||
                           static_cast<std::int64_t>(h.x) + md.outer >= bounds.maxX ||
                           static_cast<std::int64_t>(h.z) - md.outer <= bounds.minZ ||
                           static_cast<std::int64_t>(h.z) + md.outer >= bounds.maxZ;
            if (md.horizontal) {
                clipped = clipped ||
                          static_cast<std::int64_t>(h.chunkCenterX) - md.horizontalRadius <=
                              bounds.minX ||
                          static_cast<std::int64_t>(h.chunkCenterX) + md.horizontalRadius >=
                              bounds.maxX ||
                          static_cast<std::int64_t>(h.chunkCenterZ) - md.horizontalRadius <=
                              bounds.minZ ||
                          static_cast<std::int64_t>(h.chunkCenterZ) + md.horizontalRadius >=
                              bounds.maxZ;
            }
            if (clipped) {
                edgeCandidates.push_back(ai);
            }
        }
        if (edgeCandidates.size() > 256) {
            edgeCandidates = sampleEvenly(edgeCandidates, 256);
        }
        for (int ai : edgeCandidates) {
            const LocalHut& h = lh[static_cast<std::size_t>(ai)];
            GeomCircle circles[3];
            const int circleCount = makeCircles(h, circles);
            for (int ri = 0; ri < circleCount; ++ri) {
                const double ccx = circles[ri].x;
                const double ccz = circles[ri].z;
                const double r = circles[ri].r;
                const double r2 = r * r;
                for (int side = 0; side < 2; ++side) {
                    const double ex = static_cast<double>(side == 0 ? bounds.minX : bounds.maxX);
                    const double dx = ex - ccx;
                    const double rem = r2 - dx * dx;
                    if (rem >= 0) {
                        const double dz = std::sqrt(rem);
                        pushRounded(ex, ccz + dz, 1);
                        if (dz > 1e-7) pushRounded(ex, ccz - dz, 1);
                    }
                    const double ez = static_cast<double>(side == 0 ? bounds.minZ : bounds.maxZ);
                    const double dzz = ez - ccz;
                    const double remZ = r2 - dzz * dzz;
                    if (remZ >= 0) {
                        const double dxx = std::sqrt(remZ);
                        pushRounded(ccx + dxx, ez, 1);
                        if (dxx > 1e-7) pushRounded(ccx - dxx, ez, 1);
                    }
                }
            }
        }
    }
    if (stopForCancel()) return outcome;

    // ---- Phase C: pair circle intersections / midpoints -------------------
    {
        // Two huts can share a center only if their origins are within
        // 2*outerRadius and (with the horizontal limit) their chunk NW-centres
        // are within 2*horizontalRadius = 192 per axis. Origins can sit
        // anywhere in their chunk (NW-centre -7 .. +8), so the origin-pair
        // span can reach 2*96 + 15 = 207; use 208 as a safe bound.
        const std::int64_t span =
            md.horizontal ? std::min<std::int64_t>(2LL * md.outer,
                                                   2LL * md.horizontalRadius + 16)
                          : 2LL * md.outer;
        const int knn = n <= 64 ? 32 : (n <= 512 ? 24 : 12);
        std::vector<std::uint64_t> pairKeys;
        pairKeys.reserve(anchors.size() * 16);
        for (int ai : anchors) {
            const LocalHut& h = lh[static_cast<std::size_t>(ai)];
            std::vector<std::pair<std::int64_t, std::uint32_t>> neigh;
            if (st.useIndex) {
                const std::int64_t cs = st.grid.cellSize;
                const std::int64_t ax0 = floorDiv64(static_cast<std::int64_t>(h.x) - span, cs);
                const std::int64_t ax1 = floorDiv64(static_cast<std::int64_t>(h.x) + span, cs);
                const std::int64_t az0 = floorDiv64(static_cast<std::int64_t>(h.z) - span, cs);
                const std::int64_t az1 = floorDiv64(static_cast<std::int64_t>(h.z) + span, cs);
                for (std::int64_t ax = ax0; ax <= ax1; ++ax) {
                    for (std::int64_t az = az0; az <= az1; ++az) {
                        const std::int32_t ci = st.grid.map.find(cellKey(ax, az));
                        if (ci < 0) continue;
                        const SpatialGrid::Cell& cell =
                            st.grid.cells[static_cast<std::size_t>(ci)];
                        for (std::uint32_t k = cell.begin; k < cell.end; ++k) {
                            const std::uint32_t j = st.grid.order[k];
                            if (static_cast<int>(j) == ai) continue;
                            const LocalHut& o = lh[j];
                            const std::int64_t dx = static_cast<std::int64_t>(h.x) - o.x;
                            const std::int64_t dz = static_cast<std::int64_t>(h.z) - o.z;
                            if (abs64(dx) > span || abs64(dz) > span) continue;
                            neigh.push_back({dx * dx + dz * dz, j});
                        }
                    }
                }
            } else {
                for (int j = 0; j < n; ++j) {
                    if (j == ai) continue;
                    const LocalHut& o = lh[static_cast<std::size_t>(j)];
                    const std::int64_t dx = static_cast<std::int64_t>(h.x) - o.x;
                    const std::int64_t dz = static_cast<std::int64_t>(h.z) - o.z;
                    if (abs64(dx) > span || abs64(dz) > span) continue;
                    neigh.push_back({dx * dx + dz * dz, static_cast<std::uint32_t>(j)});
                }
            }
            if (static_cast<int>(neigh.size()) > knn) {
                std::nth_element(neigh.begin(), neigh.begin() + knn, neigh.end());
                neigh.resize(static_cast<std::size_t>(knn));
            }
            std::sort(neigh.begin(), neigh.end());
            for (const auto& nb : neigh) {
                std::uint32_t lo = static_cast<std::uint32_t>(ai);
                std::uint32_t hi = nb.second;
                if (lo > hi) std::swap(lo, hi);
                pairKeys.push_back((static_cast<std::uint64_t>(lo) << 32) | hi);
            }
        }
        std::sort(pairKeys.begin(), pairKeys.end());
        pairKeys.erase(std::unique(pairKeys.begin(), pairKeys.end()), pairKeys.end());
        const std::size_t pairBudget = std::min<std::size_t>(
            12000, std::max<std::size_t>(64, (candCap > cand.size() ? candCap - cand.size() : 0) / 42));
        if (pairKeys.size() > pairBudget) pairKeys.resize(pairBudget);

        const bool fullOffsets = pairKeys.size() <= 1200;
        const int off = fullOffsets ? 2 : 1;
        auto addRounded = [&pushRounded, off](double x, double z) {
            pushRounded(x, z, off);
        };
        auto addCirclePair = [&addRounded](const GeomCircle& a, const GeomCircle& b) {
            const double dx = b.x - a.x;
            const double dz = b.z - a.z;
            const double d2 = dx * dx + dz * dz;
            const double d = std::sqrt(d2);
            if (d < 1e-9) return;
            const double r1 = a.r;
            const double r2 = b.r;
            if (d > r1 + r2 + 1e-7 || d < std::fabs(r1 - r2) - 1e-7) return;
            const double aa = (r1 * r1 - r2 * r2 + d2) / (2.0 * d);
            double h2 = r1 * r1 - aa * aa;
            if (h2 < -1e-6) return;
            if (h2 < 0.0) h2 = 0.0;
            const double h = std::sqrt(h2);
            const double ux = dx / d;
            const double uz = dz / d;
            const double bx = a.x + aa * ux;
            const double bz = a.z + aa * uz;
            const double px = -uz * h;
            const double pz = ux * h;
            addRounded(bx + px, bz + pz);
            if (h > 1e-7) addRounded(bx - px, bz - pz);
        };
        for (std::uint64_t pk : pairKeys) {
            if (cand.size() >= candCap) break;
            const std::uint32_t a = static_cast<std::uint32_t>(pk >> 32);
            const std::uint32_t b = static_cast<std::uint32_t>(pk);
            const LocalHut& ha = lh[a];
            const LocalHut& hb = lh[b];
            GeomCircle ca[3];
            GeomCircle cb[3];
            const int na = makeCircles(ha, ca);
            const int nb = makeCircles(hb, cb);
            for (int ia = 0; ia < na; ++ia) {
                for (int ib = 0; ib < nb; ++ib) {
                    addCirclePair(ca[ia], cb[ib]);
                }
            }
            const std::int64_t mx = floorDiv64(static_cast<std::int64_t>(ha.x) + hb.x, 2);
            const std::int64_t mz = floorDiv64(static_cast<std::int64_t>(ha.z) + hb.z, 2);
            pushOffsets(mx, mz, 1);
        }
    }
    if (stopForCancel()) return outcome;

    // Evaluate the geometric candidate pass (square, rings, projections,
    // pair intersections, midpoints) before the taxicab/chunk candidates are
    // even generated. A high early cutoff makes the auxiliary chunk pass
    // cheap, and reaching the cluster's upper bound skips it entirely.
    std::sort(cand.begin(), cand.end());
    cand.erase(std::unique(cand.begin(), cand.end()), cand.end());
    for (std::size_t i = 0; i < cand.size(); ++i) {
        if ((i & 4095u) == 0 && checkCancel(cancel, cancelSeen, &st)) break;
        std::int32_t x = 0;
        std::int32_t z = 0;
        unpackCenter(cand[i], x, z);
        st.consider(x, z);
        if (st.stop) break;
    }
    if (cancelSeen || st.stop) {
        outcome.count = st.bestCount;
        outcome.x = st.bestX;
        outcome.z = st.bestZ;
        return outcome;
    }
    const std::size_t seedEnd = cand.size();

    // ---- Phase D: taxicab / chunk-boundary candidates ---------------------
    if (md.taxicab && cand.size() < candCap) {
        const int L = md.limit;
        const int Ktax = 12;
        std::vector<double> taxCos(static_cast<std::size_t>(Ktax));
        std::vector<double> taxSin(static_cast<std::size_t>(Ktax));
        for (int i = 0; i < Ktax; ++i) {
            const double a = 2.0 * kPi * i / Ktax;
            taxCos[static_cast<std::size_t>(i)] = std::cos(a);
            taxSin[static_cast<std::size_t>(i)] = std::sin(a);
        }

        // D1: ring points that fall outside the allowed chunk diamond are
        // snapped to the nearest allowed boundary chunk.
        {
            std::vector<int> snapAnchors =
                anchors.size() > 1024 ? sampleEvenly(anchors, 1024) : anchors;
            for (int ai : snapAnchors) {
                const LocalHut& h = lh[static_cast<std::size_t>(ai)];
                GeomCircle circles[3];
                const int circleCount = makeCircles(h, circles);
                for (int k = 0; k < Ktax; ++k) {
                    for (int ri = 0; ri < circleCount; ++ri) {
                        const double ccx = circles[ri].x;
                        const double ccz = circles[ri].z;
                        const double r = circles[ri].r;
                        std::int64_t px = static_cast<std::int64_t>(
                            std::llround(ccx + r * taxCos[static_cast<std::size_t>(k)]));
                        std::int64_t pz = static_cast<std::int64_t>(
                            std::llround(ccz + r * taxSin[static_cast<std::size_t>(k)]));
                        px = std::max<std::int64_t>(bounds.minX, std::min<std::int64_t>(bounds.maxX, px));
                        pz = std::max<std::int64_t>(bounds.minZ, std::min<std::int64_t>(bounds.maxZ, pz));
                        const std::int32_t pcx = floorDiv16(static_cast<std::int32_t>(px));
                        const std::int32_t pcz = floorDiv16(static_cast<std::int32_t>(pz));
                        if (absInt(pcx - h.chunkX) + absInt(pcz - h.chunkZ) <= L) continue;
                        std::int64_t bestD = std::numeric_limits<std::int64_t>::max();
                        std::int64_t bx = px;
                        std::int64_t bz = pz;
                        for (int a = -L; a <= L; ++a) {
                            const int bAbs = L - absInt(a);
                            const int bCount = bAbs == 0 ? 1 : 2;
                            for (int bi = 0; bi < bCount; ++bi) {
                                const int b = bAbs == 0 ? 0 : (bi == 0 ? -bAbs : bAbs);
                                const std::int64_t x0 = static_cast<std::int64_t>(h.chunkX + a) * 16;
                                const std::int64_t z0 = static_cast<std::int64_t>(h.chunkZ + b) * 16;
                                const std::int64_t qx = std::max(x0, std::min(x0 + 15, px));
                                const std::int64_t qz = std::max(z0, std::min(z0 + 15, pz));
                                const std::int64_t dx = qx - px;
                                const std::int64_t dz = qz - pz;
                                const std::int64_t d2 = dx * dx + dz * dz;
                                if (d2 < bestD) {
                                    bestD = d2;
                                    bx = qx;
                                    bz = qz;
                                }
                            }
                        }
                        pushClamped(bx, bz);
                    }
                }
            }
        }

        // D2: corners of the chunks on the boundary of the allowed diamond.
        // Nearby huts share most of their chunk diamond, so boundary chunks
        // and corner lattice points are deduplicated across the selected
        // anchors before the +-1 offsets are emitted (no duplicate pushes /
        // evaluations when several huts share a boundary chunk).
        std::size_t remaining = candCap > cand.size() ? candCap - cand.size() : 0;
        const std::size_t perAnchorCorners = static_cast<std::size_t>(4 * L) * 4 * 9;
        const std::size_t cornerBudget = remaining * 35 / 100;
        // Chunk-corner centres are an auxiliary taxicab candidate family. A
        // bounded, evenly spread sample of anchors is enough for large
        // clusters while keeping the candidate count (and the O(n * cands)
        // evaluation cost) from growing quadratically with cluster size.
        const std::size_t kCornerAnchorCap = 12;
        const std::size_t cornerAnchors =
            perAnchorCorners == 0
                ? 0
                : std::min({anchors.size(), cornerBudget / perAnchorCorners,
                            kCornerAnchorCap});
        if (cornerAnchors > 0) {
            const std::vector<int> chosen =
                sampleEvenly(anchors, std::min(anchors.size(), cornerAnchors));
            std::vector<std::uint64_t> chunkKeys;
            chunkKeys.reserve(chosen.size() * static_cast<std::size_t>(4 * L));
            for (int ai : chosen) {
                const LocalHut& h = lh[static_cast<std::size_t>(ai)];
                for (int a = -L; a <= L; ++a) {
                    const int bAbs = L - absInt(a);
                    const int bCount = bAbs == 0 ? 1 : 2;
                    for (int bi = 0; bi < bCount; ++bi) {
                        const int b = bAbs == 0 ? 0 : (bi == 0 ? -bAbs : bAbs);
                        const std::uint64_t cx =
                            static_cast<std::uint32_t>(h.chunkX + a);
                        const std::uint64_t cz =
                            static_cast<std::uint32_t>(h.chunkZ + b);
                        chunkKeys.push_back((cx << 32) | cz);
                    }
                }
            }
            std::sort(chunkKeys.begin(), chunkKeys.end());
            chunkKeys.erase(std::unique(chunkKeys.begin(), chunkKeys.end()),
                            chunkKeys.end());
            std::vector<std::uint64_t> cornerKeys;
            cornerKeys.reserve(chunkKeys.size() * 4);
            for (std::uint64_t key : chunkKeys) {
                const std::int64_t ckx =
                    static_cast<std::int32_t>(static_cast<std::uint32_t>(key >> 32));
                const std::int64_t ckz =
                    static_cast<std::int32_t>(static_cast<std::uint32_t>(key));
                const std::int64_t x0 = ckx * 16;
                const std::int64_t z0 = ckz * 16;
                const std::int64_t xs[2] = {x0, x0 + 15};
                const std::int64_t zs[2] = {z0, z0 + 15};
                for (int xi = 0; xi < 2; ++xi) {
                    for (int zi = 0; zi < 2; ++zi) {
                        const std::int64_t x = std::max<std::int64_t>(
                            bounds.minX, std::min<std::int64_t>(bounds.maxX, xs[xi]));
                        const std::int64_t z = std::max<std::int64_t>(
                            bounds.minZ, std::min<std::int64_t>(bounds.maxZ, zs[zi]));
                        cornerKeys.push_back(packCenter(static_cast<std::int32_t>(x),
                                                       static_cast<std::int32_t>(z)));
                    }
                }
            }
            std::sort(cornerKeys.begin(), cornerKeys.end());
            cornerKeys.erase(std::unique(cornerKeys.begin(), cornerKeys.end()),
                             cornerKeys.end());
            for (std::uint64_t key : cornerKeys) {
                if (cand.size() >= candCap) break;
                std::int32_t x = 0;
                std::int32_t z = 0;
                unpackCenter(key, x, z);
                pushOffsets(x, z, 1);
            }
        }

    }
    if (stopForCancel()) return outcome;

    // ---- Evaluate the taxicab/chunk candidate tail in (x, z) order --------
    if (seedEnd < cand.size()) {
        std::sort(cand.begin() + static_cast<std::ptrdiff_t>(seedEnd), cand.end());
        cand.erase(std::unique(cand.begin() + static_cast<std::ptrdiff_t>(seedEnd),
                               cand.end()),
                   cand.end());
        for (std::size_t i = seedEnd; i < cand.size(); ++i) {
            if (((i - seedEnd) & 4095u) == 0 && checkCancel(cancel, cancelSeen, &st)) break;
            std::int32_t x = 0;
            std::int32_t z = 0;
            unpackCenter(cand[i], x, z);
            st.consider(x, z);
            if (st.stop) break;
        }
    }
    if (cancelSeen) {
        outcome.count = st.bestCount;
        outcome.x = st.bestX;
        outcome.z = st.bestZ;
        return outcome;
    }
    if (st.stop) {
        outcome.count = st.bestCount;
        outcome.x = st.bestX;
        outcome.z = st.bestZ;
        return outcome;
    }
    if (st.bestCount <= 0) return outcome;

    // ---- Phase E: local refinement ----------------------------------------
    auto refine = [&](int windowRadius) {
        if (st.stop) return;
        const std::vector<EvalState::Improvement> snapshot = st.improvements;
        const std::size_t start = snapshot.size() > 10 ? snapshot.size() - 10 : 0;
        for (std::size_t i = start; i < snapshot.size() && !st.stop; ++i) {
            hillClimb(st, snapshot[i].x, snapshot[i].z, cancel, cancelSeen);
            if (cancelSeen) return;
        }
        if (!st.stop) localWindow(st, windowRadius, cancel, cancelSeen);
        if (cancelSeen || st.stop) return;
        if (!st.improvements.empty()) {
            const EvalState::Improvement last = st.improvements.back();
            hillClimb(st, last.x, last.z, cancel, cancelSeen);
        }
    };
    refine(st.useIndex ? 10 : 6);
    if (cancelSeen || st.stop) {
        outcome.count = st.bestCount;
        outcome.x = st.bestX;
        outcome.z = st.bestZ;
        return outcome;
    }

    // ---- Phase F: focus on the covered set of the current best center ----
    for (int round = 0; round < 2; ++round) {
        if (st.stop || cancelSeen) break;
        const int before = st.bestCount;
        std::vector<int> covered;
        {
            const std::int32_t cxc = md.taxicab ? floorDiv16(st.bestX) : 0;
            const std::int32_t czc = md.taxicab ? floorDiv16(st.bestZ) : 0;
            covered.reserve(static_cast<std::size_t>(st.bestCount));
            for (int i = 0; i < n; ++i) {
                if (coversHut(lh[static_cast<std::size_t>(i)], st.bestX, st.bestZ, md, cxc,
                              czc)) {
                    covered.push_back(i);
                }
            }
        }
        if (covered.size() < 2) break;
        std::vector<int> sample = covered.size() > 16
                                      ? sampleEvenly(covered, 16)
                                      : covered;
        if (sample.size() < 2) break;
        std::vector<std::uint64_t> focus;
        focus.reserve(16384);
        auto pushFocus = [&focus, &bounds](std::int64_t x, std::int64_t z) {
            if (x < bounds.minX) x = bounds.minX;
            else if (x > bounds.maxX) x = bounds.maxX;
            if (z < bounds.minZ) z = bounds.minZ;
            else if (z > bounds.maxZ) z = bounds.maxZ;
            focus.push_back(packCenter(static_cast<std::int32_t>(x), static_cast<std::int32_t>(z)));
        };
        auto pushFocusOffsets = [&pushFocus](std::int64_t x, std::int64_t z, int off) {
            for (int ox = -off; ox <= off; ++ox) {
                for (int oz = -off; oz <= off; ++oz) pushFocus(x + ox, z + oz);
            }
        };
        const int focusAngles = 12;
        for (int idx : sample) {
            const LocalHut& h = lh[static_cast<std::size_t>(idx)];
            GeomCircle circles[3];
            const int circleCount = makeCircles(h, circles);
            for (int k = 0; k < focusAngles; ++k) {
                const double a = 2.0 * kPi * k / focusAngles;
                const double ca = std::cos(a);
                const double sa = std::sin(a);
                for (int ri = 0; ri < circleCount; ++ri) {
                    pushFocus(static_cast<std::int64_t>(
                                  std::llround(circles[ri].x + circles[ri].r * ca)),
                              static_cast<std::int64_t>(
                                  std::llround(circles[ri].z + circles[ri].r * sa)));
                }
            }
        }
        // Pair intersections among the sampled covered huts (annulus circles
        // and, when enabled, the 96-block horizontal circles).
        for (std::size_t i = 0; i < sample.size(); ++i) {
            const LocalHut& ha = lh[static_cast<std::size_t>(sample[i])];
            GeomCircle ca[3];
            const int na = makeCircles(ha, ca);
            for (std::size_t j = i + 1; j < sample.size(); ++j) {
                const LocalHut& hb = lh[static_cast<std::size_t>(sample[j])];
                const std::int64_t dxo = static_cast<std::int64_t>(hb.x) - ha.x;
                const std::int64_t dzo = static_cast<std::int64_t>(hb.z) - ha.z;
                if (abs64(dxo) > 2LL * md.outer || abs64(dzo) > 2LL * md.outer) continue;
                GeomCircle cb[3];
                const int nb = makeCircles(hb, cb);
                for (int ia = 0; ia < na; ++ia) {
                    for (int ib = 0; ib < nb; ++ib) {
                        const double dx = cb[ib].x - ca[ia].x;
                        const double dz = cb[ib].z - ca[ia].z;
                        const double d2 = dx * dx + dz * dz;
                        const double d = std::sqrt(d2);
                        if (d < 1e-9) continue;
                        const double r1 = ca[ia].r;
                        const double r2 = cb[ib].r;
                        if (d > r1 + r2 + 1e-7 || d < std::fabs(r1 - r2) - 1e-7) continue;
                        const double aa = (r1 * r1 - r2 * r2 + d2) / (2.0 * d);
                        double h2 = r1 * r1 - aa * aa;
                        if (h2 < -1e-6) continue;
                        if (h2 < 0.0) h2 = 0.0;
                        const double hh = std::sqrt(h2);
                        const double ux = dx / d;
                        const double uz = dz / d;
                        const double bx = ca[ia].x + aa * ux;
                        const double bz = ca[ia].z + aa * uz;
                        for (int s = 0; s < 2; ++s) {
                            if (s == 1 && hh <= 1e-7) continue;
                            const double sgn = s == 0 ? 1.0 : -1.0;
                            pushFocusOffsets(
                                static_cast<std::int64_t>(std::llround(bx - uz * hh * sgn)),
                                static_cast<std::int64_t>(std::llround(bz + ux * hh * sgn)), 1);
                        }
                    }
                }
            }
        }
        std::sort(focus.begin(), focus.end());
        focus.erase(std::unique(focus.begin(), focus.end()), focus.end());
        for (std::size_t i = 0; i < focus.size(); ++i) {
            if ((i & 2047u) == 0 && checkCancel(cancel, cancelSeen, &st)) break;
            std::int32_t x = 0;
            std::int32_t z = 0;
            unpackCenter(focus[i], x, z);
            st.consider(x, z);
            if (st.stop) break;
        }
        if (cancelSeen) break;
        if (st.bestCount > before && !st.stop) refine(4);
    }

    outcome.count = st.bestCount;
    outcome.x = st.bestX;
    outcome.z = st.bestZ;
    return outcome;
}

}  // namespace

// ---------------------------------------------------------------------------
// Public entry points
// ---------------------------------------------------------------------------

BedrockCoverage findBestBedrockCoverage(const std::vector<BedrockHut>& huts,
                                        const BlockBounds& bounds,
                                        const BedrockSpawnModel& model,
                                        const std::atomic<bool>* cancel) {
    BedrockCoverageOptions options;
    return findBestBedrockCoverage(huts, bounds, model, cancel, options);
}

BedrockCoverage findBestBedrockCoverage(const std::vector<BedrockHut>& huts,
                                        const BlockBounds& bounds,
                                        const BedrockSpawnModel& model,
                                        const std::atomic<bool>* cancel,
                                        const BedrockCoverageOptions& options) {
    BedrockCoverage result;
    result.totalHuts = static_cast<int>(huts.size());
    result.innerRadius = model.innerRadius;
    result.outerRadius = model.outerRadius;
    result.simDistance = model.simDistance;
    result.chunkTaxicabLimit = model.chunkTaxicabLimit;
    result.legacySpawn = model.legacySpawn;
    if (options.cancelled) *options.cancelled = false;

    if (!bounds.valid()) {
        result.centerX = 0;
        result.centerZ = 0;
        return result;
    }
    result.centerX = bounds.minX;
    result.centerZ = bounds.minZ;

    const ModelData md = makeModelData(model);

    // Unique, sorted origins. The order is internal and makes the solver
    // independent of the caller's input order.
    std::vector<BedrockHut> hs = huts;
    std::sort(hs.begin(), hs.end(), [](const BedrockHut& a, const BedrockHut& b) {
        if (a.x != b.x) return a.x < b.x;
        return a.z < b.z;
    });
    hs.erase(std::unique(hs.begin(), hs.end(), [](const BedrockHut& a, const BedrockHut& b) {
                 return a.x == b.x && a.z == b.z;
             }),
             hs.end());

    if (cancel && cancel->load(std::memory_order_relaxed)) {
        if (options.cancelled) *options.cancelled = true;
        return result;
    }
    if (hs.empty()) return result;
    if (md.outer < md.inner) return result;

    // Degenerate outer radius 0: only a center exactly on a hut origin can
    // cover anything (and only when the inner radius is 0).
    if (md.outer == 0) {
        for (const BedrockHut& h : hs) {
            if (h.x >= bounds.minX && h.x <= bounds.maxX && h.z >= bounds.minZ &&
                h.z <= bounds.maxZ) {
                result.valid = true;
                result.count = 1;
                result.centerX = h.x;
                result.centerZ = h.z;
                result.huts.push_back(h);
                return result;
            }
        }
        return result;
    }

    // Drop huts that no center inside the square can cover: nearer than
    // outerRadius for all centers, or farther than innerRadius for all centers.
    {
        std::size_t write = 0;
        for (std::size_t i = 0; i < hs.size(); ++i) {
            const BedrockHut& h = hs[i];
            const std::int64_t nx = std::max<std::int64_t>(
                bounds.minX, std::min<std::int64_t>(bounds.maxX, h.x));
            const std::int64_t nz = std::max<std::int64_t>(
                bounds.minZ, std::min<std::int64_t>(bounds.maxZ, h.z));
            const std::int64_t ddx = h.x - nx;
            const std::int64_t ddz = h.z - nz;
            if (ddx * ddx + ddz * ddz > md.outer2) continue;
            if (md.horizontal) {
                // The 96-block horizontal disk around the hut chunk's
                // NW-centre must also intersect the square.
                const std::int64_t ccx =
                    static_cast<std::int64_t>(floorDiv16(h.x)) * 16 + 7;
                const std::int64_t ccz =
                    static_cast<std::int64_t>(floorDiv16(h.z)) * 16 + 7;
                const std::int64_t hnx = std::max<std::int64_t>(
                    bounds.minX, std::min<std::int64_t>(bounds.maxX, ccx));
                const std::int64_t hnz = std::max<std::int64_t>(
                    bounds.minZ, std::min<std::int64_t>(bounds.maxZ, ccz));
                const std::int64_t hdx = ccx - hnx;
                const std::int64_t hdz = ccz - hnz;
                if (hdx * hdx + hdz * hdz > md.horizontal2) continue;
            }
            std::int64_t far2 = 0;
            {
                const std::int64_t dx0 = static_cast<std::int64_t>(h.x) - bounds.minX;
                const std::int64_t dx1 = static_cast<std::int64_t>(h.x) - bounds.maxX;
                const std::int64_t dz0 = static_cast<std::int64_t>(h.z) - bounds.minZ;
                const std::int64_t dz1 = static_cast<std::int64_t>(h.z) - bounds.maxZ;
                const std::int64_t fx = std::max(abs64(dx0), abs64(dx1));
                const std::int64_t fz = std::max(abs64(dz0), abs64(dz1));
                far2 = fx * fx + fz * fz;
            }
            if (far2 < md.inner2) continue;
            hs[write++] = h;
        }
        hs.resize(write);
    }
    if (hs.empty()) return result;

    // A single (filtered) hut needs only the exact O(outerRadius) x-scan.
    if (hs.size() == 1) {
        std::int32_t fx = 0;
        std::int32_t fz = 0;
        if (findFirstFeasibleCenterForSingleHut(hs[0], md, bounds, fx, fz)) {
            result.valid = true;
            result.count = 1;
            result.centerX = fx;
            result.centerZ = fz;
            result.huts.push_back(hs[0]);
        }
        return result;
    }

    // ---- Cluster -----------------------------------------------------------
    // Covered huts differ by at most 2*outerRadius per axis; with the
    // pre-1.20.50 96-block horizontal limit their chunk NW-centres are within
    // 192 blocks per axis, and arbitrary origins inside a chunk add up to 15
    // blocks of slack, so the safe covered-pair span is 2*96 + 15 = 207
    // (use 208), tighter than 2*128=256. The cluster link cell and the
    // upper-bound block cell both use this span, so every center's covered
    // huts stay inside one 2x2 block and all pairs that can share a center
    // are linked.
    const std::int64_t clusterCell =
        md.horizontal ? std::min<std::int64_t>(2LL * md.outer,
                                               2LL * md.horizontalRadius + 16)
                      : 2LL * md.outer;
    std::vector<ClusterInfo> clusters;
    std::vector<std::uint32_t> clusterHutIdx;
    buildClusters(hs, clusterCell, clusters, clusterHutIdx);

    std::uint64_t exactBudget = options.allowExactScan ? options.exactScanWorkBudget : 0;
    constexpr std::uint64_t kExactPerClusterCap = 4000000ULL;

    int bestCount = 0;
    std::int32_t bestX = 0;
    std::int32_t bestZ = 0;
    std::uint32_t bestBegin = 0;
    std::uint32_t bestEnd = 0;
    bool cancelSeen = false;
    std::vector<LocalHut> lh;

    for (const ClusterInfo& cluster : clusters) {
        if (checkCancel(cancel, cancelSeen, nullptr)) break;
        const std::uint32_t size = cluster.end - cluster.begin;
        if (static_cast<int>(size) <= bestCount) break;
        const std::uint32_t* idxs = clusterHutIdx.data() + cluster.begin;
        if (size == 1) {
            std::int32_t fx = 0;
            std::int32_t fz = 0;
            if (findFirstFeasibleCenterForSingleHut(hs[idxs[0]], md, bounds, fx, fz)) {
                bestCount = 1;
                bestX = fx;
                bestZ = fz;
                bestBegin = cluster.begin;
                bestEnd = cluster.end;
            }
            continue;
        }

        lh.clear();
        lh.reserve(size);
        std::int32_t minX = hs[idxs[0]].x, maxX = hs[idxs[0]].x;
        std::int32_t minZ = hs[idxs[0]].z, maxZ = hs[idxs[0]].z;
        std::int64_t reachMinX = std::numeric_limits<std::int64_t>::max();
        std::int64_t reachMaxX = std::numeric_limits<std::int64_t>::min();
        std::int64_t reachMinZ = std::numeric_limits<std::int64_t>::max();
        std::int64_t reachMaxZ = std::numeric_limits<std::int64_t>::min();
        for (std::uint32_t k = 0; k < size; ++k) {
            const BedrockHut& h = hs[idxs[k]];
            lh.push_back(makeLocalHut(h));
            minX = std::min(minX, h.x);
            maxX = std::max(maxX, h.x);
            minZ = std::min(minZ, h.z);
            maxZ = std::max(maxZ, h.z);
            const LocalHut& local = lh.back();
            std::int64_t rx0 = static_cast<std::int64_t>(h.x) - md.outer;
            std::int64_t rx1 = static_cast<std::int64_t>(h.x) + md.outer;
            std::int64_t rz0 = static_cast<std::int64_t>(h.z) - md.outer;
            std::int64_t rz1 = static_cast<std::int64_t>(h.z) + md.outer;
            if (md.horizontal) {
                rx0 = std::min(rx0, static_cast<std::int64_t>(local.chunkCenterX) -
                                       md.horizontalRadius);
                rx1 = std::max(rx1, static_cast<std::int64_t>(local.chunkCenterX) +
                                       md.horizontalRadius);
                rz0 = std::min(rz0, static_cast<std::int64_t>(local.chunkCenterZ) -
                                       md.horizontalRadius);
                rz1 = std::max(rz1, static_cast<std::int64_t>(local.chunkCenterZ) +
                                       md.horizontalRadius);
            }
            reachMinX = std::min(reachMinX, rx0);
            reachMaxX = std::max(reachMaxX, rx1);
            reachMinZ = std::min(reachMinZ, rz0);
            reachMaxZ = std::max(reachMaxZ, rz1);
        }

        int clusterMax = static_cast<int>(size);
        if (bestCount > 0) {
            const int bound = clusterUpperBound(lh, clusterCell);
            if (bound <= bestCount) continue;
            clusterMax = std::min(clusterMax, bound);
        }

        // Exact column sweep when the domain is small enough and budget allows.
        const std::int64_t x0 = std::max<std::int64_t>(bounds.minX, reachMinX);
        const std::int64_t x1 = std::min<std::int64_t>(bounds.maxX, reachMaxX);
        const std::int64_t z0 = std::max<std::int64_t>(bounds.minZ, reachMinZ);
        const std::int64_t z1 = std::min<std::int64_t>(bounds.maxZ, reachMaxZ);
        if (x0 > x1 || z0 > z1) continue;
        const std::uint64_t wX = static_cast<std::uint64_t>(x1 - x0 + 1);
        const std::uint64_t wZ = static_cast<std::uint64_t>(z1 - z0 + 1);
        const std::uint64_t cost = wX * (wZ + static_cast<std::uint64_t>(size));
        if (options.allowExactScan && cost <= kExactPerClusterCap && cost <= exactBudget) {
            exactBudget -= cost;
            const ExactResult er = runExactSweep(
                lh, md, static_cast<std::int32_t>(x0), static_cast<std::int32_t>(x1),
                static_cast<std::int32_t>(z0), static_cast<std::int32_t>(z1), clusterMax,
                cancel, cancelSeen);
            if (er.found && er.count > bestCount) {
                bestCount = er.count;
                bestX = er.x;
                bestZ = er.z;
                bestBegin = cluster.begin;
                bestEnd = cluster.end;
            }
            if (cancelSeen) break;
            continue;
        }

        HeuristicOutcome hr = solveClusterHeuristically(lh, md, bounds, clusterMax, cancel,
                                                        cancelSeen);
        if (hr.count > bestCount) {
            bestCount = hr.count;
            bestX = hr.x;
            bestZ = hr.z;
            bestBegin = cluster.begin;
            bestEnd = cluster.end;
        }
        if (cancelSeen) break;
    }

    if (cancelSeen) {
        if (options.cancelled) *options.cancelled = true;
    }

    if (bestCount > 0) {
        // Recompute the covered set from the chosen center (sorted by x, z
        // because the cluster's hut list is sorted).
        const std::int32_t cxc = md.taxicab ? floorDiv16(bestX) : 0;
        const std::int32_t czc = md.taxicab ? floorDiv16(bestZ) : 0;
        result.huts.reserve(static_cast<std::size_t>(bestCount));
        for (std::uint32_t k = bestBegin; k < bestEnd; ++k) {
            const BedrockHut& h = hs[clusterHutIdx[k]];
            const LocalHut l = makeLocalHut(h);
            if (coversHut(l, bestX, bestZ, md, cxc, czc)) result.huts.push_back(h);
        }
        result.count = static_cast<int>(result.huts.size());
        result.valid = result.count > 0;
        result.centerX = bestX;
        result.centerZ = bestZ;
    }
    return result;
}

}  // namespace witchfinder
