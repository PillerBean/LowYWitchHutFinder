#pragma once

#include <atomic>
#include <functional>

#include "core/model/types.h"

namespace witchfinder {

using SearchProgressCallback = std::function<void(const SearchProgress&)>;

/// Synchronous search entry point. Enumerates all structure regions in the
/// configured bounds, calls the WorldGenAdapter and returns results sorted by
/// (approxY, x, z). The optional cancel flag is polled between regions; the
/// optional progress callback is invoked from a coordinator thread roughly
/// every 100 ms (never concurrently with itself).
SearchOutcome runSearch(const SearchConfig& config,
                        const std::atomic<bool>* cancelRequested = nullptr,
                        const SearchProgressCallback& onProgress = {});

}  // namespace witchfinder
