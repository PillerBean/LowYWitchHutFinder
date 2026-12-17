# ADR 0008: v0.3.1 精度升级 —— LowYSwampHut 精确档与 Bedrock pre-1.20.50 96 格限制

- 日期：2026-12-17（v0.3.1）
- 状态：已接受（v0.3.1；`fix/v0.3.1-map-controls`）
- 相关：[ADR 0005](0005-multi-version-range-and-biome-map.md)（v0.3.1 地图矩形 / 缩放修订）、
  [ADR 0006](0006-bedrock-coverage-and-dll-isolation.md)（96 模型落实 / 求解器）、
  [ADR 0007](0007-cpp-primary-and-port-language.md)（新增 vendored C 静态库）、
  [docs/research/v0.3.1-precision-and-map-fixes.md](../research/v0.3.1-precision-and-map-fixes.md)

## 背景

v0.3.0 发布后用户实机反馈：

1. **Java 精度**：26.3 等组仍只是 cubiomes 近似（11 点 8/11、#11 −9）；用户需要更精确的 Y，而不是只优化速度。
   上游 MIT 项目 **LowYSwampHutFinderBase 2.0.3**（M33Galaxy / SunnySlopes）已把「候选阶段 + 精确 footprint 高度 +
   含水层 / 雕刻层 + 真实群系门」做成可复用 C 内核，可按静态库原样 vendored。
2. **Bedrock 96 格**：v0.3.0 明确「pre-1.20.50 96 格未建模」；Mojira MCPE-102197 与 Wiki 给出了可实现的精确条件，
   继续不建模会让 1.16–1.17.41 / 1.18 / 1.19 在 D≥6 的覆盖数偏高。
3. **地图 / 控件**（另见 ADR 0005 的 v0.3.1 修订、本文只做决策记录）：地图是卡片中央方形而不是填满矩形；缩放没有
   绝对上 / 下限；模拟距离行重复 D、刻度错位。

约束：C++ 为主（ADR 0007）；Bedrock 上游 C 仍原样、DLL 隔离；不引入运行时联网 / JDK；不夸大精度；不把第三方 C
混入项目自有代码 / 语言统计；不改变 Bedrock 既有版本组（除 96 模型）；默认 26.4 仍必须是近似档。

## 决定

### A. Java 第三方精确档（LowYSwampHutFinderBase 2.0.3）

1. **Vendored** `M33Galaxy/LowYSwampHutFinderBase` @ `89df28b501c5adc7e9d62cbb2d593acee7caf427`（**2.0.3**；MIT，
   Copyright (c) 2026 **M33Galaxy, SunnySlopes**）到 `third_party/lowyswamphut/`：`src/` 17 个 `.c` + 24 个 `.h`/数据表
   （41 个上游源码文件）+ 上游 `README.md` + `LICENSE` + 本地 `VENDORED.md`（共 44 文件）；上游 `src/` / README / LICENSE
   **逐字节一致**，不改算法；不复制 `main.c` / `jni_bridge.c`。许可文本：`licenses/lowyswamphut-MIT.txt`（与上游 LICENSE 同 SHA-256）。
2. **构建与隔离**：`cmake/LowYSwampHut.cmake` 以 **C11** 编译为静态库 **`WitchFinderLowYSwampHut`**（17 TUs；MSVC
   `/W0 /fp:precise /source-charset:utf-8`，非 MSVC `-O2 -w -ffp-contract=off`）；**只链入 `witchfinder_core`**，
   不链入 `WitchFinderBedrock.dll`。`.gitattributes`：`third_party/lowyswamphut/** -text linguist-vendored`（保留原字节、排除
   语言统计；MIT 义务不变）。
3. **自动精确路由**：`lowyExactSupported(versionId)` 仅对 Java **0 = 26.3、1 = 26.2、2 = 1.21.6–26.1.2、3 = 1.21.5** 为真；
   `runSearch()` 在配置校验后自动调用 `runLowyExactSearch()`；其它组（**26.4 默认**、1.21.4、1.21–1.21.3）与全部 Bedrock 保持
   cubiomes 近似。版本映射（上游分支 / `pre_26_2` / `mc_1_18_2` / biome tree）：
   - `0,1 → V26_2_26_3`（pre_26_2=0, mc_1_18_2=0, **`biome_tree_262.h`**）；
   - `2,3 → V1_19_TO_26_1`（pre_26_2=1, mc_1_18_2=0, **`biome_tree_215.h`**）。
   **26.3 上游没有独立分支，沿用 26.2–26.3 参数树，文档 / UI 必须继续标「近似」**；上游 1.18.2 分支不使用。
4. **精确档语义**：阶段 1 完整 check（气候门 / 洞穴梯子 / 大陆性 / 含水层 floodedness，上游复现其 Java 产品 `SearchCoords.check()`）；
   阶段 2 精确 63 列 footprint 平均高度（`MOTION_BLOCKING_NO_LEAVES` / interpolated，整数截断）+ 含水层 / 灌水判定 + carver
   （Cave + Canyon，FEATURES 重扫）+ 真实 swamp 群系门（按 tree 切换）。命中 = `ok && avg_y ≤ threshold` 且原点在有效方块范围；
   仍按 `(Y,x,z)` 升序；`SearchHit::approxY` 字段沿用旧名但精确档下是 `avg_y`。**仅普通世界（Normal）**；上游其它 preset 不接入。
5. **不是官方 oracle**：无客户端 / 无头服务端对拍；证据为上游分层对拍 + 11 个公开参考点（26.2 上 **11/11**，Y 表见研究文档 §1.4）
   + core 测试。默认种子精确档命中 `(15008, −54, −2784)`（Y −54），26.4 近似仍 `(15008, −55, −2784)`。仍建议进游戏确认。
6. **UI / 桥接**：`QmlBridge` 增加 `javaExact`、`javaPrecisionHint`、`versionOptions[].exact`；搜索开始日志对精确档写
   「精确档 LowYSwampHut · 精确 Y ≤」；SearchPage 精确档徽标 / 提示、低 Y 卡与结果表「精确 Y」条件化；Help / LowY / MoreOptions /
   Settings 文案说明精确档范围与 26.3 例外（UI 代理落地；最终以源码 / 截图为准）。
7. **测试 / 性能**：`witchfinder_tests` **2479 checks**（+736；原 1743 全保留）；probe 134；CTest 2/2；UI 静态 73；UI smoke 52 场景 / 368 checks。
   QA benchmark 60 checks：默认范围精确档 best **0.144 s** / median **0.155 s** vs 近似 best 1.455 / median **1.574 s**（约 **10×**）；
   1/4/12 线程一致；取消 / 回调异常 / 非法配置已测；最终 QA §39–§53 为准。

### B. Bedrock pre-1.20.50 96 格水平限制（MCPE-102197）

1. **规则（精确并入覆盖谓词，非「有效半径 96」近似）**：对受影响组且 **D ≥ 6**，除 `24² ≤ d² ≤ Rout²` 与 chunk taxicab ≤ D−1 外，
   还要求小屋所在 chunk 的 **NW 中心 block**
   `ccx = floorDiv(hx,16)*16 + 7, ccz = floorDiv(hz,16)*16 + 7`
   到 AFK 整数中心 `(cx,cz)` 的欧氏距离 ≤ **96**（含端点）：`(ccx−cx)² + (ccz−cz)² ≤ 96²`。D=4 / D=5 不受影响；legacy 忽略 D 不受影响。
   依据：Mojira **MCPE-102197**（1.16.100.57–1.20.41 受影响，**1.20.50** 修复）+ Wiki / SlimeFinder 研究。
2. **版本组**：受影响的是 **`1.16–1.17.41`（index 7）、`1.18`（8）、`1.19`（9）** 整组（`bedrockGroupUsesPre12050HorizontalLimit`）；
   **`1.20–1.21.44`（10）保持现代模型**（1.20.50+ 无 96 条件），其中 **1.20–1.20.41 子集仍未建模**（文档 / hint 必须写明）；
   默认 `26.60–26.71` / 现代 26.x / legacy 不变；默认 D=4 不受影响。
3. **求解器**（`bedrock_coverage.*` / `bedrock_mechanics.*`）：`BedrockSpawnModel` 加 `pre12050HorizontalLimit`
   （`bedrockSpawnModel(legacy, D, flag)`；仅非 legacy 且 D≥6 生效）；覆盖谓词、单小屋 x 扫描、精确列扫描域（环 ∪ 96 圆盘）、
   候选生成（96 环 / 交点 / 方边 / taxicab 吸附）、簇大小（**cell 208**；origin 对最大轴距 207 = 2×96+15）、upper bound、covered 重算 / tie
   全部接入；`exactScanWorkBudget` 默认 **128,000,000**（v0.3.0 为 64M）；大簇仍是启发式、不保证全局最优；取消 / 确定性不变。
4. **Hint / 文档口径**：受影响组 D≥6 显示「chunk 中心(+7) 距玩家 ≤96 格限制已建模」；混合组 D≥6 仍显示
   「1.20.50 前 D≥6 的 96 格限制未建模」；1.16 组仍加「1.16.100 前为近似」；legacy「旧版忽略 D」保留。
   README / USAGE / 限制 / research 中的「96 格未建模」宽泛说法改为精确口径（三组已建模；混合组 1.20–1.20.41 未建模；D≤5 不影响）。
5. **验证**：probe **134 checks**（原 72 保留 + 62 新增，0 fail；`build-coverage/probe-v031.log`）：19 个定向 96 case；随机
   pre12050 615 cases（含 240 固定 D=8）+ chunk-edge origins 120 cases 对独立穷举 **0 mismatch**；heuristic-only 0 mismatch；
   单调性 120 cases / 0 violations / 9 strictly reduced；确定性与取消通过。受影响组覆盖数可能下降（更准、不再高估），默认 D=4 / 26.x 不变。

### C. 关联但不属本 ADR 的 UI 修复

地图矩形填充 / SlimeFinder 0.5–8 px/block 缩放限 / fit 感知上下限 / 缩放读数相对 fit / 「适配」完整范围 / 减号禁用；D 行与
4..12 刻度对齐；地图网格 48–128；见 ADR 0005 的「v0.3.1 修订」与 research §3。版本号 0.3.1；文档 / 截图 / QA 第四部分（§39–§53）同步。

## 备选方案与取舍

- **等上游支持 26.4 或自研精确引擎**：周期长；先接入 MIT 2.0.3 覆盖 4 个组（含用户反馈的 26.2/26.3），明确 26.4 仍近似，后续等上游 / 自研。
- **把 LowYSwampHut 转写为 C++ / 搬进 `src/core`**：失去「上游原样、可核对」；保留 C11 静态库、vendored + MIT + linguist-vendored，
  C++ 主体不变；Bedrock DLL 不受影响。
- **所有 Java 组强行走精确档**：26.4 / 1.21.4 / 1.21–1.21.3 上游不支持（尤其 26.4 缺 ice caves / distance fix）；强制只会错标精确。
- **把 26.3 当完全精确**：上游 `V26_2_26_3` 共用 btree262；保留精确引擎但标「近似」，等上游独立 26.3 参数。
- **用「有效外半径 96」近似 96 限制**：几何错误（96 是 chunk NW 中心 ±96 圆盘，且与球壳 / taxicab / 方形相交）；改为精确谓词 +
  求解器域 / 候选 / 聚类重构。
- **把 96 限制套到整个 1.20–1.21.44 组**：1.20.50+ 已修复，会低估现代版本；保持现代，明确 1.20–1.20.41 子集未建模；暂不拆组。
- **把 D=5 也纳入 96**：规则是 D≥6（Wiki/Mojira）；D=5 仍只走 D>4 球壳 + taxicab，口径冲突留待 BDS 实测。

## 后果

- 优点：4 个 Java 组（含 26.2 / 26.3 用户最常用）得到 11/11 精确档与约 10× 速度；默认 26.4 仍诚实标近似；Bedrock 三组
  D≥6 的 96 限制精确建模，覆盖更准且默认不受影响；许可 / 溯源清晰（MIT、VENDORED、licenses、notices）；C++ 主体 / DLL 隔离不变。
- 代价 / 风险：精确档依赖第三方 C（上游 2.0.3；26.3 共用参数树；仅 Normal；仅 11 点回归、无官方 oracle；1.18.2/1.19.2 carver 配置未本地
  验证）；精确组 / 近似组并存，用户可能误以为「全部精确」——UI / README / FAQ 必须明确默认 26.4 仍近似；96 仍无 BDS oracle；混合组
  1.20–1.20.41 子集未建模；D=5 口径冲突；大簇启发式；96 求解器更复杂（cell 208、128M 预算）；vendored C 增加仓库体积但不计语言统计；
  26.4 / 1.21.4 / 1.21–1.21.3 精确化留后续。
- 后续：等上游 26.4 / 26.3 独立树或自研；混合组拆出 1.20–1.20.41；BDS oracle（96 / gate / 覆盖）；D=5 实测；1.18.2/1.19.2 carver 配置；
  i18n 母语审校；QA §39–§53 最终数字与残余风险。
