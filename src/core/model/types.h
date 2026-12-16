#pragma once

#include <cstdint>
#include <string>
#include <vector>

namespace lywh {

constexpr const char* kAppVersion = "0.1.0";

/// v0.1 search configuration. The UI only exposes the seed; the other fields are
/// fixed defaults and exist so tests/future milestones can narrow or widen a run.
struct SearchConfig {
    std::int64_t seed = 0;
    int regionMinX = -512;
    int regionMaxX = 511;
    int regionMinZ = -512;
    int regionMaxZ = 511;
    int lowYThreshold = -40;
    int threads = 0;  ///< 0 => hardware concurrency
};

struct SearchHit {
    int approxY = 0;  ///< approximate footprint average height (v0.1)
    int x = 0;
    int z = 0;
};

struct SearchProgress {
    std::int64_t processedRegions = 0;
    std::int64_t totalRegions = 0;
    int hits = 0;
    bool completed = false;
    bool cancelled = false;
};

enum class SearchError {
    None = 0,
    InitializationFailed = 1,
    InternalError = 2,
};

struct SearchOutcome {
    SearchConfig config;
    std::vector<SearchHit> hits;
    SearchProgress progress;
    SearchError error = SearchError::None;
    bool cancelled = false;
    double elapsedSeconds = 0.0;
};

SearchConfig defaultSearchConfig();
std::int64_t regionCount(const SearchConfig& config);
bool validateSearchConfig(const SearchConfig& config, std::string* reason = nullptr);
std::string tpCommand(const SearchHit& hit);
bool parseSeed(const std::string& text, std::int64_t& out);

}  // namespace lywh
