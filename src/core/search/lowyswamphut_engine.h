#pragma once

#include <atomic>

#include "core/model/types.h"
#include "core/search/search_engine.h"

namespace witchfinder {

/// True when the vendored MIT LowYSwampHutFinderBase 2.0.3 exact engine serves
/// this Java version group.  Mapping (WitchFinder versionId -> upstream branch):
///
///   0 (26.3), 1 (26.2)             -> V26_2_26_3    (pre_26_2=0, mc_1_18_2=0)
///   2 (1.21.6-26.1.2), 3 (1.21.5)  -> V1_19_TO_26_1 (pre_26_2=1, mc_1_18_2=0)
///   4 (1.21.4), 5 (1.21-1.21.3), 6 (26.4), and every Bedrock id -> false
///
/// Caveat: upstream 2.0.3 has no dedicated 26.3 branch.  Its V26_2_26_3 branch
/// is built on the 26.2-26.3 parameter tree (`biome_tree_262.h`), so 26.3
/// reuses that tree and is best treated as an approximation for 26.3.  26.4
/// (ice caves + distance fix) is not modelled by upstream 2.0.3 and therefore
/// keeps the cubiomes approximation, as do 1.21.4 and 1.21-1.21.3.
///
/// runSearch() selects this tier automatically whenever the predicate is true
/// for a Java config; a UI/bridge can call it for an "exact" precision badge.
bool lowyExactSupported(int versionId);

/// Synchronous exact search used by runSearch() for supported Java versions.
///
/// Same public contract as runSearch(): validates the config, enumerates every
/// 512-block structure region intersecting effectiveSearchBounds(config), keeps
/// only accepted hits whose origin lies inside those effective block bounds,
/// and returns hits sorted by (Y, x, z).  SearchHit::approxY carries the exact
/// footprint average height (`avg_y`, the same field the cubiomes path uses for
/// its estimate).  progress.hits counts only the filtered hits that end up in
/// outcome.hits.  No biome/terrain re-check is performed: upstream `ok` already
/// means true swamp biome + not flooded + avg_y <= lowYThreshold.
///
/// Cancellation is polled before the C session opens and between Z bands
/// (at most 256 bands; the default range uses 5 region rows per band).  Progress
/// callbacks are invoked serially on this thread -- at start, after every band,
/// and once with the final snapshot -- so they never overlap.  A throwing
/// callback is treated as an internal failure: SearchError::InternalError, not
/// cancelled, not completed.
SearchOutcome runLowyExactSearch(const SearchConfig& config,
                                 const std::atomic<bool>* cancelRequested = nullptr,
                                 const SearchProgressCallback& onProgress = {});

}  // namespace witchfinder
