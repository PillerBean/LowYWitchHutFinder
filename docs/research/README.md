# Research records (v0.3)

This folder keeps the v0.3 research / evidence behind the version tables, Bedrock
worldgen checks and the coverage model. It is **not** the user manual; the
normative product docs are the repository README, [`../USAGE.md`](../USAGE.md),
[`../architecture.md`](../architecture.md), [`../verification.md`](../verification.md)
and the QA report.

| File | Status | What it is |
|---|---|---|
| [`v0.3-versions-and-bedrock-mechanics.md`](v0.3-versions-and-bedrock-mechanics.md) | **Final research record** (2026-12-17 19:20; updated with final decisions) | Java 1.21+ 7 biome groups; Bedrock 0.14.0–26.71 17 groups; official release lists (2026-12-17); Bedrock `Swamp_Hut` positions / biome-gate probe (234 vectors, gate flips, window counts); spawn-shell geometry and coverage definition; README-ready facts; open risks. §0.1–§0.3 correct the earlier stale labels (Java latest **26.4**, not 26.3; Bedrock latest **26.71**, 26.66 does not exist). |
| [`v0.3-contract-draft.md`](v0.3-contract-draft.md) | **Internal draft — superseded / historical** | Early v0.3 design contract. Its labels (26.3 default, 26.60–26.66, 1.16–1.17.30, 1.20–1.21 …) and default D=8 are obsolete; see the banner at the top of that file. Kept only to record the design history and because old source comments still mention it. |

## Final adopted facts (short)

- **Java 7 groups** (new→old): `26.4` (**default**), `26.3`, `26.2`, `1.21.6–26.1.2`, `1.21.5`, `1.21.4`, `1.21–1.21.3`.
  26.4.1 was RC/snapshot only on 2026-12-17 and is not included.
- **Bedrock 17 groups** (new→old): `26.60–26.71` (**default**), `26.40–26.52`, `26.30–26.35`, `26.20–26.23`,
  `1.21.60–26.13`, `1.21.50–1.21.51`, `1.20–1.21.44`, `1.19`, `1.18`, `1.16–1.17.41`, `1.14`, `1.7–1.13`,
  `1.4–1.6`, `1.2`, `1.1`, `1.0`, `0.14–0.16` (approximate; `MC_1_0` proxy). No 1.3, no 1.15, no 26.66.
- **Final spawn model**: inner 24; legacy **only 1.14 and older** → 24–54 (approximate, D ignored);
  modern **1.16–1.17.41 and newer** → D=4: 24–44; D>4: 24–128 with chunk taxicab ≤ D−1; **default D=4** (range 4–12);
  1.16–1.17.41 includes a pre-1.16.100 approximation; pre-1.20.50 96-block limit and D=5 ambiguity are not modelled.
- **Coverage**: single plan — max covered hut origins; AFK center inside the effective square; `24 ≤ d ≤ Rout`;
  chunk taxicab when D>4; `totalHuts`; deterministic tie-break; small/medium clusters exact, large clusters heuristic
  (not proven globally optimal; exact-scan work budget 64M).
- **Structure origin**: `getStructurePos` → chunk centre **+8**; gate only `swamp` / `swamp_hills`, excluding
  `mangrove_swamp`; ≥1.18 gate samples 1:4 y=79 (≈ block y=316) 3D biome, while the map samples y=63 — these can differ.
- **Sources**: Mojang `version_manifest_v2.json`, Minecraft Wiki Java/Bedrock version history, Simulation distance /
  Mob spawning / Swamp Hut pages, Mojira MCPE-79359 / MCPE-95568 / MCPE-102197 (all captured 2026-12-17); local
  `reference/cubiomes`, SlimeFinder's `third_party/cubiomes-bedrock`, and probe artifacts under `build-research/`.
- **Final decisions / consequences**: [ADR 0005–0007](../adr/), [`../architecture.md`](../architecture.md),
  [`../verification.md`](../verification.md); QA numbers: `docs/qa-report.md` §23–§38.

> Version facts are time-sensitive (Java 26.4 released 2026-12-08; Bedrock 26.71 released 2026-12-15; Java 26.4.1 and
> Bedrock 27.0 were not release versions on 2026-12-17). Re-check the official manifest / Wiki before a later release.
