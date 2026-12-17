#pragma once

#include <memory>

#include "core/model/types.h"

namespace witchfinder {

/// Background search task owned by the application layer (no Qt dependency).
/// The UI polls progress()/isFinished() from its own timer and calls
/// takeOutcome() once the job is finished. Callbacks never cross into UI code.
class SearchJob {
public:
    SearchJob();
    ~SearchJob();

    SearchJob(const SearchJob&) = delete;
    SearchJob& operator=(const SearchJob&) = delete;

    /// Starts a search. Returns false if a search is already running or if the
    /// worker thread could not be started.
    bool start(const SearchConfig& config);

    /// Requests cancellation; workers stop at the next region boundary.
    void requestCancel();

    /// Joins the worker thread (does not request a cancel by itself).
    void wait();

    bool isRunning() const;
    bool isFinished() const;
    SearchProgress progress() const;

    /// Moves out the finished outcome. Returns a default outcome if not finished.
    SearchOutcome takeOutcome();

private:
    struct Impl;
    std::unique_ptr<Impl> impl_;
};

}  // namespace witchfinder
