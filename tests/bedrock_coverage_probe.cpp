// WitchFinder v0.3 — standalone probe for the Bedrock max-coverage solver.
//
// Own main(), no test-framework dependency. Links only the solver (and the
// header-only model structs), so it can be built standalone in build-coverage/
// or through the project CMake target `witchfinder_coverage_probe`.
//
// Sections:
//   1. directed contract cases (zero/single/boundary/corner/taxicab/...)
//   2. exhaustive brute-force comparison on random small squares (default + heuristic-only)
//   3. exhaustive brute-force comparison on random medium squares (default + heuristic-only)
//   4. determinism / input-order independence / large covered-set
//   5. cancellation behaviour
//   6. synthetic timings (1k/10k/100k huts, sparse + dense, R=44/54/128)
//
// Exit code 0 iff every PASS criterion holds. Heuristic-only optimality gaps
// are reported (informational) because the default solver's exact-scan
// fallback guarantees the optimum on the small squares where it is exercised.

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <set>
#include <string>
#include <thread>
#include <utility>
#include <vector>

#include "core/model/types.h"
#include "core/search/bedrock_coverage.h"
#include "core/search/bedrock_mechanics.h"

using namespace witchfinder;

namespace {

int g_failures = 0;
int g_checks = 0;

void check(bool ok, const std::string& name, const std::string& detail = {}) {
    ++g_checks;
    if (ok) {
        std::printf("  [PASS] %s%s%s\n", name.c_str(), detail.empty() ? "" : " — ", detail.c_str());
    } else {
        ++g_failures;
        std::printf("  [FAIL] %s%s%s\n", name.c_str(), detail.empty() ? "" : " — ", detail.c_str());
    }
}

double msSince(std::chrono::steady_clock::time_point start) {
    return std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - start)
        .count();
}

// ---------------------------------------------------------------------------
// Deterministic PRNG
// ---------------------------------------------------------------------------

struct Rng {
    std::uint64_t state;
    explicit Rng(std::uint64_t seed) : state(seed) {}
    std::uint64_t next() {
        std::uint64_t z = (state += 0x9e3779b97f4a7c15ULL);
        z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
        z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
        return z ^ (z >> 31);
    }
    int range(int lo, int hi) {  // inclusive
        if (hi <= lo) return lo;
        return lo + static_cast<int>(next() % static_cast<std::uint64_t>(hi - lo + 1));
    }
    bool chance(int percent) { return static_cast<int>(next() % 100u) < percent; }
};

// ---------------------------------------------------------------------------
// Independent reference predicate + exhaustive integer brute force
// ---------------------------------------------------------------------------

std::int64_t refFloorDiv16(int v) {
    // Avoid signed `%`: MSVC 14.52 /O2 can miscompile it for negative
    // multiples of 16. q*16 > v detects that truncating division rounded up.
    const std::int64_t q = v / 16;
    return q * 16 > v ? q - 1 : q;
}

bool refCovered(const BedrockSpawnModel& m, int cx, int cz, const BedrockHut& h) {
    const std::int64_t dx = static_cast<std::int64_t>(h.x) - cx;
    const std::int64_t dz = static_cast<std::int64_t>(h.z) - cz;
    const std::int64_t d2 = dx * dx + dz * dz;
    const std::int64_t inner = static_cast<std::int64_t>(m.innerRadius) * m.innerRadius;
    const std::int64_t outer = static_cast<std::int64_t>(m.outerRadius) * m.outerRadius;
    if (d2 < inner || d2 > outer) return false;
    if (m.chunkTaxicabLimit > 0) {
        const std::int64_t man = std::llabs(refFloorDiv16(h.x) - refFloorDiv16(cx)) +
                                 std::llabs(refFloorDiv16(h.z) - refFloorDiv16(cz));
        if (man > m.chunkTaxicabLimit) return false;
    }
    return true;
}

std::vector<BedrockHut> uniqueHuts(const std::vector<BedrockHut>& in) {
    std::vector<BedrockHut> hs = in;
    std::sort(hs.begin(), hs.end(), [](const BedrockHut& a, const BedrockHut& b) {
        if (a.x != b.x) return a.x < b.x;
        return a.z < b.z;
    });
    hs.erase(std::unique(hs.begin(), hs.end(),
                         [](const BedrockHut& a, const BedrockHut& b) {
                             return a.x == b.x && a.z == b.z;
                         }),
             hs.end());
    return hs;
}

struct BruteResult {
    int count = 0;
    int x = 0;
    int z = 0;
};

// Exhaustive scan of every integer center in the square (x outer, z inner).
BruteResult bruteForce(const std::vector<BedrockHut>& rawHuts, const BlockBounds& b,
                       const BedrockSpawnModel& m) {
    const std::vector<BedrockHut> hs = uniqueHuts(rawHuts);
    BruteResult best;
    best.x = b.minX;
    best.z = b.minZ;
    for (std::int64_t x = b.minX; x <= b.maxX; ++x) {
        for (std::int64_t z = b.minZ; z <= b.maxZ; ++z) {
            int c = 0;
            for (const BedrockHut& h : hs) {
                if (refCovered(m, static_cast<int>(x), static_cast<int>(z), h)) ++c;
            }
            if (c > best.count) {
                best.count = c;
                best.x = static_cast<int>(x);
                best.z = static_cast<int>(z);
            }
        }
    }
    return best;
}

// Validates internal consistency of a plan against the contract using the
// independent reference predicate.
bool validatePlan(const std::vector<BedrockHut>& rawInput, const BlockBounds& b,
                  const BedrockSpawnModel& m, const BedrockCoverage& p, std::string& why) {
    if (p.totalHuts != static_cast<int>(rawInput.size())) {
        why = "totalHuts != input size";
        return false;
    }
    if (p.innerRadius != m.innerRadius || p.outerRadius != m.outerRadius ||
        p.chunkTaxicabLimit != m.chunkTaxicabLimit || p.simDistance != m.simDistance ||
        p.legacySpawn != m.legacySpawn) {
        why = "model pass-through fields mismatch";
        return false;
    }
    if (p.valid != (p.count > 0)) {
        why = "valid != (count > 0)";
        return false;
    }
    if (p.count != static_cast<int>(p.huts.size())) {
        why = "count != covered.size()";
        return false;
    }
    if (p.count == 0) {
        if (!p.huts.empty()) {
            why = "invalid plan has covered huts";
            return false;
        }
        return true;
    }
    if (p.centerX < b.minX || p.centerX > b.maxX || p.centerZ < b.minZ || p.centerZ > b.maxZ) {
        why = "center outside square";
        return false;
    }
    const std::vector<BedrockHut> hs = uniqueHuts(rawInput);
    std::set<std::pair<int, int>> seen;
    for (std::size_t i = 0; i < p.huts.size(); ++i) {
        const BedrockHut& h = p.huts[i];
        if (i > 0) {
            const BedrockHut& prev = p.huts[i - 1];
            if (prev.x > h.x || (prev.x == h.x && prev.z >= h.z)) {
                why = "covered list not strictly sorted by (x, z) / duplicate";
                return false;
            }
        }
        if (!seen.insert({h.x, h.z}).second) {
            why = "duplicate covered origin";
            return false;
        }
        if (!refCovered(m, p.centerX, p.centerZ, h)) {
            why = "covered origin not actually covered";
            return false;
        }
    }
    // Every covered origin must be one of the input huts (deduplicated).
    for (const BedrockHut& h : p.huts) {
        if (!std::binary_search(hs.begin(), hs.end(), h, [](const BedrockHut& a, const BedrockHut& c) {
                if (a.x != c.x) return a.x < c.x;
                return a.z < c.z;
            })) {
            why = "covered origin not in input";
            return false;
        }
    }
    // Recount all unique input huts covered by the returned center.
    int actual = 0;
    for (const BedrockHut& h : hs) {
        if (refCovered(m, p.centerX, p.centerZ, h)) ++actual;
    }
    if (actual != p.count) {
        why = "count != independent recount (" + std::to_string(actual) + " vs " +
              std::to_string(p.count) + ")";
        return false;
    }
    return true;
}

bool samePlan(const BedrockCoverage& a, const BedrockCoverage& b) {
    if (a.valid != b.valid || a.count != b.count || a.centerX != b.centerX ||
        a.centerZ != b.centerZ || a.totalHuts != b.totalHuts ||
        a.innerRadius != b.innerRadius || a.outerRadius != b.outerRadius ||
        a.simDistance != b.simDistance || a.chunkTaxicabLimit != b.chunkTaxicabLimit ||
        a.legacySpawn != b.legacySpawn) {
        return false;
    }
    if (a.huts.size() != b.huts.size()) return false;
    for (std::size_t i = 0; i < a.huts.size(); ++i) {
        if (a.huts[i].x != b.huts[i].x || a.huts[i].z != b.huts[i].z) return false;
    }
    return true;
}

// ---------------------------------------------------------------------------
// Model / case helpers
// ---------------------------------------------------------------------------

BedrockSpawnModel makeModel(int outer, int limit, bool legacy, int simDistance) {
    BedrockSpawnModel m;
    m.innerRadius = 24;
    m.outerRadius = outer;
    m.chunkTaxicabLimit = limit;
    m.legacySpawn = legacy;
    m.simDistance = simDistance;
    return m;
}

BedrockSpawnModel randomModel(Rng& rng) {
    BedrockSpawnModel m;
    m.innerRadius = 24;
    const int pick = rng.range(0, 99);
    if (pick < 18) {  // legacy 24..54
        m.outerRadius = 54;
        m.chunkTaxicabLimit = 0;
        m.legacySpawn = true;
        m.simDistance = rng.range(4, 12);
    } else if (pick < 36) {  // 1.18+ D=4: 24..44, no taxicab
        m.outerRadius = 44;
        m.chunkTaxicabLimit = 0;
        m.legacySpawn = false;
        m.simDistance = 4;
    } else if (pick < 82) {  // 1.18+ D>4: 24..128 + taxicab D-1
        const int d = rng.range(5, 12);
        m.outerRadius = 128;
        m.chunkTaxicabLimit = d - 1;
        m.legacySpawn = false;
        m.simDistance = d;
    } else {  // generic combinations (solver is model-driven, not version-driven)
        static const int outers[3] = {44, 54, 128};
        m.outerRadius = outers[rng.range(0, 2)];
        static const int limits[6] = {0, 0, 1, 3, 5, 8};
        m.chunkTaxicabLimit = limits[rng.range(0, 5)];
        m.legacySpawn = rng.chance(50);
        m.simDistance = rng.range(4, 12);
    }
    return m;
}

std::vector<BedrockHut> makeRandomHuts(Rng& rng, const BlockBounds& b, int targetN) {
    std::vector<BedrockHut> out;
    std::set<std::pair<int, int>> seen;
    auto add = [&](int x, int z) {
        if (seen.insert({x, z}).second) out.push_back(BedrockHut{x, z});
    };
    if (targetN > 0 && rng.chance(35)) {
        add(rng.chance(50) ? b.minX : b.maxX, rng.chance(50) ? b.minZ : b.maxZ);
    }
    if (targetN > 1 && rng.chance(25)) {
        add(rng.range(b.minX, b.maxX), rng.chance(50) ? b.minZ : b.maxZ);
    }
    int attempts = 0;
    while (static_cast<int>(out.size()) < targetN && attempts < targetN * 20 + 100) {
        add(rng.range(b.minX, b.maxX), rng.range(b.minZ, b.maxZ));
        ++attempts;
    }
    return out;
}

struct RandomCase {
    std::vector<BedrockHut> huts;
    BlockBounds bounds;
    BedrockSpawnModel model;
};

RandomCase makeRandomCase(Rng& rng, int sideMin, int sideMax, int nMin, int nMax) {
    RandomCase c;
    const int w = rng.range(sideMin, sideMax);
    const int hgt = rng.range(sideMin, sideMax);
    const int x0 = rng.range(-300, 300 - w);
    const int z0 = rng.range(-300, 300 - hgt);
    c.bounds.minX = x0;
    c.bounds.maxX = x0 + w - 1;
    c.bounds.minZ = z0;
    c.bounds.maxZ = z0 + hgt - 1;
    c.huts = makeRandomHuts(rng, c.bounds, rng.range(nMin, nMax));
    c.model = randomModel(rng);
    return c;
}

// ---------------------------------------------------------------------------
// Directed cases
// ---------------------------------------------------------------------------

void runDirectedCases() {
    std::printf("\n== 1. Directed contract cases ==\n");
    struct Case {
        std::string name;
        std::vector<BedrockHut> huts;
        BlockBounds bounds;
        BedrockSpawnModel model;
        int expected;
        bool useBrute;
    };
    auto B = [](int minX, int maxX, int minZ, int maxZ) {
        BlockBounds b;
        b.minX = minX;
        b.maxX = maxX;
        b.minZ = minZ;
        b.maxZ = maxZ;
        return b;
    };
    auto H = [](std::initializer_list<std::pair<int, int>> pts) {
        std::vector<BedrockHut> hs;
        for (const auto& p : pts) hs.push_back(BedrockHut{p.first, p.second});
        return hs;
    };
    const BedrockSpawnModel r128 = makeModel(128, 0, false, 8);
    const BedrockSpawnModel r128d8 = makeModel(128, 7, false, 8);
    const BedrockSpawnModel r54 = makeModel(54, 0, true, 8);
    const BedrockSpawnModel r44 = makeModel(44, 0, false, 4);
    BedrockSpawnModel zeroShellImage;  // inner == outer == 0: only the hut origin itself
    zeroShellImage.innerRadius = 0;
    zeroShellImage.outerRadius = 0;
    zeroShellImage.chunkTaxicabLimit = 0;
    zeroShellImage.legacySpawn = false;
    zeroShellImage.simDistance = 4;
    BedrockSpawnModel zeroInner;  // inner 0: center == hut origin is inside the shell
    zeroInner.innerRadius = 0;
    zeroInner.outerRadius = 44;
    zeroInner.chunkTaxicabLimit = 0;
    zeroInner.legacySpawn = false;
    zeroInner.simDistance = 4;

    std::vector<Case> cases;
    cases.push_back({"zero huts", {}, B(-100, 100, -100, 100), r128, 0, true});
    cases.push_back({"single hut, large square", H({{0, 0}}), B(-1000, 1000, -1000, 1000), r128, 1, false});
    cases.push_back({"single hut, square much smaller than inner radius", H({{0, 0}}), B(-5, 5, -5, 5), r128, 0, true});
    cases.push_back({"single hut, side 20 inside inner radius", H({{0, 0}}), B(-10, 9, -10, 9), r128, 0, true});
    cases.push_back({"single hut, side 34: corner distance just >= 24", H({{0, 0}}), B(-17, 16, -17, 16), r128, 1, true});
    cases.push_back({"inner boundary inclusive (d == 24, single column)", H({{0, 0}, {48, 0}}), B(24, 24, 0, 0), r128, 2, true});
    cases.push_back({"inner boundary just below excluded (d == 23)", H({{0, 0}, {46, 0}}), B(23, 23, 0, 0), r128, 0, true});
    cases.push_back({"inner boundary inclusive, negative side", H({{0, 0}, {-48, 0}}), B(-24, -24, 0, 0), r128, 2, true});
    cases.push_back({"outer boundary inclusive (d == 128, single column)", H({{0, 0}, {256, 0}}), B(128, 128, 0, 0), r128, 2, true});
    cases.push_back({"outer boundary + 1 excluded (d == 129)", H({{0, 0}, {258, 0}}), B(129, 129, 0, 0), r128, 0, true});
    cases.push_back({"inner hole excludes nearby pair (single row)", H({{0, 0}, {10, 0}}), B(0, 10, 0, 0), r128, 0, true});
    cases.push_back({"24/24 lens: center (24,0) covers pair 48 apart", H({{0, 0}, {48, 0}}), B(-100, 100, -100, 100), r128, 2, true});
    cases.push_back({"legacy shell 24..54, pair 108 apart", H({{0, 0}, {108, 0}}), B(-100, 100, -100, 100), r54, 2, true});
    cases.push_back({"D=4 shell 24..44, pair 88 apart", H({{0, 0}, {88, 0}}), B(-100, 100, -100, 100), r44, 2, true});
    cases.push_back({"taxicab boundary allowed (L=8, chunks 0/8/16)", H({{0, 0}, {256, 0}}), B(128, 128, 0, 0), makeModel(128, 8, false, 9), 2, true});
    cases.push_back({"taxicab boundary denied (L=7)", H({{0, 0}, {256, 0}}), B(128, 128, 0, 0), makeModel(128, 7, false, 8), 0, true});
    cases.push_back({"taxicab changes max count: L=4 -> 2", H({{0, 0}, {128, 0}}), B(-200, 200, -200, 200), makeModel(128, 4, false, 5), 2, true});
    cases.push_back({"taxicab changes max count: L=3 -> 1", H({{0, 0}, {128, 0}}), B(-200, 200, -200, 200), makeModel(128, 3, false, 4), 1, true});
    cases.push_back({"negative-coordinate floorDiv: hut chunk -1, center chunk 1, L=1 -> 0", H({{-1, 0}}), B(24, 24, 0, 0), makeModel(128, 1, false, 2), 0, true});
    cases.push_back({"negative-coordinate floorDiv: hut chunk -1, center chunk 1, L=2 -> 1", H({{-1, 0}}), B(24, 24, 0, 0), makeModel(128, 2, false, 3), 1, true});
    cases.push_back({"two far clusters: larger cluster wins (3 > 2)", H({{0, 0}, {48, 0}, {10000, 10000}, {10048, 10000}, {10024, 10024}}), B(-20000, 20000, -20000, 20000), r128, 3, false});
    cases.push_back({"duplicate input origins counted once", H({{5, 5}, {5, 5}, {5, 5}}), B(-100, 100, -100, 100), r128, 1, true});
    cases.push_back({"8 huts all covered by origin, inner boundary inclusive", H({{24, 0}, {-24, 0}, {0, 24}, {0, -24}, {17, 17}, {-17, 17}, {17, -17}, {-17, -17}}), B(-100, 100, -100, 100), r128, 8, true});
    cases.push_back({"center on square edge; two corner-ish huts at d=24", H({{0, 0}, {0, 48}}), B(0, 200, -200, 200), r128, 2, true});
    cases.push_back({"outer radius 0, inner 0: center exactly on hut", H({{5, 5}}), B(-10, 10, -10, 10), zeroShellImage, 1, true});
    cases.push_back({"outer radius 0, inner 24: impossible", H({{5, 5}}), B(-10, 10, -10, 10), makeModel(0, 0, false, 4), 0, true});
    cases.push_back({"inner == outer == 24: exact ring, pair 48 apart", H({{0, 0}, {48, 0}}), B(-100, 100, -100, 100), makeModel(24, 0, false, 4), 2, true});
    cases.push_back({"inner == outer == 128: exact ring, pair 256 apart", H({{0, 0}, {256, 0}}), B(128, 128, 0, 0), makeModel(128, 0, false, 4), 2, true});
    cases.push_back({"square smaller than 24 on one axis only (width 1, height 200)", H({{0, 0}, {0, 48}}), B(0, 0, -100, 100), makeModel(128, 0, false, 4), 2, true});
    cases.push_back({"all huts filtered: square entirely inside inner hole", H({{0, 0}, {5, 5}, {10, 10}}), B(0, 10, 0, 10), r128, 0, true});
    cases.push_back({"invalid bounds (minX > maxX) -> invalid plan", H({{0, 0}}), B(5, -5, 0, 10), r128, 0, false});
    cases.push_back({"world border negative: pair near -29,999,984", H({{-29999800, -29999800}, {-29999760, -29999800}}), B(-29999984, -29999000, -29999984, -29999000), r128, 2, false});
    cases.push_back({"world border positive: pair near +29,999,984", H({{29999800, 29999800}, {29999760, 29999800}}), B(29999000, 29999984, 29999000, 29999984), r128, 2, false});
    cases.push_back({"inner radius 0: center on hut origin covers it", H({{5, 5}}), B(0, 10, 0, 10), zeroInner, 1, true});

    int failed = 0;
    for (const Case& c : cases) {
        const BedrockCoverage p = findBestBedrockCoverage(c.huts, c.bounds, c.model);
        std::string why;
        bool ok = validatePlan(c.huts, c.bounds, c.model, p, why);
        bool expOk = (p.count == c.expected);
        if (!expOk) {
            why = "expected count " + std::to_string(c.expected) + ", got " +
                  std::to_string(p.count);
        }
        if (ok && c.useBrute) {
            const BruteResult br = bruteForce(c.huts, c.bounds, c.model);
            if (br.count != c.expected) {
                ok = false;
                why = "brute reference says " + std::to_string(br.count) + " (expected " +
                      std::to_string(c.expected) + ")";
            }
        }
        if (ok && expOk) {
            std::printf("  [PASS] %-62s count=%d center=(%d,%d)\n", c.name.c_str(), p.count,
                        p.centerX, p.centerZ);
            ++g_checks;
        } else {
            std::printf("  [FAIL] %-62s %s\n", c.name.c_str(), why.c_str());
            ++g_checks;
            ++g_failures;
            ++failed;
        }
    }
    std::printf("  directed: %d/%d passed\n", static_cast<int>(cases.size()) - failed,
                static_cast<int>(cases.size()));
}

// ---------------------------------------------------------------------------
// Random brute-force comparison
// ---------------------------------------------------------------------------

struct RandomStats {
    int cases = 0;
    int defaultMismatches = 0;
    int heuristicMismatches = 0;
    int maxGap = 0;
    int heuristicInvalid = 0;
    std::vector<std::string> samples;
};

RandomStats runRandomComparison(const std::string& label, Rng& rng, int cases, int sideMin,
                                int sideMax, int nMin, int nMax) {
    RandomStats stats;
    for (int ci = 0; ci < cases; ++ci) {
        int w = rng.range(sideMin, sideMax);
        int hgt = rng.range(sideMin, sideMax);
        if (ci % 10 == 0) {  // exercise very small / skinny squares too
            w = rng.range(1, 14);
            hgt = rng.range(1, 14);
        }
        const int x0 = rng.range(-300, 300 - w);
        const int z0 = rng.range(-300, 300 - hgt);
        RandomCase c;
        c.bounds.minX = x0;
        c.bounds.maxX = x0 + w - 1;
        c.bounds.minZ = z0;
        c.bounds.maxZ = z0 + hgt - 1;
        c.huts = makeRandomHuts(rng, c.bounds, rng.range(nMin, nMax));
        c.model = randomModel(rng);
        ++stats.cases;

        const BruteResult br = bruteForce(c.huts, c.bounds, c.model);

        const BedrockCoverage def = findBestBedrockCoverage(c.huts, c.bounds, c.model);
        std::string why;
        if (!validatePlan(c.huts, c.bounds, c.model, def, why)) {
            ++stats.defaultMismatches;
            if (stats.samples.size() < 8) stats.samples.push_back("DEFAULT INVALID: " + why);
        } else if (def.count != br.count) {
            ++stats.defaultMismatches;
            if (stats.samples.size() < 8) {
                stats.samples.push_back("default count " + std::to_string(def.count) +
                                        " vs brute " + std::to_string(br.count));
            }
        }

        // Heuristic-only (exact scan disabled) for quality reporting.
        BedrockCoverageOptions opt;
        opt.allowExactScan = false;
        const BedrockCoverage heur =
            findBestBedrockCoverage(c.huts, c.bounds, c.model, nullptr, opt);
        if (!validatePlan(c.huts, c.bounds, c.model, heur, why)) {
            ++stats.heuristicInvalid;
        } else if (heur.count != br.count) {
            ++stats.heuristicMismatches;
            stats.maxGap = std::max(stats.maxGap, br.count - heur.count);
            if (stats.samples.size() < 8) {
                stats.samples.push_back("heuristic count " + std::to_string(heur.count) +
                                        " vs brute " + std::to_string(br.count));
            }
        }
    }
    std::printf(
        "  %s: %d cases; default vs brute: %d mismatches; heuristic-only vs brute: %d "
        "mismatches (max count gap %d, invalid plans %d)\n",
        label.c_str(), stats.cases, stats.defaultMismatches, stats.heuristicMismatches,
        stats.maxGap, stats.heuristicInvalid);
    for (const std::string& s : stats.samples) std::printf("    sample: %s\n", s.c_str());
    return stats;
}

// ---------------------------------------------------------------------------
// Heuristic vs exact (dense / wide) — default exact scan as the reference
// ---------------------------------------------------------------------------

struct HeurCompareStats {
    int cases = 0;
    int exactInvalid = 0;
    int heuristicInvalid = 0;
    int mismatches = 0;
    int maxGap = 0;
    int sumGap = 0;
    double exactMs = 0.0;
    double heuristicMs = 0.0;
    std::vector<std::string> samples;
};

// Compares the heuristic-only path against the default solver (which is
// exact for these domains, per the brute-force-validated exact sweep). Used
// for dense clusters and for wide/sparse clusters that are too big for
// exhaustive brute force but small enough for the exact column sweep.
HeurCompareStats runHeuristicVsExact(const std::string& label, Rng& rng, int cases,
                                     int sideMin, int sideMax, int nMin, int nMax) {
    HeurCompareStats stats;
    for (int ci = 0; ci < cases; ++ci) {
        RandomCase c = makeRandomCase(rng, sideMin, sideMax, nMin, nMax);
        ++stats.cases;
        BedrockCoverageOptions exactOpt;
        exactOpt.exactScanWorkBudget = 2000000000ULL;
        const auto t0 = std::chrono::steady_clock::now();
        const BedrockCoverage exact =
            findBestBedrockCoverage(c.huts, c.bounds, c.model, nullptr, exactOpt);
        stats.exactMs += msSince(t0);
        BedrockCoverageOptions hopt;
        hopt.allowExactScan = false;
        const auto t1 = std::chrono::steady_clock::now();
        const BedrockCoverage heur =
            findBestBedrockCoverage(c.huts, c.bounds, c.model, nullptr, hopt);
        stats.heuristicMs += msSince(t1);
        std::string why;
        if (!validatePlan(c.huts, c.bounds, c.model, exact, why)) {
            ++stats.exactInvalid;
            if (stats.samples.size() < 6) stats.samples.push_back("exact INVALID: " + why);
            continue;
        }
        if (!validatePlan(c.huts, c.bounds, c.model, heur, why)) {
            ++stats.heuristicInvalid;
            if (stats.samples.size() < 6) stats.samples.push_back("heuristic INVALID: " + why);
            continue;
        }
        if (heur.count != exact.count) {
            ++stats.mismatches;
            const int gap = exact.count - heur.count;
            stats.maxGap = std::max(stats.maxGap, gap);
            stats.sumGap += gap;
            if (stats.samples.size() < 6) {
                stats.samples.push_back("heuristic " + std::to_string(heur.count) +
                                        " vs exact " + std::to_string(exact.count) + " (n=" +
                                        std::to_string(c.huts.size()) + ", R=" +
                                        std::to_string(c.model.outerRadius) + ", L=" +
                                        std::to_string(c.model.chunkTaxicabLimit) + ")");
            }
        }
    }
    std::printf(
        "  %s: %d cases; heuristic-only vs exact: %d mismatches (max gap %d, sum gap %d); "
        "invalid exact/heur %d/%d; exact %.1f ms, heuristic %.1f ms\n",
        label.c_str(), stats.cases, stats.mismatches, stats.maxGap, stats.sumGap,
        stats.exactInvalid, stats.heuristicInvalid, stats.exactMs, stats.heuristicMs);
    for (const std::string& s : stats.samples) std::printf("    sample: %s\n", s.c_str());
    return stats;
}

// ---------------------------------------------------------------------------
// Determinism / large covered set
// ---------------------------------------------------------------------------

void runDeterminismAndLargeCovered() {
    std::printf("\n== 4. Determinism, input-order independence, large covered set ==\n");
    Rng rng(0xC0FFEE1234ULL);
    BlockBounds wide;
    wide.minX = -2000;
    wide.maxX = 2000;
    wide.minZ = -2000;
    wide.maxZ = 2000;
    const BedrockSpawnModel model = makeModel(128, 7, false, 8);
    std::vector<BedrockHut> huts = makeRandomHuts(rng, wide, 400);

    const BedrockCoverage a = findBestBedrockCoverage(huts, wide, model);
    const BedrockCoverage b = findBestBedrockCoverage(huts, wide, model);
    const BedrockCoverage c = findBestBedrockCoverage(huts, wide, model);
    std::string why;
    check(validatePlan(huts, wide, model, a, why), "random 400-hut case valid", why);
    check(samePlan(a, b) && samePlan(b, c), "three identical runs give identical plans");

    std::vector<BedrockHut> reversed = huts;
    std::reverse(reversed.begin(), reversed.end());
    const BedrockCoverage rev = findBestBedrockCoverage(reversed, wide, model);
    check(samePlan(a, rev), "reversed input order gives identical plan");

    std::vector<BedrockHut> shuffled = huts;
    for (int i = static_cast<int>(shuffled.size()) - 1; i > 0; --i) {
        const int j = rng.range(0, i);
        std::swap(shuffled[static_cast<std::size_t>(i)], shuffled[static_cast<std::size_t>(j)]);
    }
    const BedrockCoverage shuf = findBestBedrockCoverage(shuffled, wide, model);
    check(samePlan(a, shuf), "shuffled input order gives identical plan");

    // Dense cluster (heuristic path, exact too expensive): determinism of the
    // heuristic must hold as well.
    BlockBounds denseB;
    denseB.minX = -400;
    denseB.maxX = 400;
    denseB.minZ = -400;
    denseB.maxZ = 400;
    std::vector<BedrockHut> dense = makeRandomHuts(rng, denseB, 3000);
    BedrockCoverageOptions hopt;
    hopt.allowExactScan = false;
    const BedrockCoverage h1 =
        findBestBedrockCoverage(dense, denseB, model, nullptr, hopt);
    const BedrockCoverage h2 =
        findBestBedrockCoverage(dense, denseB, model, nullptr, hopt);
    std::vector<BedrockHut> denseRev = dense;
    std::reverse(denseRev.begin(), denseRev.end());
    const BedrockCoverage h3 =
        findBestBedrockCoverage(denseRev, denseB, model, nullptr, hopt);
    check(validatePlan(dense, denseB, model, h1, why), "dense heuristic plan valid", why);
    check(samePlan(h1, h2) && samePlan(h1, h3),
          "heuristic deterministic across repeat and reversed input");

    // Large covered set: 4000 huts on/near an annulus around the origin, all
    // coverable by center (0,0). No taxicab limit here so the whole annulus
    // is inside the shell of (0,0).
    const BedrockSpawnModel ringModel = makeModel(128, 0, false, 8);
    std::vector<BedrockHut> ring;
    std::set<std::pair<int, int>> seen;
    Rng ringRng(0xABCDEF9876ULL);
    int guard = 0;
    while (ring.size() < 4000 && guard < 2000000) {
        ++guard;
        const int x = ringRng.range(-110, 110);
        const int z = ringRng.range(-110, 110);
        const std::int64_t d2 = static_cast<std::int64_t>(x) * x + static_cast<std::int64_t>(z) * z;
        if (d2 < 24LL * 24 || d2 > 110LL * 110) continue;
        if (!seen.insert({x, z}).second) continue;
        ring.push_back(BedrockHut{x, z});
    }
    BlockBounds ringB;
    ringB.minX = -1000;
    ringB.maxX = 1000;
    ringB.minZ = -1000;
    ringB.maxZ = 1000;
    std::printf("  large covered set: generated %d huts on annulus [24,110] around origin\n",
                static_cast<int>(ring.size()));
    const BedrockCoverage rp = findBestBedrockCoverage(ring, ringB, ringModel);
    check(validatePlan(ring, ringB, ringModel, rp, why), "large covered plan valid", why);
    check(rp.count == static_cast<int>(ring.size()),
          "all 4000 annulus huts covered (center (0,0) covers them)",
          "count=" + std::to_string(rp.count) + " center=(" + std::to_string(rp.centerX) +
              "," + std::to_string(rp.centerZ) + ")");
    const BedrockCoverage rph =
        findBestBedrockCoverage(ring, ringB, ringModel, nullptr, hopt);
    check(rph.count == static_cast<int>(ring.size()),
          "heuristic-only also finds all-covered center via square-center candidate",
          "count=" + std::to_string(rph.count));

    // Very large covered set (heuristic path, > exact-scan per-cluster cap):
    // 20000 unique annulus huts, all covered by (0,0); exercises a large
    // output vector and the cluster upper-bound target stop.
    std::vector<BedrockHut> bigRing;
    std::set<std::pair<int, int>> bigSeen;
    Rng bigRng(0x13579BDFULL);
    int bigGuard = 0;
    while (bigRing.size() < 20000 && bigGuard < 8000000) {
        ++bigGuard;
        const int x = bigRng.range(-110, 110);
        const int z = bigRng.range(-110, 110);
        const std::int64_t d2 = static_cast<std::int64_t>(x) * x + static_cast<std::int64_t>(z) * z;
        if (d2 < 24LL * 24 || d2 > 110LL * 110) continue;
        if (!bigSeen.insert({x, z}).second) continue;
        bigRing.push_back(BedrockHut{x, z});
    }
    std::printf("  very large covered set: generated %d annulus huts\n",
                static_cast<int>(bigRing.size()));
    const BedrockCoverage bigP = findBestBedrockCoverage(bigRing, ringB, ringModel);
    check(validatePlan(bigRing, ringB, ringModel, bigP, why), "very large covered plan valid",
          why);
    check(bigP.count == static_cast<int>(bigRing.size()),
          "all 20000 annulus huts covered (heuristic path, upper-bound target stop)",
          "count=" + std::to_string(bigP.count) + " center=(" + std::to_string(bigP.centerX) +
              "," + std::to_string(bigP.centerZ) + ")");
}

// ---------------------------------------------------------------------------
// Cancellation
// ---------------------------------------------------------------------------

void runCancellationTests() {
    std::printf("\n== 5. Cancellation ==\n");
    Rng rng(0x5EEDC0DEULL);
    BlockBounds b;
    b.minX = -8192;
    b.maxX = 8192;
    b.minZ = -8192;
    b.maxZ = 8192;
    const BedrockSpawnModel model = makeModel(128, 7, false, 8);
    std::vector<BedrockHut> huts = makeRandomHuts(rng, b, 60000);

    {
        std::atomic<bool> cancel{true};
        BedrockCoverageOptions opt;
        opt.cancelled = nullptr;
        bool cancelledOut = false;
        opt.cancelled = &cancelledOut;
        const auto t0 = std::chrono::steady_clock::now();
        const BedrockCoverage p =
            findBestBedrockCoverage(huts, b, model, &cancel, opt);
        const double ms = msSince(t0);
        check(cancelledOut, "pre-set cancel is observed (out flag)");
        check(p.count == 0 && !p.valid, "pre-set cancel returns empty plan");
        check(ms < 1000.0, "pre-set cancel returns promptly",
              std::to_string(ms) + " ms");
    }

    {
        // Mid-run cancellation on a dense cluster that exercises the heuristic.
        BlockBounds db;
        db.minX = -2000;
        db.maxX = 2000;
        db.minZ = -2000;
        db.maxZ = 2000;
        std::vector<BedrockHut> dense = makeRandomHuts(rng, db, 60000);
        std::atomic<bool> cancel{false};
        std::thread toggler([&cancel]() {
            std::this_thread::sleep_for(std::chrono::milliseconds(1));
            cancel.store(true, std::memory_order_relaxed);
        });
        BedrockCoverageOptions opt;
        bool cancelledOut = false;
        opt.cancelled = &cancelledOut;
        const auto t0 = std::chrono::steady_clock::now();
        const BedrockCoverage p =
            findBestBedrockCoverage(dense, db, model, &cancel, opt);
        toggler.join();
        const double ms = msSince(t0);
        std::string why;
        const bool valid = validatePlan(dense, db, model, p, why);
        check(valid, "mid-run cancel result is internally consistent", why);
        check(ms < 5000.0, "mid-run cancel finishes promptly",
              std::to_string(ms) + " ms, cancelled=" + (cancelledOut ? "true" : "false") +
                  ", count=" + std::to_string(p.count));
        std::printf("  info: mid-run cancel observed=%s elapsed=%.2f ms count=%d\n",
                    cancelledOut ? "true" : "false", ms, p.count);
    }
}

// ---------------------------------------------------------------------------
// Synthetic timings
// ---------------------------------------------------------------------------

std::vector<BedrockHut> makeSpreadHuts(Rng& rng, int halfSide, int n) {
    std::vector<BedrockHut> out;
    out.reserve(static_cast<std::size_t>(n));
    for (int i = 0; i < n; ++i) {
        out.push_back(BedrockHut{rng.range(-halfSide, halfSide), rng.range(-halfSide, halfSide)});
    }
    std::sort(out.begin(), out.end(), [](const BedrockHut& a, const BedrockHut& b) {
        if (a.x != b.x) return a.x < b.x;
        return a.z < b.z;
    });
    out.erase(std::unique(out.begin(), out.end(), [](const BedrockHut& a, const BedrockHut& b) {
                  return a.x == b.x && a.z == b.z;
              }),
              out.end());
    return out;
}

struct TimingCase {
    std::string label;
    int halfSide;
    int n;
    BedrockSpawnModel model;
    bool shuffle;
};

void runTimingCases() {
    std::printf("\n== 6. Synthetic timings (default solver) ==\n");
    std::printf("  %-42s %8s %7s %8s %6s %6s %12s %8s\n", "case", "huts", "R", "L", "count",
                "valid", "elapsed_ms", "status");
    std::vector<TimingCase> tcs;
    const BedrockSpawnModel modern = makeModel(128, 7, false, 8);
    const BedrockSpawnModel modernD12 = makeModel(128, 11, false, 12);
    const BedrockSpawnModel legacy = makeModel(54, 0, true, 8);
    const BedrockSpawnModel d4 = makeModel(44, 0, false, 4);

    // Sparse realistic: huts spread over a large square, mostly single clusters.
    tcs.push_back({"sparse half=262144 n=1000 R128 L7", 262144, 1000, modern, false});
    tcs.push_back({"sparse half=262144 n=10000 R128 L7", 262144, 10000, modern, false});
    tcs.push_back({"sparse half=262144 n=100000 R128 L7", 262144, 100000, modern, false});
    tcs.push_back({"sparse half=262144 n=100000 R128 L11", 262144, 100000, modernD12, false});
    tcs.push_back({"sparse half=2097152 n=100000 R128 L7 (max radius)", 2097152, 100000, modern, false});
    tcs.push_back({"sparse half=262144 n=10000 R54 L0 (legacy)", 262144, 10000, legacy, false});
    tcs.push_back({"sparse half=262144 n=10000 R44 L0 (D=4)", 262144, 10000, d4, false});

    // Dense stress: big connected components, heuristic candidate path.
    tcs.push_back({"dense half=4096 n=10000 R128 L7", 4096, 10000, modern, false});
    tcs.push_back({"dense half=16384 n=100000 R128 L7", 16384, 100000, modern, false});
    tcs.push_back({"dense half=2048 n=10000 R128 L7", 2048, 10000, modern, false});
    tcs.push_back({"dense half=16384 n=100000 R128 L7 (shuffled)", 16384, 100000, modern, true});

    Rng rng(0x71A1B2C3D4ULL);
    bool allValid = true;
    for (const TimingCase& tc : tcs) {
        BlockBounds b;
        b.minX = -tc.halfSide;
        b.maxX = tc.halfSide;
        b.minZ = -tc.halfSide;
        b.maxZ = tc.halfSide;
        std::vector<BedrockHut> huts = makeSpreadHuts(rng, tc.halfSide, tc.n);
        if (tc.shuffle) {
            for (int i = static_cast<int>(huts.size()) - 1; i > 0; --i) {
                const int j = rng.range(0, i);
                std::swap(huts[static_cast<std::size_t>(i)], huts[static_cast<std::size_t>(j)]);
            }
        }
        const auto t0 = std::chrono::steady_clock::now();
        const BedrockCoverage p = findBestBedrockCoverage(huts, b, tc.model);
        const double ms = msSince(t0);
        std::string why;
        const bool ok = validatePlan(huts, b, tc.model, p, why);
        if (!ok) allValid = false;
        const bool slow = ms > 120000.0;
        std::printf("  %-42s %8d %7d %8d %6d %6s %12.2f %8s\n", tc.label.c_str(),
                    static_cast<int>(huts.size()), tc.model.outerRadius,
                    tc.model.chunkTaxicabLimit, p.count, ok ? "yes" : "NO", ms,
                    slow ? "SLOW" : "ok");
        if (!ok) {
            std::printf("    validation error: %s\n", why.c_str());
            ++g_failures;
        }
        ++g_checks;
        if (slow) ++g_failures;
    }
    check(allValid, "all timing-case plans valid (recursively validated against reference)");
}

}  // namespace

int main() {
    std::printf("WitchFinder Bedrock coverage probe (v0.3 solver)\n");
    std::printf("Solver: src/core/search/bedrock_coverage.cpp\n");

    runDirectedCases();

    std::printf("\n== 2. Random small squares vs exhaustive brute force ==\n");
    Rng rngSmall(0x1BADB002ULL);
    const RandomStats small = runRandomComparison("small random", rngSmall, 400, 8, 64, 0, 12);
    check(small.defaultMismatches == 0,
          "default solver matches brute force on all small random cases",
          std::to_string(small.cases) + " cases");
    check(small.heuristicInvalid == 0, "heuristic-only plans are internally valid");

    std::printf("\n== 3. Random medium squares vs exhaustive brute force ==\n");
    Rng rngMedium(0x2BADB003ULL);
    const RandomStats medium = runRandomComparison("medium random", rngMedium, 70, 80, 160, 4, 28);
    check(medium.defaultMismatches == 0,
          "default solver matches brute force on all medium random cases",
          std::to_string(medium.cases) + " cases");
    check(medium.heuristicInvalid == 0, "heuristic-only medium plans are internally valid");

    Rng rngLarge(0x3BADB004ULL);
    const RandomStats larger = runRandomComparison("larger random", rngLarge, 20, 190, 260, 8, 22);
    check(larger.defaultMismatches == 0,
          "default solver matches brute force on larger random cases",
          std::to_string(larger.cases) + " cases");

    // Heuristic-only quality is informational, but guard against gross breakage.
    const int heurMismatch = small.heuristicMismatches + medium.heuristicMismatches +
                             larger.heuristicMismatches;
    const int heurTotal = small.cases + medium.cases + larger.cases;
    const double heurRate = 100.0 * static_cast<double>(heurMismatch) / std::max(1, heurTotal);
    std::printf("\n  heuristic-only optimality: %d/%d mismatches (%.2f%%), max gap %d\n",
                heurMismatch, heurTotal, heurRate,
                std::max({small.maxGap, medium.maxGap, larger.maxGap}));
    check(heurRate <= 5.0, "heuristic-only mismatch rate stays <= 5% (informational quality gate)",
          std::to_string(heurMismatch) + "/" + std::to_string(heurTotal) + " mismatches");

    std::printf("\n== 3b. Heuristic-only vs exact default on dense and wide clusters ==\n");
    Rng rngDense(0x4BADB005ULL);
    const HeurCompareStats dense =
        runHeuristicVsExact("dense clusters (side 300-420, n 300-900)", rngDense, 12, 300, 420,
                            300, 900);
    check(dense.exactInvalid == 0 && dense.heuristicInvalid == 0,
          "dense heuristic-vs-exact plans are internally valid");
    check(dense.mismatches == 0, "heuristic-only matches exact on dense clusters",
          std::to_string(dense.mismatches) + "/" + std::to_string(dense.cases) +
              " mismatches, max gap " + std::to_string(dense.maxGap));

    Rng rngWide(0x5BADB006ULL);
    const HeurCompareStats wide =
        runHeuristicVsExact("wide sparse clusters (side 800-1200, n 30-120)", rngWide, 10, 800,
                            1200, 30, 120);
    check(wide.exactInvalid == 0 && wide.heuristicInvalid == 0,
          "wide heuristic-vs-exact plans are internally valid");
    check(wide.mismatches == 0, "heuristic-only matches exact on wide sparse clusters",
          std::to_string(wide.mismatches) + "/" + std::to_string(wide.cases) +
              " mismatches, max gap " + std::to_string(wide.maxGap));

    runDeterminismAndLargeCovered();
    runCancellationTests();
    runTimingCases();

    std::printf("\n== Summary ==\n");
    std::printf("  checks: %d, failures: %d\n", g_checks, g_failures);
    std::printf("%s\n", g_failures == 0 ? "RESULT: PASS" : "RESULT: FAIL");
    return g_failures == 0 ? 0 : 1;
}
