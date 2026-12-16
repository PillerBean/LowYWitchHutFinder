# Third-Party Notices

LowYWitchHutFinder is an independent application. It is not a fork of, nor does it
embed source code from, any existing witch-hut finder application.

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

The desktop UI is built with Qt 6.11.2 (Widgets, Core, Gui, Linguist tools). Qt is
available under LGPLv3 / GPLv3 / commercial licenses. Binary distributions of this
application ship Qt's dynamic libraries; see `licenses/Qt-LGPLv3.txt` (which
incorporates `licenses/GPLv3.txt` by reference) and the Qt documentation for the
applicable terms.

## Other

The PolyForm Noncommercial 1.0.0 license in `LICENSE` governs this repository's
original code. Required Notice:

> Copyright 2026 PillerBean (Guodong). LowYWitchHutFinder — https://github.com/PillerBean/LowYWitchHutFinder
