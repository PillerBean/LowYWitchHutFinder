#pragma once

#include <cstdint>

namespace witchfinder {

struct ResourceUsage {
    double cpuPercent = -1.0;  // -1 = unavailable
    double gpuPercent = -1.0;  // -1 = no GPU counter / driver does not expose it
    double ramPercent = -1.0;
    double ramUsedMB = 0.0;
    double ramTotalMB = 0.0;
};

/// Lightweight Windows system/process resource sampler (CPU = whole system,
/// GPU = aggregate GPU Engine counters, RAM = physical memory usage). Adapted
/// from SlimeFinder's SystemMetrics for the WitchFinder sidebar panel.
/// Non-Windows platforms report unavailable values. All sampling must happen
/// on the same thread.
class ResourceMonitor {
public:
    ResourceMonitor();
    ~ResourceMonitor();
    ResourceMonitor(const ResourceMonitor&) = delete;
    ResourceMonitor& operator=(const ResourceMonitor&) = delete;

    ResourceUsage sample();

private:
    std::uint64_t prevIdle_ = 0;
    std::uint64_t prevKernel_ = 0;
    std::uint64_t prevUser_ = 0;
    bool cpuValid_ = false;
    bool gpuValid_ = false;
    void* gpuQuery_ = nullptr;
    void* gpuCounter_ = nullptr;
};

}  // namespace witchfinder
