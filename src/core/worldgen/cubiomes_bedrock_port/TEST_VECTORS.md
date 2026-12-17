# WitchFinderBedrock.dll — test vectors and verification evidence

Recorded 2026-12-17 for the v0.3 Bedrock port. Everything below was produced by a
scratch verification project under `build-bedrock-probe/` (gitignored, not part
of the product build):

- `probe.cpp` — links `WitchFinderBedrock` (import library → DLL) **and** a
  static copy of the same vendored C sources (`cubiomes_bedrock_ref`) compiled
  directly into the probe. Every wrapper result is compared against a direct
  call to `getStructurePos` / `isViableStructurePos` / `getBiomeAt` / `biome2str`
  from the static copy. Prints the vectors below; exits non-zero on any mismatch.
- `probe_dynamic.cpp` — no import library and no public header: loads
  `WitchFinderBedrock.dll` with `LoadLibraryW`, walks the PE export directory,
  resolves all exports with `GetProcAddress`, calls them, then `FreeLibrary`.
- `probe-output.txt`, `probe-dynamic-output.txt`, `dumpbin-exports.txt` — raw
  run output.
- `CMakeLists.txt` — includes `cmake/Bedrock.cmake` exactly like the product
  build does (`WitchFinderBedrock` target, then `witchfinder_bedrock_copy_dll`).

## Result

```text
bedrock_probe.exe          exit 0   RESULT: PASS (failures=0)
bedrock_probe_dynamic.exe  exit 0   dynamic probe: PASS (failures=0)
dumpbin /EXPORTS           8 functions, 8 names — all wf_bedrock_* (list below)
```

The probe ran to completion in ≈0.6–0.9 s across runs (includes a 200k-call timing loop, a
1024-region × 17-version gate scan, a 4-thread smoke test and all direct
comparisons).

**Top-level integration check** (after adding `cave.c`, see `VENDORED.md`):
configured the real top-level `CMakeLists.txt` in a scratch tree
(`build-bedrock-probe/top-check2`, `-DWITCHFINDER_BUILD_GUI=OFF
-DWITCHFINDER_BUILD_TESTS=OFF`, Visual Studio 18 2026 x64), then built
`witchfinder_core` and `WitchFinderBedrock`. Both succeeded; the Lead's
`bedrock_adapter.cpp` compiled and linked against this header, and the
top-level-built DLL exports the same 8 names at the same RVAs as the probe
build. The DLL SHA-256 below identifies the probe-build artifact; a separate
build tree produced the same size and export table but a different hash (PE
metadata), so treat the export list and vectors as the stable evidence.

## Environment and reproduction

- Windows 10.0.26300.0 (x64), 2026-12-17, MSVC 19.51.36257.0 (toolset
  14.51.36231), CMake bundled with Visual Studio 18 2026
  (`D:\Visual Studio\Visual Studio\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe`),
  Visual Studio 18 2026 generator, `Release`.
- Build (scratch project; `build-bedrock-probe/CMakeLists.txt` includes
  `../cmake/Bedrock.cmake`):

```powershell
$cmake = 'D:\Visual Studio\Visual Studio\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
& $cmake -S build-bedrock-probe -B build-bedrock-probe\out -G 'Visual Studio 18 2026' -A x64
& $cmake --build build-bedrock-probe\out --config Release --target WitchFinderBedrock bedrock_probe bedrock_probe_dynamic
& .\build-bedrock-probe\out\bin\Release\bedrock_probe.exe
& .\build-bedrock-probe\out\bin\Release\bedrock_probe_dynamic.exe
```

Outputs: `WitchFinderBedrock.dll` (938,496 bytes; SHA-256
`29a1a4cf4b36b9c4e81c808211d1cd2d9cc99dda224f3cccd48caed14b0e8739`),
`WitchFinderBedrock.lib`, `WitchFinderBedrock.exp`, both probes, all in
`build-bedrock-probe/out/bin/Release/`.

- DLL import dependencies: `KERNEL32.dll`, `VCRUNTIME140.dll`,
  `api-ms-win-crt-heap/runtime/math/stdio-*.dll`.

## Export table (`dumpbin /EXPORTS`, authoritative)

```text
ordinal hint RVA      name
      1    0 00001000 wf_bedrock_biome_at
      2    1 00001030 wf_bedrock_biome_name
      3    2 00001060 wf_bedrock_create
      4    3 000010E0 wf_bedrock_destroy
      5    4 000010F0 wf_bedrock_is_viable_swamp_hut
      6    5 00001200 wf_bedrock_structure_pos
      7    6 00001290 wf_bedrock_version_mc
      8    7 000012A0 wf_bedrock_version_supported
```

`probe_dynamic.exe` independently walked the loaded module's PE export
directory: `NumberOfNames=8 NumberOfFunctions=8`; all eight names are in the
expected set, none starts with anything but `wf_bedrock_`. No cubiomes symbol
(`setupGenerator`, `applySeed`, `getBiomeAt`, ...) is exported. `probe_dynamic`
then resolved and called each function via `GetProcAddress`:

```text
loaded WitchFinderBedrock.dll
seed=12345 version=26.60-26.66 region=(0,0) pos=(104,56) viable=0 biome=0 name=ocean
seed=12345 version=1.14-1.15 region=(0,0) pos=(104,56) viable=0
dynamic probe: PASS (failures=0)
```

## Version mapping (`wf_bedrock_version_supported`, `wf_bedrock_version_mc`)

`VER <index> <label> supported=1 mc=<numeric> directMc=<numeric> create=ok` for
all 17 groups; invalid inputs return 0 / -1 / NULL (see [API error cases](#api-error-cases)).

| index | enum | group | upstream MC enum | numeric |
|---:|---|---|---|---:|
| 0 | `WF_BEDROCK_0_14_0_16` | 0.14–0.16 | `MC_1_0` proxy | 3 |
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

`wf_bedrock_version_mc` equals the numeric column and matches the upstream enum
in the reference compile; `wf_bedrock_version_supported` is 1 for all 17 and 0
for -1, 17, 100000. `wf_bedrock_create` returns a handle for all 17 and NULL for
-1, 17, 999.

## Structure positions — seed 12345, Swamp_Hut

`wf_bedrock_structure_pos(gen, rx, rz, &x, &z)` → block coordinates of the
generation attempt. **Identical for all 17 version groups** (checked for every
row; direct `getStructurePos` also matches for every group). Region size is
32 chunks = 512 blocks.

| region (rx,rz) | pos x | pos z |
|---|---:|---:|
| (0, 0) | 104 | 56 |
| (1, 0) | 584 | 136 |
| (0, 1) | 360 | 632 |
| (-1, -1) | -184 | -392 |
| (3, -2) | 1832 | -872 |
| (5, 7) | 2712 | 3816 |
| (-8, 3) | -4056 | 1784 |
| (16, -9) | 8552 | -4472 |
| (100, 37) | 51320 | 18968 |
| (-123, 45) | -62792 | 23272 |

All ten positions satisfy `rx*512 <= x < (rx+1)*512` and likewise for z.
Region `(0,0)` gives the same `(104, 56)` at every version group, including the
0.14–0.16 `MC_1_0` proxy.

## Swamp-hut biome gate — seed 12345

`wf_bedrock_is_viable_swamp_hut(gen, x, z)` returns 1 when
`isViableStructurePos(Swamp_Hut, ...)` passes. Masks are index order 0..16
(0.14–0.16, 1.0, 1.1, 1.2–1.3, 1.4–1.6, 1.7–1.13, 1.14–1.15, 1.16–1.17.30,
1.18, 1.19, 1.20–1.21, 1.21.50, 1.21.60–26.10, 26.20, 26.30, 26.40–26.50,
26.60–26.66). Every gate result was checked against the direct reference call.

### The 10 table positions above: all fail the gate

```text
GATE seed=12345 region=(0,0) pos=(104,56) mask=00000000000000000
... (all 10 rows are 00000000000000000)
```

### Hand-picked positions that do pass (full masks)

| region | pos | mask (index 0..16) | passes in |
|---|---|---|---|
| (-3, -1) | (-1288, -376) | `11111111000000000` | 0.14–1.17.30 |
| (2, -8) | (1112, -3864) | `00000000111111111` | 1.18–26.66 |
| (13, 9) | (7032, 4920) | `11111111000000000` | 0.14–1.17.30 |
| (-12, -16) | (-5976, -8168) | `11111111000000000` | 0.14–1.17.30 |
| (15, -13) | (7752, -6328) | `00000000100000000` | **1.18 only** |

The last row shows 1.18 differs from 1.19+; the first two show that some
positions pass only before 1.18 while others pass only from 1.18 onward.

### Region scan: `rx, rz ∈ [-16, 15]` (1024 regions), seed 12345

| index | group | gate-passing regions |
|---:|---|---:|
| 0 | 0.14–0.16 | 16 |
| 1–6 | 1.0 … 1.14–1.15 | 16 each (same set as each other and as 0.14–0.16) |
| 7 | 1.16–1.17.30 | 16 (same count; two regions differ from 0.14–1.14, see below) |
| 8 | 1.18 | 9 (includes `(15,-13)`, the only modern case in the table above) |
| 9–16 | 1.19 … 26.60–26.66 | 8 each (same set as each other and as 1.20–1.21) |

The probe additionally asserts, for every one of the 1024 regions, that groups
0..6 agree with 1.0 and groups 9..16 agree with 1.20–1.21. Index 7 is not
asserted equal to legacy; comparing its recorded `VIABLE_HUT` list with the
0.14–1.14 list shows the only differences are:

```text
1.16–1.17.30: (+1) region (-4, 9)  pos (-1864, 4648)   [was gate 0 before 1.16]
1.16–1.17.30: (-1) region (15, 9)  pos (7816, 4632)    [was gate 1 before 1.16]
```

`1.16–1.17.30` maps to `MC_1_16`, which takes the upstream >1.14 river-mix
sampling path instead of the ≤1.14 voronoi sample point, hence these two swaps.

All gate-passing regions for the scanned square (region → origin block pos):

**0.14–0.16, 1.0, 1.1, 1.2–1.3, 1.4–1.6, 1.7–1.13, 1.14–1.15 (indices 0..6) — 16 regions:**

```text
(-12,-16)@(-5976,-8168)  (-12,-15)@(-6104,-7656)  (12,-15)@(6152,-7608)
(10,-14)@(5304,-7016)    (-9,-13)@(-4232,-6584)   (-3,-1)@(-1288,-376)
(-16,4)@(-7816,2360)     (-2,6)@(-904,3128)       (-14,9)@(-6920,4936)
(-13,9)@(-6408,4760)     (-7,9)@(-3272,4648)      (13,9)@(7032,4920)
(14,9)@(7528,4840)       (15,9)@(7816,4632)       (-5,10)@(-2488,5144)
(4,15)@(2136,7784)
```

**1.16–1.17.30 (index 7), 16:** same as above except `(15,9)` is replaced by
`(-4,9)@(-1864,4648)`.

**1.18 (index 8), 9:**

```text
(15,-13)@(7752,-6328)  (2,-8)@(1112,-3864)   (13,-5)@(6696,-2264)
(13,-3)@(6872,-1496)   (-11,7)@(-5352,3624)  (13,10)@(6888,5352)
(13,14)@(7016,7336)    (14,14)@(7256,7384)   (7,15)@(3768,7992)
```

**1.19, 1.20–1.21, 1.21.50, 1.21.60–26.10, 26.20, 26.30, 26.40–26.50, 26.60–26.66 (indices 9..16), 8:** the 1.18 list without `(15,-13)`:

```text
(2,-8)@(1112,-3864)   (13,-5)@(6696,-2264)   (13,-3)@(6872,-1496)
(-11,7)@(-5352,3624)  (13,10)@(6888,5352)    (13,14)@(7016,7336)
(14,14)@(7256,7384)   (7,15)@(3768,7992)
```

Note the gate is selective: ≈1.6 % of regions pass for legacy groups and
≈0.8 % for modern groups in this seed's scanned square. In all these passing
cases the biome at the origin sampled at y=63 was `swamp` (id 6) or
`swamp_hills` (id 134); the gate — not that y=63 sample — remains the authority.

## Biome lookup — seed 12345, y = 63, block coordinates

`wf_bedrock_biome_at(gen, x, 63, z)` compared with direct `getBiomeAt(&g, 1, x, 63, z)`
for every group at every point; all equal, all ids >= 0 (also checked at
Bedrock's ±2,097,152 limit and the ±29,999,984 world border).

### All 17 groups — ids in index order 0..16

```text
x=0 z=0:              7 7 7 7 7 7 7 7 0 0 0 0 0 0 0 0 0
x=100 z=-100:         5 5 133 133 133 133 133 133 175 175 175 175 175 175 175 175 175
x=1234 z=-5678:       0 0 0 0 45 45 45 45 0 0 0 0 0 0 0 0 0
x=-1000 z=1000:       1 1 1 1 1 1 1 1 174 174 174 174 174 174 174 174 174
x=5000 z=5000:        0 0 24 24 48 48 48 48 24 24 24 24 24 24 24 24 24
x=-250000 z=250000:   24 24 1 1 1 1 1 1 30 30 30 30 30 30 30 30 30
x=2097152 z=-2097152: 3 3 3 3 3 3 3 3 45 45 45 45 45 45 45 45 45
x=29999984 z=-29999984: 1 1 1 1 1 1 1 1 131 131 131 131 131 131 131 131 131
```

Biome id → name (via `wf_bedrock_biome_name`): 0 ocean, 1 plains, 3 mountains,
5 taiga, 7 river, 24 deep_ocean, 30 snowy_taiga, 45 lukewarm_ocean,
48 deep_lukewarm_ocean, 131 windswept_gravelly_hills, 133 taiga_mountains,
174 dripstone_caves, 175 lush_caves, 187 sulfur_caves.

Representative names: `(0,0)`: 1.14 `river(7)` → 1.18+ `ocean(0)`;
`(100,-100)`: 1.14 `taiga_mountains(133)` → 1.18+ `lush_caves(175)`;
`(-1000,1000)`: 1.14 `plains(1)` → 1.18+ `dripstone_caves(174)`;
`(5000,5000)`: 1.14 `deep_lukewarm_ocean(48)` → 1.18+ `deep_ocean(24)`;
`(-250000,250000)`: 1.14 `plains(1)` → 1.18+ `snowy_taiga(30)`;
`(29999984,-29999984)`: 1.14 `plains(1)` → 1.18+ `windswept_gravelly_hills(131)`.
Note `1.0` → `1.1` already differs at `(100,-100)` (5 taiga → 133 taiga_mountains),
so some early groups are visibly distinct; others coincide at these samples.

### Biome at the 10 structure origins (y = 63) — examples

| region | pos | 0.14–0.16 / 1.0 | 1.14–1.15 | 1.18+ modern groups¹ |
|---|---|---|---|---|
| (0, 0) | (104, 56) | river (7) | river (7) | ocean (0) |
| (1, 0) | (584, 136) | river (7) | river (7) | lush_caves (175) |
| (0, 1) | (360, 632) | plains (1) | mountains (3) | frozen_peaks (181) |
| (-1, -1) | (-184, -392) | mountains (3) | wooded_mountains (34) | old_growth_birch_forest (155) |
| (3, -2) | (1832, -872) | plains (1) | plains (1) | deep_frozen_ocean (50) |
| (5, 7) | (2712, 3816) | taiga (5) | beach (16) | river (7) |
| (-8, 3) | (-4056, 1784) | savanna (35) | savanna (35) | forest (4) |
| (16, -9) | (8552, -4472) | snowy_plains (12) | snowy_mountains (13) | plains (1)¹ |
| (100, 37) | (51320, 18968) | plains (1) | plains (1) | river (7) |
| (-123, 45) | (-62792, 23272) | forest (4) | forest (4) | deep_ocean (24) |

¹ All 17 groups were sampled here (not only the reps). Nine of the ten origins
have one identical id across every modern group (1.18 … 26.60–26.66). The
exception is `(16,-9)`: group **26.20** (index 13) returns `sulfur_caves (187)`
at y=63, while 1.18–1.21.60–26.10 and 26.30–26.66 return `plains (1)`. This is
upstream behaviour (direct `getBiomeAt` agrees), and a reminder to key biome
results on the exact version group rather than assuming modern groups match.

This table also illustrates the 1.18+ vertical-noise caveat: at y=63 the modern
slice frequently yields ocean / cave biomes at points where the legacy layer
map yields land. It is upstream behaviour, not a wrapper bug (direct calls
agree), and is why the map slice at y=63 is not a structure-viability test.

### Y semantics — point (512, -2048), seed 12345

`wf_bedrock_biome_at(gen, 512, y, -2048)` for y ∈ {63, -50, 150, 250}:

```text
1.14–1.15:         y=63=133(taiga_mountains) y=-50=133(taiga_mountains) y=150=133(taiga_mountains) y=250=133(taiga_mountains)
1.18:              y=63=49(deep_cold_ocean)  y=-50=46(cold_ocean)        y=150=46(cold_ocean)         y=250=46(cold_ocean)
1.20–1.21:         same as 1.18
1.21.60–26.10:     same as 1.18
26.60–26.66:       same as 1.18
```

Before 1.18 Y is ignored (the probe asserts all four Y values give the same id).
From 1.18 on Y selects the 3-D biome-noise slice; y=63 is a real block Y.

## Negative seed — -143551518615525778

Passed as `(uint64_t)(int64_t)-143551518615525778LL` =
`18303192555094025838` = `0xFE0200A785F4266E` (low 48 bits `0xA785F4266E`).
Direct reference and wrapper agree for every row.

| region | pos x | pos z |
|---|---:|---:|
| (0, 0) | 280 | 360 |
| (1, 0) | 776 | 264 |
| (-1, -1) | -344 | -456 |
| (3, -2) | 1672 | -792 |
| (10, 10) | 5304 | 5320 |

All five fail the gate for all 17 groups (`mask=00000000000000000`). Biome at
(0, 63, 0): 0.14–0.16 / 1.0 / 1.14–1.15 → `river(7)`; the tested modern reps
(1.18, 1.20–1.21, 1.21.60–26.10, 26.60–26.66) → `ocean(0)`. This confirms the
unsigned seed bit-pattern path for negative signed seeds.

## Threading smoke test

Four threads, each with its own handle (1.14–1.15, 1.18, 1.20–1.21,
26.60–26.66), each running 25 iterations over the 9×9 region grid around the
origin (structure pos → gate → 3 biome samples per region), hashing the results
(FNV-1a). Each thread's digest matched the single-thread baseline of the same
version:

```text
1.14-1.15  0x35ad9c66d698c729
1.18       0x018f8802fac30405
1.20-1.21  0x018f8802fac30405
26.60      0xf59d3832cf00f91a
thread smoke: 4 threads x 25 iterations, mismatches=0
```

This exercises the upstream thread-local RNG / caches in a `LoadLibrary`-loaded
DLL. It does **not** make a single handle safe to share: use one per worker.

## API error cases (all checked)

- `wf_bedrock_version_supported(-1 / 17 / 100000) == 0`;
  `wf_bedrock_version_mc(-1 / 17 / 999) == -1`;
  `wf_bedrock_create(-1 / 17 / 999, seed) == NULL`.
- `wf_bedrock_destroy(NULL)` is a no-op.
- `wf_bedrock_structure_pos(NULL, ...) == 0` and zeroes non-NULL out params;
  NULL `outX` or `outZ` → 0, no crash.
- `wf_bedrock_is_viable_swamp_hut(NULL, x, z) == 0`;
  `wf_bedrock_biome_at(NULL, x, y, z) == -1`.
- `wf_bedrock_biome_name(-1, 6)` and `(17, 6)` → NULL;
  `(1, -1)` and `(1, 9999)` → NULL; `(1/8/16, 6)` → `"swamp"`;
  `(16, 186)` → `"pale_garden"`. (Names come from upstream `biome2str`; the
  helper only applies upstream's version-dependent renames, it does not reject
  ids that are absent from an older version.)
- 0.14–0.16 proxy == 1.0: identical biome ids at all 8 points, identical hut
  gate at all 1024 scanned regions, identical structure positions, same name;
  `wf_bedrock_version_mc(0) == wf_bedrock_version_mc(1) == 3`.

## Rough timing (single thread, one run, informational only)

Latest run on the build machine (`structure_pos` loop 200k calls, gate 3000
modern / 500 legacy calls, biome 20k modern / 2k legacy calls):

| operation | 1.14–1.15 (legacy layers) | 26.60–26.66 (noise) |
|---|---:|---:|
| `wf_bedrock_structure_pos` | ≈0.6 µs/call (measured on 26.60; same config/code path for all groups) | ≈0.6 µs/call |
| `wf_bedrock_is_viable_swamp_hut` | ≈5–8 µs/call | ≈2–3 µs/call |
| `wf_bedrock_biome_at` (y=63) | ≈16–20 µs/call | ≈4–5 µs/call |

Numbers vary run to run and with CPU load; they are only a sanity indication
for the search loop (the main app may batch per-chunk biomes via its own map
path instead of calling `wf_bedrock_biome_at` per pixel).
