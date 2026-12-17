#pragma once

#include <cstdint>
#include <string>
#include <vector>

namespace witchfinder {

constexpr const char* kAppVersion = "0.2.0";

/// Search configuration. The v0.2 UI exposes the seed and platform toggle; the
/// other fields are fixed for now and exist so later milestones can narrow a run.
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

}  // namespace witchfinder
