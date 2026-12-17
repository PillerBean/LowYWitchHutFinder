#pragma once

#include <atomic>
#include <cstdint>
#include <vector>

#include "core/model/types.h"
#include "core/search/bedrock_mechanics.h"

namespace witchfinder {

/// Tunables for the Bedrock max-coverage solver. Production callers use the
/// four-argument overload with defaults; tests may disable the exact scan to
/// measure the pure candidate-heuristic quality or inspect cancellation.
struct BedrockCoverageOptions {
    /// When true (default) small/medium cluster domains are scanned exactly
    /// with a column sweep, which guarantees the true optimum for them.
    bool allowExactScan = true;
    /// Total deterministic "work units" (roughly: center/hut pair checks) the
    /// exact column sweeps may spend per call, shared across clusters in
    /// traversal order. 0 disables exact scanning entirely.
    std::uint64_t exactScanWorkBudget = 128000000ULL;
    /// Optional out-flag: set to true when the cancel flag was observed before
    /// the search finished. A cancelled result is the best plan found so far
    /// and may not be optimal; callers should discard it.
    bool* cancelled = nullptr;
};

/// Finds the single best Bedrock AFK center for the given swamp-hut origins.
///
/// Model (see docs/research/v0.3-contract-draft.md):
///   * center c = (cx, cz) is an integer block coordinate inside `bounds`
///     (inclusive on all four sides);
///   * a hut h is covered iff innerRadius^2 <= (hx-cx)^2 + (hz-cz)^2 <=
///     outerRadius^2 (integers, boundary inclusive: distance 24 and distance
///     outerRadius both count);
///   * when chunkTaxicabLimit > 0, additionally
///       |floorDiv(hx,16) - floorDiv(cx,16)|
///     + |floorDiv(hz,16) - floorDiv(cz,16)| <= chunkTaxicabLimit
///     (floorDiv rounds toward negative infinity, i.e. it is the chunk index);
///   * when pre12050HorizontalLimit is set (Mojira MCPE-102197: pre-1.20.50
///     groups with simulation distance D >= 6), additionally the hut chunk's
///     NW-centre block
///       ccx = floorDiv(hx,16)*16 + 7,  ccz = floorDiv(hz,16)*16 + 7
///     must lie within Euclidean distance 96 blocks of the center:
///       (ccx-cx)^2 + (ccz-cz)^2 <= 96^2   (boundary inclusive).
///     This is modelled exactly (not as an "effective outer radius 96"): it
///     intersects the 24..outerRadius annulus, the taxicab chunk diamond and
///     the search square. The solver honours the flag literally, regardless
///     of version; bedrockSpawnModel() only sets it for non-legacy D>=6
///     pre-1.20.50 models (D<=5 and modern groups leave it false);
///   * every distinct hut origin is counted at most once (duplicate input
///     entries are collapsed; they still count toward totalHuts);
///   * a hut is only counted if covered; the returned `huts` vector contains
///     exactly the covered origins, sorted by (x, z).
///
/// Result: valid is true iff count >= 1; count == covered.size(); centerX/Z
/// are the chosen center. When no center covers any hut the plan is invalid
/// (count 0, empty huts) and centerX/Z are bounds.minX/bounds.minZ.
///
/// Tie-break: highest count wins. Equal counts keep the first center in the
/// deterministic traversal:
///   1. spatial clusters (connected components where hut origins within
///      2*outerRadius in both x and z are linked) are visited by descending
///      size, ties broken by ascending first hut origin (x, z);
///   2. within a cluster, exact scans visit centers by ascending x then z.
///      The candidate heuristic evaluates its deduplicated geometric
///      candidates (square / ring / projection / pair / midpoint) in
///      ascending (x, z) order, then its deduplicated taxicab / chunk
///      candidates in ascending (x, z) order, and finally local-refinement
///      centers. Only strictly greater counts replace the current best.
/// The result is a deterministic function of the set of hut origins and the
/// inputs; input order does not affect it. Traversal tie-breaking (rather
/// than globally smallest center) permits stopping as soon as the remaining
/// clusters cannot strictly beat the best count.
///
/// Performance: huts are clustered into connected components under
/// Chebyshev distance 2*outerRadius, so no center can cover huts from two
/// clusters. Clusters are solved in descending size and skipped once their
/// size (and a tighter 2*outerRadius-cell upper bound) cannot beat the best
/// count. Single-hut clusters are resolved by an exact O(outerRadius) scan.
/// Small/medium cluster domains use an exact column sweep; large clusters use
/// candidate centers (hut rings, pairwise circle intersections, midpoints,
/// chunk/taxicab boundaries, square candidates, local hill-climb / window /
/// focus refinement). With the pre-1.20.50 horizontal limit enabled the
/// solver also adds ring points / intersections / square-edge hits / taxicab
/// snaps for the 96-block circle around each hut's chunk NW-centre, tightens
/// clustering to 208-block Chebyshev cells (two covered chunk NW-centres are
/// at most 192 apart per axis; arbitrary origins inside a chunk add up to 15
/// blocks of slack) and tightens the exact-scan domain to the union of
/// 96-disks. The heuristic is not proven optimal for large
/// dense clusters; the exact scan budget bounds the optimal part
/// deterministically.
///
/// `cancel` (optional) is polled periodically. On cancellation the function
/// returns promptly with the best plan found so far; inspect the cancel flag
/// (or BedrockCoverageOptions::cancelled in the options overload) and discard
/// the partial result. `result.totalHuts` is always huts.size().
BedrockCoverage findBestBedrockCoverage(const std::vector<BedrockHut>& huts,
                                        const BlockBounds& bounds,
                                        const BedrockSpawnModel& model,
                                        const std::atomic<bool>* cancel = nullptr);

/// Same as above, with explicit solver tunables (used by tests/probes).
BedrockCoverage findBestBedrockCoverage(const std::vector<BedrockHut>& huts,
                                        const BlockBounds& bounds,
                                        const BedrockSpawnModel& model,
                                        const std::atomic<bool>* cancel,
                                        const BedrockCoverageOptions& options);

}  // namespace witchfinder
