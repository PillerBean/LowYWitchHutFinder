// WitchFinder v0.2 core regression tests (no Qt).
// Core search/estimation logic is unchanged from v0.1; v0.2 renames the
// namespace to `witchfinder`, bumps kAppVersion to 0.2.0 and hardens the issues
// found in the v0.1 QA (fast coordinator wake-up, int64 regionCount, threads<0).
//
// Covers:
//   * known structure positions + biome gate (11 public low-Y reference points)
//   * approximate Y regression against the 11 reference points
//   * search: hit set, progress callbacks, sorting, thread-count independence
//   * configuration validation, seed parsing, tp formatting
//   * cancellation (before start / mid-run), SearchJob state machine and restart
//   * invalid configurations and error propagation
//
// The optional `--benchmark` mode is used by benchmarks/benchmark.ps1.
#include "app/search_job.h"
#include "core/model/types.h"
#include "core/search/search_engine.h"
#include "core/worldgen/world_gen_adapter.h"

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <limits>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

using namespace witchfinder;

namespace {

int g_checks = 0;
int g_failures = 0;

void expect(bool condition, const char* expression, const char* file, int line) {
    ++g_checks;
    if (!condition) {
        std::fprintf(stderr, "FAIL %s:%d: %s\n", file, line, expression);
        ++g_failures;
    }
}

void expectEq(long long actual, long long expected, const char* expression, const char* file,
              int line) {
    ++g_checks;
    if (actual != expected) {
        std::fprintf(stderr, "FAIL %s:%d: %s -> actual %lld, expected %lld\n", file, line,
                     expression, actual, expected);
        ++g_failures;
    }
}

#define EXPECT(cond) expect((cond), #cond, __FILE__, __LINE__)
#define EXPECT_EQ(actual, expected)                                                           \
    expectEq(static_cast<long long>(actual), static_cast<long long>(expected),                 \
             #actual " == " #expected, __FILE__, __LINE__)

int floorDiv(int value, int divisor) {
    int q = value / divisor;
    int r = value % divisor;
    if (r != 0 && ((r < 0) != (divisor < 0))) --q;
    return q;
}

struct Known {
    int x;
    int z;
    int trueY;
    int dir;
    int sizeX;
    int sizeZ;
    int approxY;  // measured v0.1 cubiomes-port estimate (oriented footprint average)
};

// Public 11-point low-Y reference table (M33Galaxy/LowYSwampHut README §4.2).
// `approxY` is this v0.1 implementation's measured output, NOT the true Y.
const Known kKnown[] = {
    {-18740992, -18206128, -54, 1, 9, 7, -55}, {15008, -2784, -54, 1, 9, 7, -55},
    {7652592, -26905808, -43, 3, 9, 7, -43},   {-12547840, 13669712, -43, 0, 7, 9, -43},
    {8248000, 17264960, -44, 2, 7, 9, -44},    {12008512, -681920, -47, 1, 9, 7, -47},
    {-27133216, 20324032, -46, 2, 7, 9, -46},  {29190240, -12559360, -53, 2, 7, 9, -53},
    {14535024, -18059072, -47, 2, 7, 9, -47},  {-13654720, -21911344, -53, 3, 9, 7, -53},
    {-18756416, 6244480, -43, 3, 9, 7, -52},
};

constexpr std::int64_t kKnownSeed = -143551518615525778LL;

struct ProgressLog {
    std::mutex mutex;
    std::vector<SearchProgress> events;
    std::atomic<int> inCallback{0};
    std::atomic<bool> overlapped{false};

    void add(const SearchProgress& p) {
        if (inCallback.fetch_add(1, std::memory_order_acq_rel) != 0) {
            overlapped.store(true, std::memory_order_relaxed);
        }
        {
            std::lock_guard<std::mutex> lock(mutex);
            events.push_back(p);
        }
        inCallback.fetch_sub(1, std::memory_order_acq_rel);
    }

    std::vector<SearchProgress> snapshot() {
        std::lock_guard<std::mutex> lock(mutex);
        return events;
    }
};

double elapsedSince(std::chrono::steady_clock::time_point start) {
    return std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count();
}

void printOutcome(const char* label, const SearchOutcome& outcome) {
    std::printf("  %s: hits=%zu processed=%lld/%lld completed=%d cancelled=%d\n", label,
                outcome.hits.size(),
                static_cast<long long>(outcome.progress.processedRegions),
                static_cast<long long>(outcome.progress.totalRegions),
                outcome.progress.completed ? 1 : 0, outcome.cancelled ? 1 : 0);
}

// ---------------------------------------------------------------------------
// Seed parsing / config validation
// ---------------------------------------------------------------------------
void testSeedParsingAndConfig() {
    std::int64_t seed = 0;
    EXPECT(parseSeed("-143551518615525778", seed));
    EXPECT_EQ(seed, -143551518615525778LL);
    EXPECT(parseSeed(" 123 ", seed) && seed == 123);
    EXPECT(parseSeed("\t+42\r\n", seed) && seed == 42);
    EXPECT(parseSeed("00012", seed) && seed == 12);
    EXPECT(parseSeed("-0", seed) && seed == 0);

    // int64 limits.
    EXPECT(parseSeed("-9223372036854775808", seed));
    EXPECT_EQ(seed, std::numeric_limits<std::int64_t>::min());
    EXPECT(parseSeed("9223372036854775807", seed));
    EXPECT_EQ(seed, std::numeric_limits<std::int64_t>::max());
    EXPECT(!parseSeed("9223372036854775808", seed));   // overflow by one
    EXPECT(!parseSeed("-9223372036854775809", seed));  // underflow by one

    // Empty / malformed / trailing characters.
    EXPECT(!parseSeed("", seed));
    EXPECT(!parseSeed("  ", seed));
    EXPECT(!parseSeed("12x", seed));
    EXPECT(!parseSeed("abc", seed));
    EXPECT(!parseSeed("1 2", seed));
    EXPECT(!parseSeed("1.5", seed));
    EXPECT(!parseSeed("0x10", seed));
    EXPECT(!parseSeed("1e3", seed));
    EXPECT(!parseSeed("+", seed));
    EXPECT(!parseSeed("-", seed));
    EXPECT(!parseSeed("--1", seed));
    EXPECT(!parseSeed("+ 42", seed));
    EXPECT(!parseSeed("12\n34", seed));

    SearchConfig cfg = defaultSearchConfig();
    EXPECT_EQ(cfg.seed, 0);
    EXPECT_EQ(cfg.regionMinX, -512);
    EXPECT_EQ(cfg.regionMaxX, 511);
    EXPECT_EQ(cfg.regionMinZ, -512);
    EXPECT_EQ(cfg.regionMaxZ, 511);
    EXPECT_EQ(cfg.lowYThreshold, -40);
    EXPECT_EQ(cfg.threads, 0);
    EXPECT(validateSearchConfig(cfg));
    EXPECT_EQ(regionCount(cfg), 1048576LL);
    EXPECT_EQ(regionCount(SearchConfig{0, 29, 29, -6, -6, -40, 1}), 1LL);

    std::string reason;
    SearchConfig bad = cfg;
    bad.regionMinX = 5;
    bad.regionMaxX = 4;
    EXPECT(!validateSearchConfig(bad, &reason));
    EXPECT(!reason.empty());
    EXPECT_EQ(regionCount(bad), 0LL);
    reason.clear();

    bad = cfg;
    bad.regionMinZ = 5;
    bad.regionMaxZ = 4;
    EXPECT(!validateSearchConfig(bad, &reason));
    EXPECT(!reason.empty());
    EXPECT_EQ(regionCount(bad), 0LL);

    // World-border limits (regions -58594..58593).
    for (int which = 0; which < 4; ++which) {
        bad = cfg;
        if (which == 0) bad.regionMinX = -58595;
        if (which == 1) bad.regionMaxX = 58594;
        if (which == 2) bad.regionMinZ = -58595;
        if (which == 3) bad.regionMaxZ = 58594;
        EXPECT(!validateSearchConfig(bad));
    }
    SearchConfig world = cfg;
    world.regionMinX = world.regionMinZ = -58594;
    world.regionMaxX = world.regionMaxZ = 58593;
    EXPECT(validateSearchConfig(world));
    EXPECT_EQ(regionCount(world), 13733027344LL);

    // Extreme invalid bounds must not overflow regionCount (v0.2 hardening):
    // INT_MIN..INT_MAX in X (2^32 columns) times a single Z region.
    SearchConfig extreme = cfg;
    extreme.regionMinX = std::numeric_limits<int>::min();
    extreme.regionMaxX = std::numeric_limits<int>::max();
    extreme.regionMinZ = 0;
    extreme.regionMaxZ = 0;
    EXPECT(!validateSearchConfig(extreme));
    EXPECT_EQ(regionCount(extreme), 4294967296LL);

    // Threads: 0 means auto; negative values are rejected (v0.2 hardening).
    bad = cfg;
    bad.threads = -1;
    EXPECT(!validateSearchConfig(bad, &reason));
    EXPECT(!reason.empty());
    bad.threads = 0;
    EXPECT(validateSearchConfig(bad));
    bad.threads = 3;
    EXPECT(validateSearchConfig(bad));

    // Threshold range is -64..320 (v0.1/v0.2 fixed default is -40; tests use 320 for sorting).
    bad = cfg;
    bad.lowYThreshold = -65;
    EXPECT(!validateSearchConfig(bad, &reason));
    EXPECT(!reason.empty());
    bad.lowYThreshold = 321;
    EXPECT(!validateSearchConfig(bad));
    bad.lowYThreshold = -64;
    EXPECT(validateSearchConfig(bad));
    bad.lowYThreshold = 320;
    EXPECT(validateSearchConfig(bad));

    // tp command formatting.
    SearchHit hit;
    hit.approxY = -55;
    hit.x = 15008;
    hit.z = -2784;
    EXPECT(tpCommand(hit) == "/tp 15008 -55 -2784");
    SearchHit neg{-5, -12, 34};
    EXPECT(tpCommand(neg) == "/tp -12 -5 34");
    EXPECT(std::string(kAppVersion) == "0.2.0");
}

// ---------------------------------------------------------------------------
// Structure position + biome gate (11 known points)
// ---------------------------------------------------------------------------
void testStructureAndBiome() {
    auto world = makeCubiomesWorldGen(kKnownSeed);
    const StructurePosition p = world->structurePosition(29, -6);
    EXPECT_EQ(p.x, 15008);
    EXPECT_EQ(p.z, -2784);
    EXPECT(world->isViableSwampHut(p.x, p.z));

    // (0,0) is not a swamp biome at the chunk-centre sample height in this seed.
    EXPECT(!world->isViableSwampHut(0, 0));

    int positioned = 0;
    int viable = 0;
    for (const Known& k : kKnown) {
        const int rx = floorDiv(k.x, 512);
        const int rz = floorDiv(k.z, 512);
        const StructurePosition pos = world->structurePosition(rx, rz);
        if (pos.x == k.x && pos.z == k.z) ++positioned;
        if (world->isViableSwampHut(k.x, k.z)) ++viable;
    }
    std::printf("known points: structurePosition ok=%d/11, biome viable=%d/11\n", positioned,
                viable);
    EXPECT_EQ(positioned, 11);
    EXPECT_EQ(viable, 11);

    // The candidate of region (0,0) is not a swamp hut biome; even a permissive
    // threshold must not report it. This checks the biome filter (not just the
    // threshold) in the end-to-end search path.
    const StructurePosition nonSwamp = world->structurePosition(0, 0);
    EXPECT(!world->isViableSwampHut(nonSwamp.x, nonSwamp.z));
    SearchConfig cfg = defaultSearchConfig();
    cfg.seed = kKnownSeed;
    cfg.regionMinX = cfg.regionMaxX = 0;
    cfg.regionMinZ = cfg.regionMaxZ = 0;
    cfg.lowYThreshold = 320;
    cfg.threads = 1;
    const SearchOutcome nonSwampOutcome = runSearch(cfg);
    EXPECT(nonSwampOutcome.error == SearchError::None);
    EXPECT(nonSwampOutcome.progress.completed);
    EXPECT(!nonSwampOutcome.cancelled);
    EXPECT_EQ(nonSwampOutcome.hits.size(), 0);
    std::printf("  non-swamp candidate (%d,%d) in region (0,0) filtered; hits=%zu\n", nonSwamp.x,
                nonSwamp.z, nonSwampOutcome.hits.size());
}

// ---------------------------------------------------------------------------
// Approximate Y regression against the 11 reference points
// ---------------------------------------------------------------------------
void testEstimateKnownPoints() {
    auto world = makeCubiomesWorldGen(kKnownSeed);
    int exact = 0;
    int withinOne = 0;
    int withinTen = 0;
    for (const Known& k : kKnown) {
        const int approx = world->estimateFrameY(k.x, k.z);
        const int diff = approx - k.trueY;
        std::printf("  known (%d,%d): trueY=%d approxFootprint=%d diff=%+d\n", k.x, k.z,
                    k.trueY, approx, diff);
        EXPECT_EQ(approx, k.approxY);
        EXPECT(std::abs(diff) <= 12);
        if (diff == 0) ++exact;
        if (std::abs(diff) <= 1) ++withinOne;
        if (std::abs(diff) <= 10) ++withinTen;
    }
    std::printf("known points: exact=%d/11 within1=%d/11 within10=%d/11\n", exact, withinOne,
                withinTen);
    // Measured v0.1 result: 8 exact, 10 within 1, 11 within 10; point 11 is -9.
    EXPECT_EQ(exact, 8);
    EXPECT_EQ(withinOne, 10);
    EXPECT_EQ(withinTen, 11);
    EXPECT_EQ(world->estimateFrameY(kKnown[10].x, kKnown[10].z) - kKnown[10].trueY, -9);
}

// ---------------------------------------------------------------------------
// End-to-end: each known point is found in its own structure region
// ---------------------------------------------------------------------------
void testKnownRegionsEndToEnd() {
    int matched = 0;
    int excludedNeighbours = 0;
    const auto startAll = std::chrono::steady_clock::now();
    for (const Known& k : kKnown) {
        const int rx = floorDiv(k.x, 512);
        const int rz = floorDiv(k.z, 512);
        SearchConfig cfg = defaultSearchConfig();
        cfg.seed = kKnownSeed;
        cfg.regionMinX = cfg.regionMaxX = rx;
        cfg.regionMinZ = cfg.regionMaxZ = rz;
        cfg.threads = 1;

        const SearchOutcome outcome = runSearch(cfg);
        EXPECT(outcome.error == SearchError::None);
        EXPECT(!outcome.cancelled);
        EXPECT(outcome.progress.completed);
        EXPECT_EQ(outcome.progress.processedRegions, 1);
        EXPECT_EQ(outcome.progress.totalRegions, 1);
        EXPECT_EQ(outcome.progress.hits, 1);
        EXPECT_EQ(outcome.hits.size(), 1);
        if (outcome.hits.size() == 1) {
            const SearchHit& h = outcome.hits[0];
            EXPECT_EQ(h.approxY, k.approxY);
            EXPECT_EQ(h.x, k.x);
            EXPECT_EQ(h.z, k.z);
            EXPECT(tpCommand(h) ==
                   "/tp " + std::to_string(k.x) + " " + std::to_string(k.approxY) + " " +
                       std::to_string(k.z));
            if (h.x == k.x && h.z == k.z && h.approxY == k.approxY) ++matched;
        }
    }
    std::printf("known regions end-to-end: matched=%d/11 elapsed=%.2fs\n", matched,
                elapsedSince(startAll));
    EXPECT_EQ(matched, 11);

    // Immediate neighbours of (29,-6) contain no low-Y hit for this seed.
    for (int which = 0; which < 3; ++which) {
        SearchConfig cfg = defaultSearchConfig();
        cfg.seed = kKnownSeed;
        cfg.threads = 1;
        if (which == 0) {
            cfg.regionMinX = cfg.regionMaxX = 28;
            cfg.regionMinZ = cfg.regionMaxZ = -6;
        } else if (which == 1) {
            cfg.regionMinX = cfg.regionMaxX = 29;
            cfg.regionMinZ = cfg.regionMaxZ = -7;
        } else {
            cfg.regionMinX = cfg.regionMaxX = 30;
            cfg.regionMinZ = cfg.regionMaxZ = -6;
        }
        const SearchOutcome outcome = runSearch(cfg);
        EXPECT(outcome.progress.completed);
        EXPECT_EQ(outcome.hits.size(), 0);
        if (outcome.hits.empty()) ++excludedNeighbours;
    }
    EXPECT_EQ(excludedNeighbours, 3);
}

// ---------------------------------------------------------------------------
// Small range search: known hit + progress callbacks
// ---------------------------------------------------------------------------
void testSearchSmallRange() {
    SearchConfig config = defaultSearchConfig();
    config.seed = kKnownSeed;
    config.regionMinX = -200;
    config.regionMaxX = 200;
    config.regionMinZ = -200;
    config.regionMaxZ = 200;
    config.threads = 0;

    ProgressLog log;
    const auto start = std::chrono::steady_clock::now();
    const SearchOutcome outcome = runSearch(config, nullptr,
                                            [&log](const SearchProgress& p) { log.add(p); });
    const double elapsed = elapsedSince(start);

    std::printf("small search [-200..200]^2: hits=%zu elapsed=%.2fs processed=%lld/%lld\n",
                outcome.hits.size(), elapsed,
                static_cast<long long>(outcome.progress.processedRegions),
                static_cast<long long>(outcome.progress.totalRegions));
    EXPECT(outcome.error == SearchError::None);
    EXPECT(!outcome.cancelled);
    EXPECT(outcome.progress.completed);
    EXPECT(!outcome.progress.cancelled);
    EXPECT_EQ(outcome.progress.processedRegions, 160801LL);
    EXPECT_EQ(outcome.progress.totalRegions, 160801LL);
    EXPECT_EQ(outcome.progress.hits, 1);
    EXPECT_EQ(outcome.hits.size(), 1);
    if (!outcome.hits.empty()) {
        EXPECT_EQ(outcome.hits[0].approxY, -55);
        EXPECT_EQ(outcome.hits[0].x, 15008);
        EXPECT_EQ(outcome.hits[0].z, -2784);
        EXPECT(tpCommand(outcome.hits[0]) == "/tp 15008 -55 -2784");
    }

    // Progress callbacks: never concurrent, monotonic, final snapshot is complete.
    const std::vector<SearchProgress> events = log.snapshot();
    EXPECT(!log.overlapped.load());
    EXPECT(events.size() >= 2);
    for (std::size_t i = 0; i < events.size(); ++i) {
        EXPECT_EQ(events[i].totalRegions, 160801LL);
        EXPECT(events[i].processedRegions >= 0);
        EXPECT(events[i].processedRegions <= events[i].totalRegions);
        EXPECT(events[i].hits >= 0);
        if (i + 1 < events.size()) {
            EXPECT(!events[i].completed);
            EXPECT(!events[i].cancelled);
            EXPECT(events[i].processedRegions <= events[i + 1].processedRegions);
            EXPECT(events[i].hits <= events[i + 1].hits);
        }
    }
    if (!events.empty()) {
        const SearchProgress& last = events.back();
        EXPECT(last.completed);
        EXPECT(!last.cancelled);
        EXPECT_EQ(last.processedRegions, 160801LL);
        EXPECT_EQ(last.hits, 1);
        EXPECT_EQ(last.processedRegions, outcome.progress.processedRegions);
        EXPECT_EQ(last.hits, outcome.progress.hits);
    }
    std::printf("  progress callbacks=%zu (final completed=%d)\n", events.size(),
                events.empty() ? 0 : (events.back().completed ? 1 : 0));
}

// ---------------------------------------------------------------------------
// Thread-count independence + deterministic (approxY, x, z) ordering
// ---------------------------------------------------------------------------
void testThreadConsistencyAndSorting() {
    SearchConfig base = defaultSearchConfig();
    base.seed = kKnownSeed;
    base.regionMinX = base.regionMinZ = -20;
    base.regionMaxX = base.regionMaxZ = 19;
    base.lowYThreshold = 320;  // permissive: captures every swamp candidate in the patch
    const int threadCounts[3] = {1, 4, 12};
    SearchOutcome runs[3];
    double seconds[3] = {0.0, 0.0, 0.0};

    for (int i = 0; i < 3; ++i) {
        SearchConfig cfg = base;
        cfg.threads = threadCounts[i];
        const auto start = std::chrono::steady_clock::now();
        runs[i] = runSearch(cfg);
        seconds[i] = elapsedSince(start);
        EXPECT(runs[i].error == SearchError::None);
        EXPECT(!runs[i].cancelled);
        EXPECT(runs[i].progress.completed);
        EXPECT_EQ(runs[i].progress.processedRegions, 1600LL);
        EXPECT_EQ(runs[i].hits.size(), 33);
        std::printf("threads=%2d: hits=%zu elapsed=%.3fs\n", threadCounts[i], runs[i].hits.size(),
                    seconds[i]);
    }
    EXPECT_EQ(runs[0].hits.size(), 33);

    const auto keyLess = [](const SearchHit& a, const SearchHit& b) {
        if (a.approxY != b.approxY) return a.approxY < b.approxY;
        if (a.x != b.x) return a.x < b.x;
        return a.z < b.z;
    };

    // Same hit set and same order for every thread count.
    for (int t = 1; t < 3; ++t) {
        EXPECT_EQ(runs[t].hits.size(), runs[0].hits.size());
        const std::size_t n = std::min(runs[0].hits.size(), runs[t].hits.size());
        int equalPrefix = 0;
        for (std::size_t i = 0; i < n; ++i) {
            if (runs[t].hits[i].approxY == runs[0].hits[i].approxY &&
                runs[t].hits[i].x == runs[0].hits[i].x &&
                runs[t].hits[i].z == runs[0].hits[i].z) {
                ++equalPrefix;
            } else {
                std::fprintf(stderr, "FAIL thread %d hit[%zu] differs\n", threadCounts[t], i);
                ++g_failures;
                break;
            }
        }
        EXPECT_EQ(equalPrefix, n);
    }

    // Sorted by (approxY, x, z), strictly unique, every hit re-derived independently.
    auto world = makeCubiomesWorldGen(kKnownSeed);
    std::vector<SearchHit> sorted = runs[0].hits;
    std::sort(sorted.begin(), sorted.end(), keyLess);
    int sortedOk = 0;
    int derivedOk = 0;
    int inBounds = 0;
    for (std::size_t i = 0; i < runs[0].hits.size(); ++i) {
        if (runs[0].hits[i].approxY == sorted[i].approxY && runs[0].hits[i].x == sorted[i].x &&
            runs[0].hits[i].z == sorted[i].z) {
            ++sortedOk;
        }
        const SearchHit& h = runs[0].hits[i];
        const int rx = floorDiv(h.x, 512);
        const int rz = floorDiv(h.z, 512);
        const bool within = rx >= base.regionMinX && rx <= base.regionMaxX &&
                            rz >= base.regionMinZ && rz <= base.regionMaxZ;
        if (within) ++inBounds;
        const StructurePosition pos = world->structurePosition(rx, rz);
        if (pos.x == h.x && pos.z == h.z && world->isViableSwampHut(h.x, h.z) &&
            world->estimateFrameY(h.x, h.z) == h.approxY && h.approxY <= base.lowYThreshold) {
            ++derivedOk;
        }
    }
    EXPECT_EQ(sortedOk, 33);
    EXPECT_EQ(inBounds, 33);
    EXPECT_EQ(derivedOk, 33);
    int uniqueOk = 0;
    for (std::size_t i = 1; i < runs[0].hits.size(); ++i) {
        if (keyLess(runs[0].hits[i - 1], runs[0].hits[i])) ++uniqueOk;
    }
    EXPECT_EQ(uniqueOk, 32);
    if (!runs[0].hits.empty()) {
        EXPECT_EQ(runs[0].hits.front().approxY, 54);
        EXPECT_EQ(runs[0].hits.front().x, -5040);
        EXPECT_EQ(runs[0].hits.front().z, 1632);
        EXPECT_EQ(runs[0].hits.back().approxY, 80);
        EXPECT_EQ(runs[0].hits.back().x, 5184);
        EXPECT_EQ(runs[0].hits.back().z, 7296);
    }

    // All candidates that pass the biome gate are reported at threshold 320,
    // and no non-swamp candidate is: count matches the hit set exactly.
    int viableCount = 0;
    for (int rz = base.regionMinZ; rz <= base.regionMaxZ; ++rz) {
        for (int rx = base.regionMinX; rx <= base.regionMaxX; ++rx) {
            const StructurePosition pos = world->structurePosition(rx, rz);
            if (world->isViableSwampHut(pos.x, pos.z)) ++viableCount;
        }
    }
    EXPECT_EQ(viableCount, 33);
    std::printf("patch [-20..19]^2: viable candidates=%d, hits=%zu, ordering/thread consistency ok\n",
                viableCount, runs[0].hits.size());
}

// ---------------------------------------------------------------------------
// Cancellation, SearchJob state machine, restart, invalid-config errors
// ---------------------------------------------------------------------------
void testCancellationAndJob() {
    // A) cancel flag already set before runSearch: nothing processed, cancelled outcome.
    {
        SearchConfig cfg = defaultSearchConfig();
        cfg.seed = kKnownSeed;
        cfg.threads = 12;
        std::atomic<bool> cancel{true};
        ProgressLog log;
        const SearchOutcome out =
            runSearch(cfg, &cancel, [&log](const SearchProgress& p) { log.add(p); });
        EXPECT(out.error == SearchError::None);
        EXPECT(out.cancelled);
        EXPECT(out.progress.cancelled);
        EXPECT(!out.progress.completed);
        EXPECT_EQ(out.progress.processedRegions, 0);
        EXPECT_EQ(out.progress.totalRegions, 1048576LL);
        EXPECT(out.hits.empty());
        const std::vector<SearchProgress> events = log.snapshot();
        EXPECT(!events.empty());
        if (!events.empty()) {
            EXPECT(events.back().cancelled);
            EXPECT(!events.back().completed);
            EXPECT_EQ(events.back().processedRegions, 0);
            EXPECT_EQ(events.back().totalRegions, 1048576LL);
        }
        std::printf("cancel-before-start: cancelled=%d processed=%lld\n", out.cancelled ? 1 : 0,
                    static_cast<long long>(out.progress.processedRegions));
    }

    // B) SearchJob state, mid-run cancellation, takeOutcome() semantics.
    SearchConfig big = defaultSearchConfig();
    big.seed = 0;
    big.regionMinX = -1024;
    big.regionMaxX = 1023;
    big.regionMinZ = -1024;
    big.regionMaxZ = 1023;
    big.threads = 2;

    SearchJob job;
    EXPECT(!job.isRunning());
    EXPECT(!job.isFinished());
    {
        const SearchOutcome pristine = job.takeOutcome();
        EXPECT(pristine.hits.empty());
        EXPECT(!pristine.progress.completed);
        EXPECT_EQ(pristine.progress.totalRegions, 0);
    }
    EXPECT(job.start(big));
    EXPECT(job.isRunning());
    EXPECT(!job.isFinished());
    EXPECT(!job.start(big));  // a second start while running must be refused

    bool sawProgress = false;
    const auto waitStart = std::chrono::steady_clock::now();
    while (!sawProgress && elapsedSince(waitStart) < 4.0) {
        const SearchProgress p = job.progress();
        if (p.processedRegions > 0) {
            sawProgress = true;
            EXPECT_EQ(p.totalRegions, 4194304LL);
            EXPECT(p.processedRegions <= p.totalRegions);
            EXPECT(!p.completed);
            EXPECT(!p.cancelled);
            EXPECT(p.hits >= 0);
        } else {
            std::this_thread::sleep_for(std::chrono::milliseconds(5));
        }
    }
    EXPECT(sawProgress);
    EXPECT(job.isRunning());

    const auto cancelStart = std::chrono::steady_clock::now();
    job.requestCancel();
    job.wait();
    const double cancelSeconds = elapsedSince(cancelStart);
    std::printf("cancel mid-run: progress=%lld/%lld, cancel->wait %.3fs\n",
                static_cast<long long>(job.progress().processedRegions),
                static_cast<long long>(job.progress().totalRegions), cancelSeconds);
    EXPECT(cancelSeconds < 5.0);
    EXPECT(job.isFinished());
    EXPECT(!job.isRunning());

    SearchOutcome outcome = job.takeOutcome();
    printOutcome("cancelled outcome", outcome);
    EXPECT(outcome.error == SearchError::None);
    EXPECT(outcome.cancelled);
    EXPECT(outcome.progress.cancelled);
    EXPECT(!outcome.progress.completed);
    EXPECT(outcome.progress.processedRegions < outcome.progress.totalRegions);
    EXPECT_EQ(outcome.progress.hits, static_cast<int>(outcome.hits.size()));

    // takeOutcome() moves the result out; a second call yields a default outcome.
    {
        const SearchOutcome second = job.takeOutcome();
        EXPECT(second.hits.empty());
        EXPECT(!second.progress.completed);
        EXPECT_EQ(second.progress.totalRegions, 0);
    }
    // progress() keeps the final snapshot after the outcome has been taken.
    {
        const SearchProgress after = job.progress();
        EXPECT(after.cancelled);
        EXPECT_EQ(after.processedRegions, outcome.progress.processedRegions);
        EXPECT_EQ(after.totalRegions, 4194304LL);
    }

    // C) restart the same SearchJob after cancellation: no stale hits leak through.
    SearchConfig small = defaultSearchConfig();
    small.seed = kKnownSeed;
    small.regionMinX = small.regionMaxX = 29;
    small.regionMinZ = small.regionMaxZ = -6;
    small.threads = 1;
    EXPECT(job.start(small));
    job.wait();
    EXPECT(job.isFinished());
    EXPECT(!job.isRunning());
    outcome = job.takeOutcome();
    EXPECT(outcome.error == SearchError::None);
    EXPECT(!outcome.cancelled);
    EXPECT(outcome.progress.completed);
    EXPECT_EQ(outcome.progress.processedRegions, 1);
    EXPECT_EQ(outcome.progress.totalRegions, 1);
    EXPECT_EQ(outcome.hits.size(), 1);
    if (outcome.hits.size() == 1) {
        EXPECT_EQ(outcome.hits[0].approxY, -55);
        EXPECT_EQ(outcome.hits[0].x, 15008);
        EXPECT_EQ(outcome.hits[0].z, -2784);
        EXPECT(tpCommand(outcome.hits[0]) == "/tp 15008 -55 -2784");
    }

    // D) invalid configuration through runSearch and SearchJob: error, not a crash.
    {
        SearchConfig invalid = defaultSearchConfig();
        invalid.regionMinX = 5;
        invalid.regionMaxX = 4;
        const SearchOutcome direct = runSearch(invalid);
        EXPECT(direct.error == SearchError::InternalError);
        EXPECT(direct.hits.empty());
        EXPECT(!direct.progress.completed);
        EXPECT(!direct.cancelled);

        SearchConfig badY = defaultSearchConfig();
        badY.lowYThreshold = 321;
        const SearchOutcome directY = runSearch(badY);
        EXPECT(directY.error == SearchError::InternalError);
        EXPECT(directY.hits.empty());

        SearchJob errorJob;
        EXPECT(errorJob.start(invalid));
        errorJob.wait();
        EXPECT(errorJob.isFinished());
        const SearchOutcome fromJob = errorJob.takeOutcome();
        EXPECT(fromJob.error == SearchError::InternalError);
        EXPECT(!fromJob.progress.completed);
        EXPECT(!fromJob.cancelled);
        EXPECT(fromJob.hits.empty());
        std::printf("invalid config: error=%d, hits=%zu, completed=%d\n",
                    static_cast<int>(fromJob.error), fromJob.hits.size(),
                    fromJob.progress.completed ? 1 : 0);
    }

    // E) destructor of a running SearchJob cancels and joins promptly.
    {
        const auto destructStart = std::chrono::steady_clock::now();
        {
            SearchJob scoped;
            SearchConfig c = big;
            c.seed = 7;
            EXPECT(scoped.start(c));
            std::this_thread::sleep_for(std::chrono::milliseconds(30));
        }
        const double destructSeconds = elapsedSince(destructStart);
        std::printf("SearchJob destructor while running: %.3fs\n", destructSeconds);
        EXPECT(destructSeconds < 5.0);
    }
}

}  // namespace

int main(int argc, char** argv) {
    if (argc > 1 && std::strcmp(argv[1], "--benchmark") == 0) {
        SearchConfig config = defaultSearchConfig();
        config.seed = kKnownSeed;
        int radius = 512;
        bool haveRect = false;
        int repeat = 1;
        bool dump = false;
        for (int i = 2; i < argc; ++i) {
            const char* opt = argv[i];
            auto value = [&]() -> const char* { return i + 1 < argc ? argv[++i] : ""; };
            if (std::strcmp(opt, "--radius") == 0) {
                radius = std::atoi(value());
                haveRect = false;
            } else if (std::strcmp(opt, "--threads") == 0) {
                config.threads = std::atoi(value());
            } else if (std::strcmp(opt, "--seed") == 0) {
                if (!parseSeed(value(), config.seed)) {
                    std::fprintf(stderr, "invalid --seed\n");
                    return 2;
                }
            } else if (std::strcmp(opt, "--threshold") == 0) {
                config.lowYThreshold = std::atoi(value());
            } else if (std::strcmp(opt, "--min-x") == 0) {
                config.regionMinX = std::atoi(value());
                haveRect = true;
            } else if (std::strcmp(opt, "--max-x") == 0) {
                config.regionMaxX = std::atoi(value());
                haveRect = true;
            } else if (std::strcmp(opt, "--min-z") == 0) {
                config.regionMinZ = std::atoi(value());
                haveRect = true;
            } else if (std::strcmp(opt, "--max-z") == 0) {
                config.regionMaxZ = std::atoi(value());
                haveRect = true;
            } else if (std::strcmp(opt, "--repeat") == 0) {
                repeat = std::atoi(value());
            } else if (std::strcmp(opt, "--dump") == 0) {
                dump = true;
            } else {
                std::fprintf(stderr, "unknown benchmark option: %s\n", opt);
                return 2;
            }
        }
        if (repeat < 1) repeat = 1;
        if (!haveRect) {
            config.regionMinX = -radius;
            config.regionMaxX = radius - 1;
            config.regionMinZ = -radius;
            config.regionMaxZ = radius - 1;
        }
        double best = 1e30;
        std::vector<double> times;
        int lastHits = -1;
        SearchOutcome outcome;
        for (int r = 0; r < repeat; ++r) {
            const auto start = std::chrono::steady_clock::now();
            outcome = runSearch(config);
            const double elapsed = elapsedSince(start);
            times.push_back(elapsed);
            if (elapsed < best) best = elapsed;
            std::printf(
                "benchmark: seed=%lld regions=%lld threads=%d threshold=%d elapsed=%.3fs "
                "throughput=%.2fMregions/s hits=%zu error=%d cancelled=%d completed=%d "
                "processed=%lld\n",
                static_cast<long long>(config.seed),
                static_cast<long long>(outcome.progress.totalRegions), config.threads,
                config.lowYThreshold, elapsed,
                elapsed > 0.0 ? static_cast<double>(outcome.progress.totalRegions) / elapsed / 1e6
                              : 0.0,
                outcome.hits.size(), static_cast<int>(outcome.error), outcome.cancelled ? 1 : 0,
                outcome.progress.completed ? 1 : 0,
                static_cast<long long>(outcome.progress.processedRegions));
            if (lastHits >= 0 && lastHits != static_cast<int>(outcome.hits.size())) {
                std::fprintf(stderr, "ERROR: hit count changed between runs\n");
                return 1;
            }
            lastHits = static_cast<int>(outcome.hits.size());
        }
        std::sort(times.begin(), times.end());
        if (repeat > 1) {
            std::printf("benchmark summary: runs=%d best=%.3fs median=%.3fs\n", repeat, best,
                        times[times.size() / 2]);
        }
        if (dump) {
            for (const SearchHit& h : outcome.hits) {
                std::printf("hit %d %d %d\n", h.approxY, h.x, h.z);
            }
        } else {
            for (const SearchHit& h : outcome.hits) {
                std::printf("  approxY=%d x=%d z=%d tp=%s\n", h.approxY, h.x, h.z,
                            tpCommand(h).c_str());
            }
        }
        return outcome.error == SearchError::None && outcome.progress.completed ? 0 : 1;
    }

    std::printf("WitchFinder %s core regression tests\n", kAppVersion);
    testSeedParsingAndConfig();
    testStructureAndBiome();
    testEstimateKnownPoints();
    testKnownRegionsEndToEnd();
    testSearchSmallRange();
    testThreadConsistencyAndSorting();
    testCancellationAndJob();

    if (g_failures == 0) {
        std::printf("ALL TESTS PASSED (%d checks)\n", g_checks);
        return 0;
    }
    std::fprintf(stderr, "%d test assertion(s) failed (%d checks)\n", g_failures, g_checks);
    return 1;
}
