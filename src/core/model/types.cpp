#include "core/model/types.h"

#include <charconv>
#include <limits>

namespace witchfinder {

namespace {

constexpr int kWorldMinRegion = -58594;
constexpr int kWorldMaxRegion = 58593;

}  // namespace

SearchConfig defaultSearchConfig() {
    return SearchConfig{};
}

std::int64_t regionCount(const SearchConfig& config) {
    if (config.regionMaxX < config.regionMinX || config.regionMaxZ < config.regionMinZ) {
        return 0;
    }
    // Cast before subtracting so even extreme invalid inputs cannot overflow int.
    return (static_cast<std::int64_t>(config.regionMaxX) - config.regionMinX + 1) *
           (static_cast<std::int64_t>(config.regionMaxZ) - config.regionMinZ + 1);
}

bool validateSearchConfig(const SearchConfig& config, std::string* reason) {
    auto fail = [&](const char* message) {
        if (reason) *reason = message;
        return false;
    };
    if (config.regionMinX > config.regionMaxX || config.regionMinZ > config.regionMaxZ) {
        return fail("region min must not exceed max");
    }
    if (config.regionMinX < kWorldMinRegion || config.regionMaxX > kWorldMaxRegion ||
        config.regionMinZ < kWorldMinRegion || config.regionMaxZ > kWorldMaxRegion) {
        return fail("region bounds outside world border");
    }
    if (config.lowYThreshold < -64 || config.lowYThreshold > 320) {
        return fail("lowYThreshold out of range");
    }
    if (config.threads < 0) {
        return fail("threads must be >= 0 (0 means auto)");
    }
    return true;
}

std::string tpCommand(const SearchHit& hit) {
    return "/tp " + std::to_string(hit.x) + " " + std::to_string(hit.approxY) + " " +
           std::to_string(hit.z);
}

bool parseSeed(const std::string& text, std::int64_t& out) {
    auto isSpace = [](unsigned char c) {
        return c == ' ' || c == '\t' || c == '\r' || c == '\n' || c == '\v' || c == '\f';
    };
    const char* first = text.data();
    const char* last = first + text.size();
    while (first < last && isSpace(static_cast<unsigned char>(*first))) ++first;
    while (last > first && isSpace(static_cast<unsigned char>(*(last - 1)))) --last;
    if (first == last) return false;
    if (*first == '+') ++first;
    if (first == last) return false;
    std::int64_t value = 0;
    auto result = std::from_chars(first, last, value, 10);
    if (result.ec != std::errc() || result.ptr != last) return false;
    out = value;
    return true;
}

}  // namespace witchfinder
