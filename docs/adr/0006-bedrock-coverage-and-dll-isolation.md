# ADR 0006: Bedrock 版本组、刷怪球壳覆盖与独立 DLL 隔离（v0.3）

- 日期：2026-12-17
- 状态：已接受（v0.3.0 预览版）
- 相关：[ADR 0005](0005-multi-version-range-and-biome-map.md)、[ADR 0007](0007-cpp-primary-and-port-language.md)、
  `docs/research/v0.3-versions-and-bedrock-mechanics.md`（证据与开放风险）

## 背景

v0.2 只提供 Java 低 Y 查找，Bedrock 只是一个「基岩版暂未接入」的占位开关。v0.3 要求：

- Bedrock **0.14.0–26.71** 的所有存在女巫小屋的正式版，按群系算法分组（17 组）；
- 只做「**刷怪球壳内覆盖最多小屋的单个 AFK 中心**」，不做低 Y（Bedrock 没有 Java 的低 Y 机制）；
- 使用 cubiomes-bedrock 的真实结构位置与群系门；地图真实群系上色（ADR 0005）；
- 结构与群系数据必须可信，且不能把「大簇启发式」说成全局最优。

难点：**cubiomes-bedrock 上游是 C，且其全局 C 符号（`setupGenerator` / `applySeed` / `getBiomeAt` …）与本项目 Java cubiomes 端口
完全同名**——Java 端口在 v0.3 又改为 C++20 编译，两者不能链接进同一二进制。上游需要保持原样 vendored（MIT 溯源 / 可复核）；
同时用户希望 C++ 为主（ADR 0007）。

## 决定

1. **独立 Bedrock 端口 + 隔离 DLL**：
   - 把 cubiomes-bedrock（MIT；FragrantResult186/cubiomes-bedrock，fork 自 Cubitect/cubiomes）的 **38 个上游文件原样 vendored** 到
     `src/core/worldgen/cubiomes_bedrock_port/`（来源：SlimeFinder `third_party/cubiomes-bedrock` @ `240985950dea1decbce86fb866382bfd5f0ce31e`；
     详见 `VENDORED.md` / `TEST_VECTORS.md`）。**0 处本地修改**（含上游 CMake 漏列但必需的 `cave.c`）。
   - `cmake/Bedrock.cmake` 以 **C11** 编译为独立共享库 **`WitchFinderBedrock.dll`**（`WitchFinderBedrock` 目标）；`WINDOWS_EXPORT_ALL_SYMBOLS OFF`
     （MSVC）/ `-Wl,--exclude-all-symbols`（MinGW）/ hidden visibility，只导出 `cubiomes_bedrock_api.h` 的 **8 个 `wf_bedrock_*`** 函数。
   - 公共 ABI 在 `src/core/worldgen/cubiomes_bedrock_api.h`（纯 C11、不含 cubiomes 头）；`cubiomes_bedrock_api.c`（项目 C，唯一新增 C 文件）
     负责版本映射、创建 / 销毁 generator、结构位置、群系门、群系查询、biome 名等；`WfBedrockGen` 不是线程安全（每 worker 一个句柄；
     RNG 线程局部）；`wf_bedrock_destroy` 等安全约束见头文件。
   - `WitchFinderBedrock.dll` 放到 `build\bin\Release` 并复制到 exe / 测试旁；打包脚本复制到 `dist\WitchFinder\`；缺失 DLL 时
     `makeWorldGen` 返回 nullptr，Bedrock 搜索失败、地图回退紫色，但 Java 不受影响。
2. **Bedrock 17 个版本组**（`version_registry.*`，id 100–116，新→旧；默认 id 100 = `26.60–26.71`）：
   `26.60–26.71`（`MC_26_60`；26.71 最新正式版，2026-12-15；26.66 不存在）、`26.40–26.52`、`26.30–26.35`、`26.20–26.23`、
   `1.21.60–26.13`、`1.21.50–1.21.51`、`1.20–1.21.44`、`1.19`、`1.18`、`1.16–1.17.41`、`1.14`、`1.7–1.13`、`1.4–1.6`、`1.2`、
   `1.1`、`1.0`、`0.14–0.16`。修正：无 1.3 / 1.15；`1.2` 与 `1.14` 单独；`1.16–1.17.41`、`1.21.60–26.13`、`26.20–26.23`、
   `26.30–26.35`、`26.40–26.52` 的截止点；最高组 `26.60–26.71`。
   `approximate=true` 仅 `0.14–0.16`（群系 / 上色 / 门用 `MC_1_0` proxy）；`legacySpawn=true` **仅 1.14 及更早**（bedrockIndex 0–6 / ids 110–116）。
   `1.16–1.17.41` 及以后使用现代 D 模型；该组含 1.16.100 前旧半径近似（见第 5 条）。
3. **结构原点 / 群系门**：
   - `getStructurePos(Swamp_Hut)`：salt **14357617**、region 32 chunk、chunkRange 24、`BEDROCK_RANDOM`；返回 **chunk 中心 +8**
     （`x%16==8, z%16==8`），跨版本不变（26 版本 / 234 向量探针 `originDiffs=0`）。**不是 NW 角**；覆盖距离按此 feature position 计。
   - `isViableFeatureBiome(Swamp_Hut)` 仅 `swamp` / `swamp_hills`（**排除 `mangrove_swamp`**）。门结果随群系版本组变化。
   - 门的采样代际：`≤1.14`（含 0.14–0.16 proxy）用旧层 / block 坐标；`1.15–1.17.41` 用 1:4 采样；
     `≥1.18` 用 **1:4 y=79（≈ block y=316）的三维群系**。因此 **地图的 y=63 水平切片与 gate 可不同**（1.18 窗口实测 22/24 一致、
     2 个 gate 真 / 地表非 swamp、2 个反向）；门是 cubiomes-bedrock 口径，不是 BDS oracle。
4. **刷怪球壳模型（水平投影，忽略 Y）**：
   - 内半径固定 **24**；`legacySpawn`（仅 1.14 及更早）→ 外半径 54、忽略 D、无区块限制（**旧版近似**）；
   - 现代（1.16–1.17.41 起）：**D=4 → 24–44，无区块限制**；**D=5–12 → 24–128 且 chunk taxicab ≤ D−1**
     （`chunk = floorDiv(coord, 16)`；`|chunkX(hut)−chunkX(center)| + |chunkZ(hut)−chunkZ(center)| ≤ D−1`）。
   - D 范围 **4–12**，默认 **4**（游戏默认；单机高画质仅偶数，服务器 / 命令 4–12；UI 滑块提供 4–12）；D 由 `simDistanceForConfig` 夹紧。
   - 边界含入：`24² ≤ dx²+dz² ≤ Rout²`；整数计算，不用浮点。中心为有效搜索正方形内的整数方块坐标。
   - 覆盖计数：每个小屋按原点只计一次；满足距离 + taxicab 才计入；`count` = 覆盖数；`huts` = 覆盖小屋（按 `(x,z)` 升序；界面显示 dist）；
     `totalHuts` = 范围内通过门的小屋总数；`valid = count > 0`；**只输出一个方案**。
   - 并列规则：覆盖数最大者胜；仅严格更大才替换 → 并列保留确定性遍历首见者（簇按大小降序、`firstHut (x,z)` 升序；簇内精确扫描 x 升序
     再 z 升序；启发式候选升序 + 局部细化；输入顺序无关）。簇 = 原点 Chebyshev 距离 ≤ `2×Rout` 的连通分量。
   - 求解：小 / 中簇精确列扫描（共享 `exactScanWorkBudget = 64,000,000` 工作单元）；大簇确定性启发式候选 + 局部细化。
     **大簇不保证全局最优**；取消时返回部分最佳方案（调用方丢弃；`totalHuts` 不保留）。取消检查在扫描与覆盖阶段均进行。
5. **旧版 / 组内近似的诚实口径**：
   - legacy 仅 1.14 及更早（24–54，忽略 D）是粗近似：Mojira MCPE-95568 / 102197 显示 1.16.100.57 起已随模拟距离缩放，1.16.20–1.16.61
     实际可能 44 全距离；0.14–1.16.0.50 无可靠数据。`bedrock_mechanics.h` 的旧注释仍写「<1.18 legacy」——**以 registry `legacySpawn`
     与 `bedrockSpawnModel` 实际行为为准**（1.16–1.17.41 为现代 D 模型；该组含 pre-1.16.100 近似）。
   - **未建模**：1.20.50 前（1.16.100.57–1.20.41，含 1.18 / 1.19）D≥6 的 96 格水平限制（覆盖可能高估；D=4 不受影响）；
     D=5 口径冲突（本实现 D>4 → 128 + taxicab；`Mob spawning` 页写 D≥6；仅服务器 / 命令可设）；Y 高差 / 洞穴 / 地表名额 / 亮度 /
     真实刷怪 / 农场产出；+8 vs NW 角；±1 格整数化边界。
   - 组内近似：`26.60–26.65` ice caves 实验性（`MC_26_60` 已含）；`26.70/26.71` 无更新 enum 可独立验证；`26.40` dappled forest 实验性；
     `0.14–0.16` 用 `MC_1_0` proxy；`1.7–1.13` tall_birch 小差异；`1.16–1.17.41` 旧群系门。版本状态 2026-12-17 时点，时间敏感。
6. **UI / 交互**：Bedrock 选中时隐藏 Java「低 Y 查找 / 农场规划」，显示「球壳覆盖」、模拟距离滑块（D=4 默认、4–12、球壳提示）与
   「规则」入口（LowYConditionOverlay 切到 Bedrock 规则）；结果卡显示覆盖数、`totalHuts`、建议 AFK 中心 +「复制 /tp」、球壳 / D / taxicab
   行、覆盖小屋表（排名 / X,Z / 距 AFK / `/tp`）与选中条；地图绘制 AFK 中心、覆盖球壳环、覆盖小屋、搜索框；「聚焦覆盖方案」。
   `/tp` 的 Y 用 `~`（Bedrock 不估算 Y）；Java 行仍 `/tp X 估算Y Z`。种子 / 版本 / 范围 / D 变更清空当前结果；切换平台记住各自半径与版本。
7. **测试 / 溯源**：`tests/test_core.cpp`（1743 checks）覆盖 17 组、gate 向量、窗口 huts（84/149/111/133/172）、spawn 模型、覆盖边界、
   runSearch 管线、取消、线程一致；`tests/bedrock_coverage_probe.cpp`（72 checks）覆盖单 / 多小屋边界、tie-break、启发式 vs 精确、取消、
   合成性能；`VENDORED.md` 记录源文件 SHA-256；许可证文本在 `licenses/cubiomes-bedrock-MIT.txt` 与 port `LICENSE`。

## 备选方案与取舍

- **把 Bedrock 上游静态链接进 core**：全局 C 符号与 Java 端口（C++ 编译后仍保留同名 C 符号）冲突；放弃。
- **重写 / 翻译 cubiomes-bedrock 为 C++**：工作量大、难以证明等价；保留上游原样 C 更能溯源；以 DLL 隔离 + 薄 C ABI 解决冲突。
- **继续只做 <1.18 legacy 24–54**：与 Mojira 证据冲突（1.16.100 起已随 D 变化）；改为 1.16–1.17.41 现代 + legacy ≤1.14，
  并对 1.16 早期 / 96 格 / D=5 保留近似说明。
- **默认 D=8**（早期契约草稿）：非游戏默认，覆盖更乐观；改为默认 **4**（游戏默认），D=8 仅作可选项 / benchmark 对照。
- **不做单方案，输出 top-N**：范围 / 性能 / 界面复杂度高；v0.3 只输出覆盖最大单方案（并列规则见上）。
- **把覆盖「最大」当作全局最优承诺**：大簇为启发式、exact 预算有限；文档 / UI 措辞保留「启发式、不保证全局最优」。
- **不使用真实群系门 / 位置，仅 UI 模拟**：不符合「真实可用」要求；采用 cubiomes-bedrock，并明确非 BDS oracle。

## 后果

- 优点：Bedrock 成为真实可用的第二条搜索线；结构位置 / 群系门有上游依据；覆盖结果给出可操作的 AFK 中心与覆盖小屋；
  版本切换与 Java 完全对称；DLL 隔离解决符号冲突，许可证 / 溯源清晰；Java 路径不受 Bedrock 依赖影响（DLL 缺失时仍可用）。
- 代价 / 风险：多一个 DLL 运行依赖（缺失 → Bedrock 失败 / 地图 fallback）；覆盖模型为几何近似，且 legacy / 96 格 / D=5 / 组内版本
  有已知近似；大簇启发式不保证最优；无 BDS oracle / 真实 AFK 实测；`coverage.totalHuts` 取消后不保留；`bedrock_mechanics.h` 注释滞后；
  上游 26.70 / 26.71 无独立 enum；覆盖求解在极端密集簇可能变慢（probe 有性能 case，但未做任意输入保证）。
- 后续：BDS oracle 对拍（位置 / gate / 真实生成 / 刷怪）、按 1.16.100 的细粒度 era、pre-1.20.50 96 格、D=5 实测、大簇更优求解、
  Y / 洞穴 / 地表名额 / 农场效率建模；确认 26.4.1 / 27.0 后更新 Bedrock enum 与版本表。

## v0.3.1 修订（2026-12-17 晚，pre-1.20.50 96 格模型）

- **旧限制已部分落实**：v0.3.0「pre-1.20.50 96 格未建模」→ v0.3.1 对 **1.16–1.17.41（index 7）、1.18（8）、1.19（9）** 在 **D≥6** 时
  精确建模 MCPE-102197：小屋 chunk NW 中心 block `(floorDiv(x,16)*16+7, floorDiv(z,16)*16+7)` 距 AFK 整数中心欧氏距离 ≤ **96**（含端点），
  与 `24–128` 球壳 + chunk taxicab ≤ D−1 同时成立才覆盖。`BedrockSpawnModel.pre12050HorizontalLimit`（`bedrockSpawnModel(legacy,D,flag)`）；
  D=4/5、legacy、现代 26.x 不受影响。
- **混合组**：`1.20–1.21.44`（index 10）保持现代模型（1.20.50+ 无 96 条件）；其中 **1.20–1.20.41 子集仍未建模**（不拆组），
  hint、README、USAGE、限制、research 均写明；`bedrockSpawnHint` 对 idx 10 D≥6 仍显示未建模，对 idx 7–9 D≥6 显示「已建模」。
- **求解器**：96 条件进入 cover predicate；单小屋 x 扫描、精确列扫描域（环 ∪ 96 圆盘）、候选（96 环 / 交点 / 方边 / taxicab 吸附）、
  簇大小 **≤208**（origin 对最大轴距 207 = 2×96+15）、upper bound、covered 重算 / tie；`exactScanWorkBudget` 默认 **128,000,000**
  （原 64M）；大簇仍为启发式、不保证最优；取消 / 确定性规则不变。
- **验证**：probe **134 checks**（原 72 + 62，0 fail）：19 定向 96 case；随机 pre12050 **615** cases（含 240 固定 D=8）+ chunk-edge 120
  cases 对独立穷举 0 mismatch；单调性 120 / 0 violations / 9 strictly reduced；默认 26.60 / D=4 结果不变；受影响组覆盖可能下降（更准）。
  详见 [ADR 0008](0008-v031-exact-tier-and-pre12050-limit.md) 与 `docs/research/v0.3.1-precision-and-map-fixes.md`。
