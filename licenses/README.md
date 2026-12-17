# License files

This directory collects the third-party license texts referenced by WitchFinder
v0.3.0. The project's own license is [`../LICENSE`](../LICENSE) (PolyForm
Noncommercial 1.0.0).

| File | Applies to | Notes |
|---|---|---|
| [`cubiomes-MIT.txt`](cubiomes-MIT.txt) | Java cubiomes port (`src/core/worldgen/cubiomes_port/`) | MIT, Copyright (c) 2020 Cubitect; `xpple/cubiomes` fork @ `d7321b4892b59efb08a704c233a8e34c44207bc9`; compiled as C++20 since v0.3 |
| [`cubiomes-bedrock-MIT.txt`](cubiomes-bedrock-MIT.txt) | Bedrock cubiomes port (`src/core/worldgen/cubiomes_bedrock_port/` → `WitchFinderBedrock.dll`) | MIT, Copyright (c) 2020 Cubitect; upstream `FragrantResult186/cubiomes-bedrock`; vendored via SlimeFinder snapshot `240985950dea1decbce86fb866382bfd5f0ce31e`; 38 files unmodified. See `src/core/worldgen/cubiomes_bedrock_port/VENDORED.md` |
| [`Qt-LGPLv3.txt`](Qt-LGPLv3.txt) | Qt 6.11.2 (Quick, QuickControls2, QuickLayouts, Svg, Network, Core, Gui, Linguist) | LGPLv3 text; incorporates `GPLv3.txt` by reference. Qt is also available under GPLv3 / commercial terms |
| [`GPLv3.txt`](GPLv3.txt) | Referenced by `Qt-LGPLv3.txt` | GNU GPL v3 |

Also see:

- [`../THIRD_PARTY_NOTICES.md`](../THIRD_PARTY_NOTICES.md) — full attribution,
  vendoring provenance and SlimeFinder UI/palette adaptation statement.
- `../src/core/worldgen/cubiomes_port/PORT_NOTES.md` — Java port notes.
- `../src/core/worldgen/cubiomes_bedrock_port/LICENSE` — upstream license text
  as vendored (identical to `cubiomes-bedrock-MIT.txt`).
- `../docs/research/v0.3-versions-and-bedrock-mechanics.md` — research record
  (version history / Wiki / Mojira / official manifest sources; no third-party
  code is included from those sources).

The binary portable package includes this directory so the MIT / LGPL texts
travel with the Qt libraries and the two cubiomes ports.
