# Third-Party Notices

WitchFinder is an independent application. It is not a fork of, and does not
embed application code from, any existing witch-hut finder. Its QML interface
layout, shared visual components/icons and biome colour palette are adapted from
the same author's SlimeFinder project (see "SlimeFinder UI adaptation" below).
World generation uses two independent MIT-licensed cubiomes ports (Java and
Bedrock); the Bedrock C sources are vendored unmodified and built as an
isolated DLL.

## cubiomes — Java port (MIT)

The Java world-generation knowledge and the adapted low-level port under
`src/core/worldgen/cubiomes_port/` are derived from **cubiomes**, specifically
the `xpple/cubiomes` fork at commit
`d7321b4892b59efb08a704c233a8e34c44207bc9` (2026-12-03). The pinned upstream
snapshot is kept for provenance and review as the git submodule
`reference/cubiomes`; it is **not compiled or linked into the application**.

Since v0.3 the port's C sources are compiled as C++20 translation units
(`*.cpp`) so the project's own code is C++-primary. This is a language change
only; the port keeps the same C-style algorithms and, apart from the v0.3
footprint-only sampling + early-stop optimisation, the same results (verified
bit-identical for Java hits by tests).

- Upstream: <https://github.com/xpple/cubiomes>
- Original project: <https://github.com/Cubitect/cubiomes>
- License: MIT — Copyright (c) 2020 Cubitect; fork additions by xpple and contributors.
- Upstream license text: `reference/cubiomes/LICENSE` (also copied to
  `licenses/cubiomes-MIT.txt`).
- Local adaptation notes: `src/core/worldgen/cubiomes_port/PORT_NOTES.md`.

## cubiomes-bedrock — Bedrock port (MIT, vendored C, isolated DLL)

The Bedrock world generation (Swamp_Hut structure positions, swamp-biome gate
and biome map) uses **cubiomes-bedrock**, an MIT-licensed Bedrock Edition fork
of cubiomes.

| | |
|---|---|
| Upstream project | [FragrantResult186/cubiomes-bedrock](https://github.com/FragrantResult186/cubiomes-bedrock) — a Bedrock Edition fork of [Cubitect/cubiomes](https://github.com/Cubitect/cubiomes) |
| License | MIT — Copyright (c) 2020 Cubitect; the fork keeps the MIT license. Text: `src/core/worldgen/cubiomes_bedrock_port/LICENSE`, copied to `licenses/cubiomes-bedrock-MIT.txt` |
| Vendored snapshot | SlimeFinder `third_party/cubiomes-bedrock` at commit `240985950dea1decbce86fb866382bfd5f0ce31e` (2026-11-28). The upstream commit is not recorded in that snapshot; the snapshot is pinned by this commit. |
| Location | `src/core/worldgen/cubiomes_bedrock_port/` — 38 files (11 `.c`, 12 `.h`, 13 table headers, `LICENSE`, upstream `README.md`), copied **unmodified**; 0 local modifications to vendored files |
| Snapshot coverage | Bedrock 1.0–26.60 (`MC_26_60`, commented "preview 26.60.29" in upstream `biomes.h`); the 0.14–0.16 group is a WitchFinder-side `MC_1_0` proxy, not an upstream version |
| Build | Isolated C11 shared library **`WitchFinderBedrock.dll`** via `cmake/Bedrock.cmake`. It uses the same global C symbol names as the Java cubiomes port, so it cannot be linked into the same binary; only the eight `wf_bedrock_*` functions from `cubiomes_bedrock_api.h` are exported (`WINDOWS_EXPORT_ALL_SYMBOLS OFF`; `C_VISIBILITY_PRESET hidden` on other toolchains) |
| Files added by WitchFinder (outside the vendored tree) | `src/core/worldgen/cubiomes_bedrock_api.h/.c` (public C ABI + wrapper), `cmake/Bedrock.cmake`, `VENDORED.md` (file manifest / SHA-256 provenance), `TEST_VECTORS.md` (probe vectors) |

`reference/**` and `src/core/worldgen/cubiomes_bedrock_port/**` are marked
`linguist-vendored` in `.gitattributes`, so GitHub's language statistics exclude
the vendored C upstream and reflect the project's C++-primary code. The
vendoring details, upstream build quirk (`cave.c` is required even though the
upstream CMake list omits it) and file manifest are in
`src/core/worldgen/cubiomes_bedrock_port/VENDORED.md`. `tests/bedrock_coverage_probe.cpp`
and the QA tests are project code, not upstream.

## Qt 6

The desktop UI is built with Qt 6.11.2 (Qt Quick, Quick Controls 2, Quick
Layouts, Svg, Network, Core, Gui, Linguist tools). Qt is available under LGPLv3
/ GPLv3 / commercial licenses. Binary distributions of this application ship
Qt's dynamic libraries and QML modules; see `licenses/Qt-LGPLv3.txt` (which
incorporates `licenses/GPLv3.txt` by reference) and the Qt documentation for the
applicable terms.

## SlimeFinder UI adaptation

WitchFinder's QML page skeleton, theme/component conventions, several shared
QML components/icons and its **biome colour palette** (`biome_palette.cpp`,
including newer biome-id overrides) are adapted from **SlimeFinder** (same
author, PillerBean), which is distributed under PolyForm Noncommercial License
1.0.0. Only UI layout/visual code, generic widgets and the colour/name lookup
were reused. No SlimeFinder search, slime-pattern, cache, GPU or Bedrock
application logic is linked into WitchFinder. (The Bedrock world generation is
the independent MIT-licensed cubiomes-bedrock library described above; it is
vendored from SlimeFinder's `third_party` snapshot, but is not SlimeFinder
application logic.) The WitchFinder pages, purple theme, map, coverage solver
and placeholders are separate and are governed by this repository's `LICENSE`.

## Other

The PolyForm Noncommercial 1.0.0 license in `LICENSE` governs this repository's
original code. Required Notice:

> Copyright 2026 PillerBean (Guodong). WitchFinder — https://github.com/PillerBean/WitchFinder

Verification reference data: 11 low-Y reference points from the public README
of `M33Galaxy/LowYSwampHut` (external factual test vectors only; no code or
runtime dependency); Bedrock version history and mechanics from Minecraft Wiki
/ Mojira / Mojang's official version manifest as captured on 2026-12-17 — see
`docs/research/v0.3-versions-and-bedrock-mechanics.md` for sources and dates.
No Mojang / Microsoft code is included. Minecraft is a trademark of Mojang
Studios / Microsoft; this project is not affiliated with or endorsed by them.
