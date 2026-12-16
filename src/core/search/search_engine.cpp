#include "core/search/search_engine.h"

#include <algorithm>
#include <chrono>
#include <cstdint>
#include <exception>
#include <mutex>
#include <thread>
#include <vector>

#include "core/worldgen/world_gen_adapter.h"

namespace lywh {
namespace {

constexpr int kProgressIntervalMs = 100;

int resolvedThreadCount(const SearchConfig& config, int rows) {
    unsigned hw = std::thread::hardware_concurrency();
    int count = static_cast<int>(hw > 0 ? hw : 1u);
    if (config.threads > 0) count = std::min(count, config.threads);
    count = std::max(1, std::min(count, rows));
    return count;
}

SearchProgress snapshotProgress(const SearchConfig& config,
                                const std::atomic<std::int64_t>& processed,
                                const std::atomic<int>& hits) {
    SearchProgress progress;
    progress.totalRegions = regionCount(config);
    progress.processedRegions = processed.load(std::memory_order_relaxed);
    progress.hits = hits.load(std::memory_order_relaxed);
    progress.completed = false;
    progress.cancelled = false;
    return progress;
}

}  // namespace

SearchOutcome runSearch(const SearchConfig& config,
                        const std::atomic<bool>* cancelRequested,
                        const SearchProgressCallback& onProgress) {
    const auto startTime = std::chrono::steady_clock::now();
    SearchOutcome outcome;
    outcome.config = config;

    std::string invalidReason;
    if (!validateSearchConfig(config, &invalidReason)) {
        outcome.error = SearchError::InternalError;
        outcome.progress.totalRegions = regionCount(config);
        outcome.elapsedSeconds = 0.0;
        return outcome;
    }

    const std::int64_t totalRegions = regionCount(config);
    const int minX = config.regionMinX;
    const int maxX = config.regionMaxX;
    const int minZ = config.regionMinZ;
    const int maxZ = config.regionMaxZ;
    const int rows = maxZ - minZ + 1;
    const int threadCount = resolvedThreadCount(config, rows);

    std::atomic<int> nextRow{minZ};
    std::atomic<std::int64_t> processed{0};
    std::atomic<int> hitCount{0};
    std::atomic<int> activeWorkers{threadCount};
    std::atomic<bool> cancelSeen{false};
    std::atomic<bool> workerFailed{false};
    std::mutex resultsMutex;
    std::vector<SearchHit> results;

    auto isCancelled = [&]() {
        return cancelRequested != nullptr && cancelRequested->load(std::memory_order_relaxed);
    };

    auto worker = [&]() {
        try {
            // Each worker owns its adapter: no worldgen state is shared between threads.
            auto adapter = makeCubiomesWorldGen(config.seed);
            for (;;) {
                if (isCancelled()) {
                    cancelSeen.store(true, std::memory_order_relaxed);
                    break;
                }
                const int rz = nextRow.fetch_add(1, std::memory_order_relaxed);
                if (rz > maxZ) break;

                for (int rx = minX; rx <= maxX; ++rx) {
                    if (isCancelled()) {
                        cancelSeen.store(true, std::memory_order_relaxed);
                        break;
                    }
                    const StructurePosition pos = adapter->structurePosition(rx, rz);
                    if (!adapter->isViableSwampHut(pos.x, pos.z)) {
                        processed.fetch_add(1, std::memory_order_relaxed);
                        continue;
                    }
                    const int approxY = adapter->estimateFrameY(pos.x, pos.z);
                    if (approxY <= config.lowYThreshold) {
                        {
                            std::lock_guard<std::mutex> lock(resultsMutex);
                            results.push_back(SearchHit{approxY, pos.x, pos.z});
                        }
                        hitCount.fetch_add(1, std::memory_order_relaxed);
                    }
                    processed.fetch_add(1, std::memory_order_relaxed);
                }
                if (cancelSeen.load(std::memory_order_relaxed)) break;
            }
        } catch (...) {
            workerFailed.store(true, std::memory_order_relaxed);
            cancelSeen.store(true, std::memory_order_relaxed);
        }
        activeWorkers.fetch_sub(1, std::memory_order_release);
    };

    std::vector<std::thread> threads;
    threads.reserve(static_cast<std::size_t>(threadCount));
    for (int i = 0; i < threadCount; ++i) {
        threads.emplace_back(worker);
    }

    // Coordinator loop: report throttled progress until all workers finish.
    while (activeWorkers.load(std::memory_order_acquire) > 0) {
        std::this_thread::sleep_for(std::chrono::milliseconds(kProgressIntervalMs));
        if (onProgress) {
            onProgress(snapshotProgress(config, processed, hitCount));
        }
    }
    for (auto& t : threads) {
        if (t.joinable()) t.join();
    }

    std::sort(results.begin(), results.end(), [](const SearchHit& a, const SearchHit& b) {
        if (a.approxY != b.approxY) return a.approxY < b.approxY;
        if (a.x != b.x) return a.x < b.x;
        return a.z < b.z;
    });

    const bool failed = workerFailed.load(std::memory_order_relaxed);
    const bool cancelled = cancelSeen.load(std::memory_order_relaxed);
    const std::int64_t finalProcessed = processed.load(std::memory_order_relaxed);

    outcome.hits = std::move(results);
    outcome.error = failed ? SearchError::InternalError : SearchError::None;
    outcome.cancelled = cancelled && !failed;
    outcome.progress.totalRegions = totalRegions;
    outcome.progress.processedRegions = finalProcessed;
    outcome.progress.hits = static_cast<int>(outcome.hits.size());
    outcome.progress.completed = !failed && !outcome.cancelled && finalProcessed >= totalRegions;
    outcome.progress.cancelled = outcome.cancelled;
    outcome.elapsedSeconds =
        std::chrono::duration<double>(std::chrono::steady_clock::now() - startTime).count();

    if (onProgress) {
        onProgress(outcome.progress);
    }
    return outcome;
}

}  // namespace lywh
