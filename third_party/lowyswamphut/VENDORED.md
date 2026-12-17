# Vendored upstream: LowYSwampHutFinderBase 2.0.3

This directory contains the MIT-licensed C world-generation core from
**LowYSwampHutFinderBase**, vendored as WitchFinder's Java **exact** low-Y
precision tier (WitchFinder v0.3.1).

- Upstream project: <https://github.com/M33Galaxy/LowYSwampHutFinderBase>
- Upstream commit: `89df28b501c5adc7e9d62cbb2d593acee7caf427`
- Upstream version: **LowYSwampHutFinderBase 2.0.3** (C core and Java product share the version; see `README.md` header)
- Upstream GUI/CLI consumers: <https://github.com/M33Galaxy/LowYSwampHut>
- Authors: M33Galaxy, SunnySlopes (see `LICENSE`)
- License: MIT — `LICENSE` in this directory is a verbatim copy (Copyright (c) 2026 M33Galaxy, SunnySlopes)

## What was copied

Copied from the archived upstream tree
`_archive_lowy_witch_hut_20261216/third_party/lowyswamphut/`:

- `src/`: the 17 `.c` translation units listed by the upstream CMake target
  `LowYSwampHutFinderBase_core` (`rng.c`, `noise.c`, `structure.c`, `climate.c`,
  `caves.c`, `phase1.c`, `biome.c`, `spline.c`, `terrain.c`, `column_top.c`,
  `density.c`, `interp_noise.c`, `aquifer.c`, `carver.c`, `phase2.c`, `eval.c`,
  `search.c`) plus every header and data table they include (`biome_tree_18.h`,
  `biome_tree_215.h`, `biome_tree_262.h`, `noise_table.h`, `sin_table.h`,
  `terrain_table.h`, ...). 41 files in total.
- `README.md`: byte-identical copy of the upstream technical documentation (the
  authoritative reference for the algorithm, assumptions and validation data).
- `LICENSE`: byte-identical copy of the upstream MIT license.

**The copied files are byte-identical to the archive/upstream copies.** SHA-256
of every file in `src/`, `README.md` and `LICENSE` was compared against the
archive before committing; there are no local algorithm or source changes.

Deliberately **not** copied (upstream CLI/JNI harness, not needed by the
library tier): `src/main.c`, `src/jni_bridge.c`, the upstream top-level
`CMakeLists.txt`, and upstream research/tooling outside `third_party/lowyswamphut/`.
`src/main.c` and `src/jni_bridge.c` are the only files from the archive's
`third_party/lowyswamphut/src` that are absent here.

## Local usage

- Built by `cmake/LowYSwampHut.cmake` as the static C11 library
  **`WitchFinderLowYSwampHut`**; linked into `witchfinder_core` only. It is
  **not** linked into `WitchFinderBedrock.dll` (Bedrock keeps its own isolated
  cubiomes port).
- Consumer: `src/core/search/lowyswamphut_engine.{h,cpp}` behind
  `lysh_scan_session_open` / `lysh_scan_session_band` / `lysh_scan_session_free`
  and `lysh_phase1_opts` (see `src/eval.h` and `src/search.h`).
  `witchfinder::runSearch()` automatically selects this path for the Java
  version groups listed below; the cubiomes-port approximation remains the
  fallback for every other group and for Bedrock.
- Version mapping (WitchFinder `versionId` → upstream `lysh_phase1_opts`):

  | `versionId` | WitchFinder Java group | upstream branch | `pre_26_2` | `mc_1_18_2` | biome tree |
  |---|---|---|---|---|---|
  | 0 | 26.3 | `V26_2_26_3` | 0 | 0 | `biome_tree_262.h` |
  | 1 | 26.2 | `V26_2_26_3` | 0 | 0 | `biome_tree_262.h` |
  | 2 | 1.21.6–26.1.2 | `V1_19_TO_26_1` | 1 | 0 | `biome_tree_215.h` |
  | 3 | 1.21.5 | `V1_19_TO_26_1` | 1 | 0 | `biome_tree_215.h` |
  | 4, 5, 6 | 1.21.4, 1.21–1.21.3, 26.4 | — | — | — | cubiomes approximation |

  Caveats: upstream has no separate 26.3 branch — `V26_2_26_3` is the
  26.2–26.3 branch built on `biome_tree_262.h`, so 26.3 reuses that tree and is
  best treated as an approximation for 26.3. 26.4 (ice caves / distance fix) is
  not modelled by upstream 2.0.3 and is intentionally unsupported (falls back
  to the cubiomes estimate). Upstream also exposes a 1.18 branch; WitchFinder
  does not map any version group to it.

## Build discipline (do not relax)

Upstream requires bit-reproducible floating-point results: never enable fast
math or FP contraction. `cmake/LowYSwampHut.cmake` compiles this target with
`/fp:precise` on MSVC and `-ffp-contract=off` elsewhere, deliberately without
AVX2, LTO, or extra link dependencies. `/source-charset:utf-8` is required on
MSVC because the upstream sources contain UTF-8 Chinese comments.

## Validation in WitchFinder

See `tests/test_core.cpp` (`testLowyExactPrecisionTier`): the 11 public
reference points from `README.md` §4.2 (all Y and directions matched by the
upstream CLI) give 11/11 exact average heights for version id 1; the default
1,050,625-region search for seed `-143551518615525778` yields one hit
`(15008, -54, -2784)` (not the approximate -55) on version ids 0, 1, 2 and 3.
Full credit must also be added to the repository-level
`THIRD_PARTY_NOTICES.md` (maintainer task).
