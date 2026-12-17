#include "app/search_job.h"

#include <atomic>
#include <mutex>
#include <thread>
#include <utility>

#include "core/search/search_engine.h"

namespace witchfinder {

struct SearchJob::Impl {
    std::mutex lifecycle;
    std::mutex stateMutex;
    std::thread worker;
    std::atomic<bool> running{false};
    std::atomic<bool> finished{false};
    std::atomic<bool> cancelRequested{false};
    SearchProgress progress;
    SearchOutcome outcome;

    ~Impl() {
        cancelRequested.store(true, std::memory_order_relaxed);
        if (worker.joinable()) worker.join();
    }
};

SearchJob::SearchJob() : impl_(std::make_unique<Impl>()) {}

SearchJob::~SearchJob() = default;

bool SearchJob::start(const SearchConfig& config) {
    std::lock_guard<std::mutex> life(impl_->lifecycle);
    if (impl_->running.load(std::memory_order_acquire)) return false;
    if (impl_->worker.joinable()) impl_->worker.join();

    impl_->cancelRequested.store(false, std::memory_order_relaxed);
    impl_->finished.store(false, std::memory_order_relaxed);
    {
        std::lock_guard<std::mutex> lock(impl_->stateMutex);
        impl_->progress = SearchProgress{};
        impl_->outcome = SearchOutcome{};
    }
    impl_->running.store(true, std::memory_order_release);

    Impl* impl = impl_.get();
    try {
        impl->worker = std::thread([impl, config]() {
            SearchOutcome result = runSearch(
                config, &impl->cancelRequested,
                [impl](const SearchProgress& p) {
                    std::lock_guard<std::mutex> lock(impl->stateMutex);
                    impl->progress = p;
                });
            {
                std::lock_guard<std::mutex> lock(impl->stateMutex);
                impl->outcome = std::move(result);
                impl->progress = impl->outcome.progress;
            }
            impl->running.store(false, std::memory_order_release);
            impl->finished.store(true, std::memory_order_release);
        });
    } catch (...) {
        impl_->running.store(false, std::memory_order_release);
        impl_->finished.store(true, std::memory_order_release);
        return false;
    }
    return true;
}

void SearchJob::requestCancel() {
    impl_->cancelRequested.store(true, std::memory_order_relaxed);
}

void SearchJob::wait() {
    if (impl_->worker.joinable()) impl_->worker.join();
}

bool SearchJob::isRunning() const {
    return impl_->running.load(std::memory_order_acquire);
}

bool SearchJob::isFinished() const {
    return impl_->finished.load(std::memory_order_acquire);
}

SearchProgress SearchJob::progress() const {
    std::lock_guard<std::mutex> lock(impl_->stateMutex);
    return impl_->progress;
}

SearchOutcome SearchJob::takeOutcome() {
    std::lock_guard<std::mutex> lock(impl_->stateMutex);
    SearchOutcome result = std::move(impl_->outcome);
    impl_->outcome = SearchOutcome{};
    return result;
}

}  // namespace witchfinder
