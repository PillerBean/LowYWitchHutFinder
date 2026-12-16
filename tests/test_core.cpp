// v0.1 core regression tests (no Qt).
#include "core/model/types.h"
#include "core/search/search_engine.h"
#include "core/worldgen/world_gen_adapter.h"
#include "app/search_job.h"

#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <string>
#include <thread>
#include <vector>

using namespace lywh;

namespace {

int g_failures = 0;

void expect(bool condition, const char* expression, const char* file, int line) {
    if (!condition) {
        std::fprintf(stderr, "FAIL %s:%d: %s\n", file, line, expression);
        ++g_failures;
    }
}

#define EXPECT(cond) expect((cond), #cond, __FILE__, __LINE__)

struct Known {
    int x, z, trueY, dir;
};

const Known kKnown[] = {
    {-18740992, -18206128, -54, 1}, {15008, -2784, -54, 1},
    {7652592, -26905808, -43, 3},   {-12547840, 13669712, -43, 0},
    {8248000, 17264960, -44, 2},    {12008512, -681920, -47, 1},
    {-27133216, 20324032, -46, 2},  {29190240, -12559360, -53, 2},
    {14535024, -18059072, -47, 2},  {-13654720, -21911344, -53, 3},
    {-18756416, 6244480, -43, 3},
};

constexpr std::int64_t kKnownSeed = -143551518615525778LL;

void testStructureAndBiome() {
    auto world = makeCubiomesWorldGen(kKnownSeed);
    const StructurePosition p = world->structurePosition(29, -6);
    EXPECT(p.x == 15008);
    EXPECT(p.z == -2784);
    EXPECT(world->isViableSwampHut(p.x, p.z));

    // (0,0) is not a swamp biome at the chunk-centre sample height in this seed.
    EXPECT(!world->isViableSwampHut(0, 0));
}

void testEstimateKnownPoints() {
    auto world = makeCubiomesWorldGen(kKnownSeed);
    int exact = 0;
    int withinOne = 0;
    int withinTen = 0;
    for (const Known& k : kKnown) {
        const int approx = world->estimateFrameY(k.x, k.z);
        const int diff = approx - k.trueY;
        std::printf("  known (%d,%d): trueY=%d approx9x9=%d diff=%+d\n", k.x, k.z, k.trueY,
                    approx, diff);
        EXPECT(std::abs(diff) <= 12);
        if (diff == 0) ++exact;
        if (std::abs(diff) <= 1) ++withinOne;
        if (std::abs(diff) <= 10) ++withinTen;
    }
    std::printf("known points: exact=%d/11 within1=%d/11 within10=%d/11\n", exact, withinOne,
                withinTen);
    EXPECT(exact >= 5);
    EXPECT(withinOne >= 8);
    EXPECT(withinTen == 11);
}

void testSearchSmallRange() {
    SearchConfig config = defaultSearchConfig();
    config.seed = kKnownSeed;
    config.regionMinX = -200;
    config.regionMaxX = 200;
    config.regionMinZ = -200;
    config.regionMaxZ = 200;
    config.threads = 0;

    const auto start = std::chrono::steady_clock::now();
    const SearchOutcome outcome = runSearch(config);
    const double elapsed =
        std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count();

    std::printf("small search [-200..200]^2: hits=%zu elapsed=%.2fs processed=%lld/%lld\n",
                outcome.hits.size(), elapsed,
                static_cast<long long>(outcome.progress.processedRegions),
                static_cast<long long>(outcome.progress.totalRegions));
    EXPECT(outcome.error == SearchError::None);
    EXPECT(!outcome.cancelled);
    EXPECT(outcome.progress.completed);
    EXPECT(outcome.hits.size() == 1);
    if (!outcome.hits.empty()) {
        EXPECT(outcome.hits[0].approxY == -55);
        EXPECT(outcome.hits[0].x == 15008);
        EXPECT(outcome.hits[0].z == -2784);
        EXPECT(tpCommand(outcome.hits[0]) == "/tp 15008 -55 -2784");
    }
}

void testSeedParsingAndConfig() {
    std::int64_t seed = 0;
    EXPECT(parseSeed("-143551518615525778", seed));
    EXPECT(seed == -143551518615525778LL);
    EXPECT(parseSeed(" 123 ", seed) && seed == 123);
    EXPECT(!parseSeed("", seed));
    EXPECT(!parseSeed("12x", seed));
    EXPECT(!parseSeed("  ", seed));
    EXPECT(parseSeed("-9223372036854775808", seed));
    EXPECT(parseSeed("9223372036854775807", seed));
    EXPECT(!parseSeed("9223372036854775808", seed));

    SearchConfig cfg = defaultSearchConfig();
    EXPECT(validateSearchConfig(cfg));
    EXPECT(regionCount(cfg) == 1048576LL);
    cfg.regionMinX = 5;
    cfg.regionMaxX = 4;
    EXPECT(!validateSearchConfig(cfg));
}

void testCancellationAndJob() {
    SearchConfig config = defaultSearchConfig();
    config.regionMinX = -1024;
    config.regionMaxX = 1023;
    config.regionMinZ = -1024;
    config.regionMaxZ = 1023;
    config.threads = 2;

    SearchJob job;
    SearchConfig cancelConfig = config;
    cancelConfig.seed = 0;
    EXPECT(job.start(cancelConfig));
    EXPECT(job.isRunning());
    std::this_thread::sleep_for(std::chrono::milliseconds(150));
    job.requestCancel();
    job.wait();
    EXPECT(job.isFinished());
    SearchOutcome outcome = job.takeOutcome();
    EXPECT(outcome.cancelled);
    EXPECT(!outcome.progress.completed);
    EXPECT(outcome.error == SearchError::None);

    // A second job can start after the first finishes.
    SearchConfig small = defaultSearchConfig();
    small.seed = kKnownSeed;
    small.regionMinX = 29;
    small.regionMaxX = 29;
    small.regionMinZ = -6;
    small.regionMaxZ = -6;
    EXPECT(job.start(small));
    job.wait();
    EXPECT(job.isFinished());
    outcome = job.takeOutcome();
    EXPECT(!outcome.cancelled);
    EXPECT(outcome.progress.completed);
    EXPECT(outcome.hits.size() == 1);
}

}  // namespace

int main(int argc, char** argv) {
    if (argc > 1 && std::strcmp(argv[1], "--benchmark") == 0) {
        SearchConfig config = defaultSearchConfig();
        config.seed = kKnownSeed;
        if (argc > 2) {
            const int radius = std::atoi(argv[2]);
            config.regionMinX = -radius;
            config.regionMaxX = radius - 1;
            config.regionMinZ = -radius;
            config.regionMaxZ = radius - 1;
        }
        if (argc > 3) config.threads = std::atoi(argv[3]);
        const auto start = std::chrono::steady_clock::now();
        const SearchOutcome outcome = runSearch(config);
        const double elapsed =
            std::chrono::duration<double>(std::chrono::steady_clock::now() - start).count();
        std::printf("benchmark: seed=%lld regions=%lld threads=%d elapsed=%.2fs hits=%zu\n",
                    static_cast<long long>(config.seed),
                    static_cast<long long>(outcome.progress.totalRegions), config.threads, elapsed,
                    outcome.hits.size());
        for (const SearchHit& h : outcome.hits) {
            std::printf("  approxY=%d x=%d z=%d tp=%s\n", h.approxY, h.x, h.z,
                        tpCommand(h).c_str());
        }
        return outcome.error == SearchError::None ? 0 : 1;
    }
    testSeedParsingAndConfig();
    testStructureAndBiome();
    testEstimateKnownPoints();
    testSearchSmallRange();
    testCancellationAndJob();

    if (g_failures == 0) {
        std::printf("ALL TESTS PASSED\n");
        return 0;
    }
    std::fprintf(stderr, "%d test assertion(s) failed\n", g_failures);
    return 1;
}
