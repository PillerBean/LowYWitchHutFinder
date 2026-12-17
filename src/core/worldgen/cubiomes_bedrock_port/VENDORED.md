# Vendored cubiomes-bedrock — Bedrock Edition worldgen port

This directory holds the unmodified C sources of **cubiomes-bedrock**, used by
WitchFinder v0.3 for Bedrock Edition swamp-hut structure placement, the swamp
hut biome gate and the biome map. It is built as an isolated C DLL
(`WitchFinderBedrock.dll`); see `cmake/Bedrock.cmake` and
`cubiomes_bedrock_api.h` one directory up.

Test vectors and verification evidence are in [`TEST_VECTORS.md`](TEST_VECTORS.md).

## Attribution / provenance

| | |
|---|---|
| Upstream project | [FragrantResult186/cubiomes-bedrock](https://github.com/FragrantResult186/cubiomes-bedrock) — a fork of [Cubitect/cubiomes](https://github.com/Cubitect/cubiomes) adapted for Bedrock Edition |
| License | MIT (see [`LICENSE`](LICENSE), copied verbatim; Copyright (c) 2020 Cubitect; the fork keeps the MIT license) |
| Vendored from | SlimeFinder `third_party/cubiomes-bedrock` at commit `240985950dea1decbce86fb866382bfd5f0ce31e` (2026-11-28 12:02:26 +0800, "feat(biome): 隔离基岩版群系生成并加入版本查询工具") |
| Upstream commit | **not recorded** in SlimeFinder's tree. The snapshot is pinned by the SlimeFinder commit above; do not assume it equals current upstream `HEAD`. |
| Snapshot coverage | Bedrock 1.0 – 26.60 (`MC_26_60`, commented "preview 26.60.29" in `biomes.h`; `MC_NEWEST = MC_26_60`). The 0.14–0.16 group is a WitchFinder-side `MC_1_0` proxy, not an upstream version. |
| Vendored files | 38 files, 2,791,493 bytes: 11 `.c`, 12 `.h`, 13 table headers, `LICENSE`, upstream `README.md` |

Source tree copied from:
`D:\DeepSeek harness\史莱姆区块查找器\SlimeFinder\third_party\cubiomes-bedrock\`
(verified byte-identical, SHA-256 per file below; see the manifest).

### Local modifications

**None to the vendored upstream files.** All 38 files are byte-identical to the
SlimeFinder copy. Everything WitchFinder adds lives outside this directory:

- `../cubiomes_bedrock_api.h` / `../cubiomes_bedrock_api.c` — the small public C API
  (`wf_bedrock_*`) and its wrapper implementation;
- `cmake/Bedrock.cmake` (repo-relative from this file: `../../../../cmake/Bedrock.cmake`)
  — DLL target / include integration;
- this file and `TEST_VECTORS.md`.

Not vendored: upstream `tests.c` (has its own `main`), `docs/`, `makefile`,
upstream `CMakeLists.txt`, `.gitattributes`, `.gitignore`. They are not needed to
build or use the library.

### Upstream build quirk: `cave.c` is required

The upstream `CMakeLists.txt` source list omits `cave.c`, but this fork's
`finders.c` (dungeon placement inside `getDungeons`/`dungeonPlace`) calls
`initTerrainCache()` and `isSolidCached()` from `cave.c`. Listing only the
upstream CMake sources fails with MSVC `LNK2019` unresolved externals. The
upstream `makefile` does include `cave.o`; we follow the makefile and compile
`cave.c` into the DLL. `cmake/Bedrock.cmake` lists it explicitly.

## Build integration

From the top-level `CMakeLists.txt`:

```cmake
include(cmake/Bedrock.cmake)
target_link_libraries(witchfinder_core PUBLIC WitchFinderBedrock)
```

`cmake/Bedrock.cmake` creates the `WitchFinderBedrock` SHARED target, built
**as C** (C11), and writes `WitchFinderBedrock.dll` (+ `.lib`/`.exp`) to
`${CMAKE_BINARY_DIR}/bin/<CONFIG>/` (same folder as `WitchFinder.exe` and the
native tests in this project). Optional helper for other targets:

```cmake
witchfinder_bedrock_copy_dll(WitchFinderApp)   # add dependency + copy DLL next to target
```

Build settings that matter:

- `WINDOWS_EXPORT_ALL_SYMBOLS OFF`, and only `WF_BEDROCK_API` functions
  (`__declspec(dllexport)` while `WF_BEDROCK_BUILDING_DLL` is defined) are
  exported — verified with `dumpbin /EXPORTS` and by walking the PE export table.
- `cubiomes-bedrock` must be compiled as **C**, not C++ (it uses C-only
  constructs). It is also *never* linked into the same module as the Java
  cubiomes port: both define global C symbols (`setupGenerator`, `applySeed`,
  `getBiomeAt`, ...). The DLL boundary is the isolation mechanism.
- `_Thread_local` / `__declspec(thread)` for the RNG and internal caches is
  provided by upstream; on MSVC 19.51 C11 this compiles without an override.
  MSVC uses `__declspec(thread)` via `mt.h`; the DLL was loaded successfully
  with `LoadLibraryW` and exercised on 4 worker threads.
- DLL runtime dependencies: `KERNEL32.dll`, `VCRUNTIME140.dll`, UCRT
  (`api-ms-win-crt-*`). For a portable package the VC runtime must be present
  (the app's existing runtime packaging already covers this) and
  `WitchFinderBedrock.dll` must be copied next to `WitchFinder.exe`.
- Compile flags: MSVC `/W0 /fp:precise /utf-8`, `_CRT_SECURE_NO_WARNINGS`;
  non-MSVC `-O2 -w -fwrapv -ffp-contract=off`. `/fp:precise` mirrors the Java
  port for determinism.

## Public API

`src/core/worldgen/cubiomes_bedrock_api.h` — plain C11, also usable from C++,
does not include any cubiomes header. Opaque `WfBedrockGen`; one handle per
worker thread.

```c
int  wf_bedrock_version_supported(int wfVersion);
int  wf_bedrock_version_mc(int wfVersion);
const char *wf_bedrock_biome_name(int wfVersion, int biomeId);
WfBedrockGen *wf_bedrock_create(int wfVersion, uint64_t seed);
void wf_bedrock_destroy(WfBedrockGen *gen);
int  wf_bedrock_structure_pos(WfBedrockGen *gen, int regionX, int regionZ,
                              int *outX, int *outZ);
int  wf_bedrock_is_viable_swamp_hut(WfBedrockGen *gen, int blockX, int blockZ);
int  wf_bedrock_biome_at(WfBedrockGen *gen, int blockX, int blockY, int blockZ);
```

### Version groups (oldest → newest; values == core `bedrockIndex` 0..16)

| index | enum | UI group | upstream `MCVersion` | numeric (this snapshot) |
|---:|---|---|---|---:|
| 0 | `WF_BEDROCK_0_14_0_16` | 0.14–0.16 (approximate) | `MC_1_0` proxy | 3 |
| 1 | `WF_BEDROCK_1_0` | 1.0 | `MC_1_0` | 3 |
| 2 | `WF_BEDROCK_1_1` | 1.1 | `MC_1_1` | 4 |
| 3 | `WF_BEDROCK_1_2_1_3` | 1.2–1.3 | `MC_1_2` | 5 |
| 4 | `WF_BEDROCK_1_4_1_6` | 1.4–1.6 | `MC_1_4` | 6 |
| 5 | `WF_BEDROCK_1_7_1_13` | 1.7–1.13 | `MC_1_7` | 9 |
| 6 | `WF_BEDROCK_1_14_1_15` | 1.14–1.15 | `MC_1_14` | 16 |
| 7 | `WF_BEDROCK_1_16_1_17_30` | 1.16–1.17.30 | `MC_1_16` | 17 |
| 8 | `WF_BEDROCK_1_18` | 1.18 | `MC_1_18` | 20 |
| 9 | `WF_BEDROCK_1_19` | 1.19 | `MC_1_19` | 21 |
| 10 | `WF_BEDROCK_1_20_1_21` | 1.20–1.21 | `MC_1_20` | 22 |
| 11 | `WF_BEDROCK_1_21_50` | 1.21.50 | `MC_1_21_50` | 24 |
| 12 | `WF_BEDROCK_1_21_60_26_10` | 1.21.60–26.10 | `MC_1_21_60` | 25 |
| 13 | `WF_BEDROCK_26_20` | 26.20 | `MC_26_20` | 26 |
| 14 | `WF_BEDROCK_26_30` | 26.30 | `MC_26_30` | 27 |
| 15 | `WF_BEDROCK_26_40_26_50` | 26.40–26.50 | `MC_26_40` | 28 |
| 16 | `WF_BEDROCK_26_60_26_66` | 26.60–26.66 | `MC_26_60` | 30 |

The numeric MC values are diagnostic only; the enum order is the contract.
Grouping matches `docs/research/v0.3-contract-draft.md` and SlimeFinder's
`BedrockBiomeVersions` table (1.16–1.17.30 → `MC_1_16`, 1.20–1.21 → `MC_1_20`).

## Semantics and caveats

- **Structure position** (`wf_bedrock_structure_pos`): directly wraps
  `getStructurePos(Swamp_Hut, mc, seed, regionX, regionZ, &pos)`.
  - A Swamp_Hut region is **32 chunks = 512 blocks**
    (`WF_BEDROCK_REGION_SIZE_CHUNKS/BLOCKS`); `(regionX, regionZ)` are region
    indices, and `*outX/*outZ` are block coordinates of the generation
    attempt (feature origin), inside `[region*512, region*512+512)`.
  - Swamp_Hut uses the same config for every Bedrock version: salt `14357617`,
    region size 32 chunks, chunk range 24, `BEDROCK_RANDOM`. **Placement is
    therefore identical across all 17 groups** for the same seed and region
    (verified in `TEST_VECTORS.md`); only the biome gate differs by version.
  - It is only the placement attempt: call `wf_bedrock_is_viable_swamp_hut`
    to know whether a hut actually generates there. Do not count raw
    `structure_pos` outputs as huts.
  - The seed is `uint64_t`; pass signed seeds via two's-complement cast.
    cubiomes uses the low 48 bits for structure placement. Caller clips to the
    world border; the DLL does no clipping. Region coords fit `int` for the
    Bedrock search limit (±2,097,152 blocks → ±4096 regions).
- **Swamp hut gate** (`wf_bedrock_is_viable_swamp_hut`): wraps
  `isViableStructurePos(Swamp_Hut, &g, blockX, blockZ, 0)` and normalizes to
  `1/0` (upstream can return a truthy biome id). It is the upstream biome
  requirement only (swamp/swamp_hills by the upstream sampling rule); terrain
  height is not part of it. Pass the exact block position returned by
  `wf_bedrock_structure_pos`. The upstream gate samples its own point inside
  the chunk (for 1.18+ it uses quarter-coordinate Y `319 >> 2`), which is not
  the same sample as the map's `y=63` slice.
- **Biome at block coords** (`wf_bedrock_biome_at`): wraps
  `getBiomeAt(&g, 1, blockX, blockY, blockZ)`.
  - `< 1.18`: 2-D layered biomes; **Y is ignored** (pass 63). Verified: Y=63,
    -50, 150, 250 give the same id.
  - `>= 1.18`: 3-D biome noise; **Y is a real block Y** (4×4×4 cell noise).
    `y=63` is a single vertical slice, not a surface-height map. At y=63 the
    1.18+ generator can return ocean / lush_caves / dripstone_caves etc. even
    where the legacy layer map says river / plains, because the slice is
    underground or below sea level; this is upstream behaviour and the app's
    contract samples y=63 for the map. Values at y=63 are not a substitute for
    the structure gate.
  - Returns the biome id (>= 0) or -1 on failure/bad handle. 0.14–0.16 is the
    `MC_1_0` proxy, so its map colours are approximate by construction.
- **Biome names** (`wf_bedrock_biome_name`): upstream `biome2str(mc, id)`,
  static string literals (never free), `NULL` for an unsupported version or
  unknown id. Only a handful of 1.18+ renames are version-dependent; it does
  not filter ids that only exist in newer versions. For legend/debug use.
- **Threading**: a `WfBedrockGen*` is not safe to use from two threads at
  once. Create one per worker thread; every handle owns its `Generator`.
  cubiomes-bedrock keeps its RNG (`MTState`) and some caches in thread-local
  storage, so different threads do not interfere. `wf_bedrock_version_*`,
  `wf_bedrock_biome_name` and `wf_bedrock_destroy` (when no other thread uses
  the handle) are thread-safe. Verified with 4 threads × 25 iterations;
  digests matched the single-thread baseline.
- **Simulation distance and spawn-shell geometry** (4..12, 24–44/54/128,
  taxicab limits) are **not** in the DLL; they live in the main app.
- **Accuracy**: this is an upstream community reimplementation, not a
  guarantee of bit-exact Minecraft Bedrock generation. SlimeFinder's research
  (`SlimeFinder/docs/research/bedrock_biome_accuracy_test.md`) found the 1.18+ 1×1 hash
  baseline matching upstream, while pre-1.18 Bedrock layers have no independent
  hash baseline. Early 0.14–0.16 is an explicit `MC_1_0` approximation; the
  1.16–1.17.30 group uses `MC_1_16` (per contract), so 1.17.x-specific nuance is
  not modelled. WitchFinder does not claim full historical accuracy.
  Do not assume all modern groups return the same biome slice either: in the
  recorded vectors, seed 12345 at block `(8552, 63, -4472)` gives biome 187
  (`sulfur_caves`) for group 26.20 while 1.18–1.21.60–26.10 and 26.30–26.66
  give `plains`. Direct upstream calls agree, so this is upstream behaviour;
  key biome lookups and maps on the exact selected version group.

## SHA-256 manifest of vendored files

All files below are byte-identical to the SlimeFinder copy at commit
`240985950dea1decbce86fb866382bfd5f0ce31e`. Format: `sha256  path  bytes`.

```text
76fd3fea0b6a02a7099acc78eb1e139620f16bd8df797b90da66844dcdb502a2  biomenoise.c  78316
3fdaf20c7cd621e83286c0cbe52c1d48820ba987de37d1a7a3dd63bfe662720a  biomenoise.h  11965
9d12b7855673312e92230d11bd55eba126083041c1b00fa287c3276a757708f7  biomes.c  12132
c40c0dde6a3aa31fcf060cd3492dcbfa3c96baedd46d2edcd7e4618c6736bd91  biomes.h  7831
39f3b222183bbafd1d434552a3d4f2e8292fb2c617b458e13557a5ebc5a92cf9  cave.c  35780
f6d70900ddf7c47315faa47eac5dc56eb08231e099200be2bccf237f6b517855  cave.h  4782
78f35675f43273bb177e04610a1f337f1c318945220611a15ad900d212c93569  finders.c  281302
45dff1fb4ebfbe9b204f88324375d2fb578b1430c35a3abf165ab1ae215895dc  finders.h  37790
3950632cda400c63bab72f7831a272631177b3c12fd59537c72c2721e01c62fd  generator.c  28588
3f05bf54e114c8d8c1ff00f3bfd733ebc3d5139df7f15232d898128d732a637f  generator.h  4508
36e1e42fb9674ee353aa5188b8247054049ce29580fbcfa8942f2af423608278  jigsaw.c  9718
b8b8a1bcc031bec5f6f988ea78bb7571d797754d8bc723f6ae9ff1aba9002c4c  jigsaw.h  1904
ddbb2d663b82f52b9faa610bab5ac5aeb487e6fe3c7fd0df737af4be4f952c7c  layers.c  62856
bd9d973b6e30a4ed9f0a5c218bf823b9274e3927cd1c28d90865080dc6591908  layers.h  6954
24a6e9ce12e5c7731c35f1c645fc065512195f38f551d3d6ff9b8fd0f9e85988  LICENSE  1086
a96da5338aaa3a46c27084256fa9bc9a38cb519a656b788ab0c6de39f7f48169  mt.c  3248
44f408e849d289fa5bb0bfe3d209b2725470371587977cc4dbd83d2c90b98469  mt.h  5226
a83c635fd5418728dc762b665ca7d16c8f5c123d0e5cacbd626d8ff54188d703  noise.c  16943
1bd0145c7976b535ef1bd959b14d8591e63f14f7ed14f432f96601ac136a53cf  noise.h  2511
e320ed499c535fc799a98119d771ea5bc61ac1a1ca7fab1ec41f45a8a9432929  quadbase.c  16646
9d7815a02e9612d410d43bcb709b55b88d7e1f0a1be4242968588f814595c219  quadbase.h  19809
fad62cbe3e4122e189211168754125f0d260d13c8e7dc74932035ed2b2b7c6a2  README.md  13136
801e234ac769771f3f2967cfbd47204447e7227070c1a5e6a061eeaea0f0a422  rng.h  10460
ffabeb009aec59bb61dbad24ea6f5c082ca3e7621bdd33ef5a7a7366830989c2  tables/btree18.h  175909
3a11862be451e1eb6aa1068ee37bcf1d281509a9493687b79e9bbf6c1c3d4f5f  tables/btree19.h  190529
444b5fe0e5f32ee0b62db92e5416353e593cea4283079a697404c6a346dac050  tables/btree192.h  176085
0156820dc82323ec129a7afbf5138a4c0fe116293530e1badb244ed9381f39dc  tables/btree20.h  190536
51e7f5cb75b3d5fa22857f371fb151abb3614dbbb24612ca81f9cb6d0434551d  tables/btree215.h  190542
c64b7d9b22f69fe74a8f9a1865b8e693139fe7f853db71faf8f3f3807404392c  tables/btree21wd.h  190556
5038a5859ac7d4aa4b94650bfc9fba21cfa303b688e83ed059246ef3fba04187  tables/btree262.h  190612
2e0bbae7c34ef3f748b24b696e4ee89731dd7c40e8aa21c6b66aa937b4555967  tables/btree263.h  190647
8d43433b3453cc63957561d8edf77c21586e1e4ad031a699b0ecf4aef65d1bf3  tables/btree264.h  195111
bfe39763eccce3c585a6e838ebcda0d16e25d2436f1d987da8c6fdf0ce87231d  tables/btree266.h  195258
09f49a387e37705da5687413b492bd2d6b99727c61a1f420bc16a580902b725a  tables/structure/ancient_city.h  16759
9d6e35a6b255f4bdce24945b15421f20b8ae78e9046cf5bcf39a77ac97b63414  tables/structure/footprint.h  75927
94d65a81b6af2839a8a790ef3d4e52bd91a7f0ef893060ffa1972fabd80c7ae5  tables/structure/village.h  105797
81892e7969cf499bd54691c56e0e642219662ede6862e7f34033791362585126  util.c  27648
bac0c34ce8930433b5c1bcf217a5d92bf2b314aff1c67dd7345125e0f7a95fcd  util.h  6086
```
