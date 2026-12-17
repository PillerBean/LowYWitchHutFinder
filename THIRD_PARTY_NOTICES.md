# Third-Party Notices

WitchFinder is an independent application. It is not a fork of, nor does it
embed source code from, any existing witch-hut finder application. Its QML
interface layout and some shared visual components are adapted from the same
author's SlimeFinder project (see "SlimeFinder UI adaptation" below).

## cubiomes (algorithm reference; MIT)

The world-generation knowledge and the adapted low-level port under
`src/core/worldgen/cubiomes_port/` are derived from **cubiomes**, specifically the
`xpple/cubiomes` fork at commit
`d7321b4892b59efb08a704c233a8e34c44207bc9` (2026-12-03). The pinned upstream
snapshot is kept for provenance and review as the git submodule
`reference/cubiomes`; it is **not compiled or linked into the application**.

- Upstream: <https://github.com/xpple/cubiomes>
- Original project: <https://github.com/Cubitect/cubiomes>
- License: MIT — Copyright (c) 2020 Cubitect; fork additions by xpple and contributors.
- Upstream license text: `reference/cubiomes/LICENSE` (also copied to
  `licenses/cubiomes-MIT.txt`).

Local adaptation notes for the port are in
`src/core/worldgen/cubiomes_port/PORT_NOTES.md`.

## Qt 6

The desktop UI is built with Qt 6.11.2 (Qt Quick, Quick Controls 2, Quick
Layouts, Svg, Network, Core, Gui, Linguist tools). Qt is available under LGPLv3
/ GPLv3 / commercial licenses. Binary distributions of this application ship
Qt's dynamic libraries and QML modules; see `licenses/Qt-LGPLv3.txt` (which
incorporates `licenses/GPLv3.txt` by reference) and the Qt documentation for the
applicable terms.

## SlimeFinder UI adaptation

WitchFinder's QML page skeleton, theme/component conventions and several shared
QML components/icons are adapted from **SlimeFinder** (same author, PillerBean),
which is distributed under PolyForm Noncommercial License 1.0.0. Only UI
layout/visual code and generic widgets were reused; no SlimeFinder search,
slime-pattern, cache, GPU or Bedrock logic is linked into WitchFinder. The
WitchFinder pages, purple theme, map and placeholders are separate and are
governed by this repository's `LICENSE`.

## Other

The PolyForm Noncommercial 1.0.0 license in `LICENSE` governs this repository's
original code. Required Notice:

> Copyright 2026 PillerBean (Guodong). WitchFinder — https://github.com/PillerBean/WitchFinder
