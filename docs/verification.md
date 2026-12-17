# 验证记录（WitchFinder v0.3.0）

> 适用版本：**WitchFinder v0.3.0 预览版**（已合并到 `main`、打 `v0.3.0` 标签、未上传 GitHub Release 资产；2026-12-17）。
> **v0.3 QA 见 `docs/qa-report.md` 第三部分（§23–§38）**；该报告同时保留 v0.1（§1–§11）与 v0.2（§12–§22）历史实测。
> 本文是验证口径与 QA 摘要，精确数字、原始命令与 QA 未覆盖项以 QA 报告第三部分为准。v0.3 仍是**近似模式**：Java 估算 Y 无官方
> 26.4 oracle / 真实生成对拍；Bedrock 结构 / 群系门来自 cubiomes-bedrock（非 BDS oracle），覆盖是水平球壳几何模型（大簇启发式）。

## 1. 结论摘要

| 验证项 | 结果（2026-12-17 晚，QA §23–§38） |
|---|---|
| 核心 `witchfinder_tests` | **通过**：**1743 checks**、exit 0（最新 CTest 1.52 s）；Java 26.4 11 点 / 早退 / 版本 / 范围 / Bedrock / 覆盖 / SearchJob 全通过（§27） |
| CTest | **2/2 通过**：`witchfinder_core_tests` 1.52 s + `witchfinder_bedrock_coverage_probe` 2.87 s（**72 checks**、0 fail；总 4.40 s）（§27） |
| 版本组 | **24 组 = 7 Java + 17 Bedrock**；默认 Java 26.4（id 6）/ Bedrock 26.60–26.71（id 100）；1.21.6–26.1.2、1.16–1.17.41 等新 label；`26.4` / `26.71` 事实修正；26.66 不存在（§25） |
| Java 26.4 精度 | 与 v0.2 一致：exact **8/11**、within1 **10/11**、within10 **11/11**、#11 **−9**；已知种子 `(15008, −55, −2784)`；`123456789` 0 命中；33-hit patch；1/4/12 线程一致（§27） |
| 早退 / 等价性 | 11 点 early==exact；命中精确；非命中返回 −39；扫描窗口 10 swamp 候选（1 hit / 9 early）+ 20,000 区域探测 6 组各 265 候选 / 1 hit / 264 early，**0 mismatch**；`early(320)==exact` 全部（§27） |
| 范围 / 世界边界 | 默认 0/0/R=262,144 → ±262,144、区域 −512..512、**1,050,625 区域**；Java 上限 → 13,733,027,344；Java 上限 + 角落 → 3,433,374,025；Bedrock 上限 → 67,125,249；`abs(dx) ≤ R` 含、`R−1` 不含（R=100 vs 99）；候选只在裁剪后的方块范围查询（§26） |
| Bedrock 结构 / 门 | seed 12345 reg(−61,−31)→(−30984,−15752)（1.18+ 组 viable；1.16–1.17.41 与 legacy gate=0）；5 seed 窗口 huts = **84/149/111/133/172**；1.18-only 向量 / 1.19+ gate 翻转；1.16–1.17.41 现代 spawn 但旧 biome gate；legacy-spawn 仅 ids 110–116（§28） |
| Bedrock 覆盖 | 18 个单小屋边界 case 全过（负 chunk −112 有效 / −128 无效、taxicab、tie-break）；重复 origin 折叠、双小屋 count=2、输入顺序无关；D=4/D=8/D=12 模型；默认 r=262,144 seed 12345：**8,110 huts**（D=4 覆盖 1、AFK (−262144,142678)；D=8 覆盖 2、AFK (−79984,−12000)）；r=30,000 D=8：99 huts、覆盖 1、AFK (−4896,−29888)（§29） |
| 性能（benchmark） | **45 checks PASS**；Java 26.4 默认 1,050,625 区域 12T：best **1.418 s** / median **1.499 s**（v0.2 4.834 s → 约 **3.2×**）；no-hit median 1.550 s；160,000 区域 1/4/12T = 1.412 / 0.414 / 0.222 s；tiny 0.001–0.002 s；Bedrock 默认范围约 0.66–0.69 s（~1.5–1.6 M 区域/s）（§30） |
| i18n | **597 条 × 3**（简中 / 繁中 / en）；`test_i18n.ps1` **25/25 checks 全 PASS**（build / dist `.qm` 与新鲜 lrelease 字节一致，见 §31） |
| UI 静态审阅 | **51 checks PASS**：`backend.*` / 信号、GitHub-only、占位透明、Java `outcome.hits` / Bedrock `outcome.coverage`、`tpOfRow`/`copyRow`/`copyAfkCenter`、23 env hooks、`RESET_SETTINGS`、版本 0.3.0（§32） |
| UI env smoke | **42 场景**（含 Bedrock 覆盖 / 版本 / 自定义范围 / 非法半径 / dark Bedrock）：**298 checks 全 PASS、42/42 场景 exit 0**（stderr 空、截图有效且两两不同；最终 build） |
| 打包验证 | **通过**：QA 独立解压最终 zip（1,438 文件）→ 12 场景 / **87 checks 全 PASS**；README / CHANGELOG / USAGE / 许可 / 11 张图与仓库根一致；i18n 25/25；zip 大小 / SHA-256 见 §34 与发布附件 |
| 阻断性缺陷 | 当前覆盖范围内**未发现应用逻辑级阻断缺陷**；残余风险见 §35–§36 |
| 发布建议 | **建议发布 v0.3.0**（保持近似声明与 Bedrock 模型 caveats；不写「精确 / BDS 实测一致 / 全机器 100% 稳定」） |

> **v0.3 仍是近似模式。** 上述「通过」只表示符合本文件 / QA 的近似口径与公开参考点，不代表与官方 26.4 或 BDS 的真实生成逐例一致。
> Java 精度与 v0.2 相同（未提高）；Bedrock 覆盖是模型，不是游戏实测。

## 2. 验证口径

1. **版本事实**：Mojang 官方 `version_manifest_v2.json`（2026-12-17）与 Minecraft Wiki Java / Bedrock 版本史、Simulation distance / Mob spawning /
   Swamp Hut、Mojira MCPE-79359 / MCPE-95568 / MCPE-102197；完整记录见 [docs/research/](research/v0.3-versions-and-bedrock-mechanics.md)。时点数据。
2. **Java 准确度（沿用 v0.1/v0.2）**：11 个公开参考点位置 / 群系 / 估算 Y 误差；26.4 已知种子 / 无命中 / 33-hit patch / 线程一致；早退与精确等价。
3. **范围**：`effectiveSearchBounds` 含边界 / 裁剪；区域推导 / 区域数；上限 / 校验；边界含入（R=100 vs 99）；候选范围过滤与 `processed` 一致。
4. **Bedrock**：17 组映射 / 默认 / `legacySpawn` / `approximate`；结构位置不变性；gate 向量与门翻转；窗口 huts 计数；spawn 模型；
   覆盖定义 / 边界 / tie-break / 重复 / 取消 / runSearch 管线；线程一致。
5. **性能**：QA `benchmark.ps1`（45 checks）；同机有并行构建 / 截图、未绑核，仅本机参考；与 v0.2 读数只作量级对照（默认区域数不同）。
6. **i18n / UI / 打包**：597 条 × 3 的全量结构 / 加载；42 场景 env 钩子截图矩阵；51 checks 静态审阅；最终 zip 独立解压复跑；
   CUA 不可用 → 无真实鼠标键盘输入级回归（见 §8）。
7. **不夸大**：Java 不准、BDS 不测、大簇启发式、legacy / 96 格 / D=5 等未建模；AMD 退出规避非根治；不写 100% 稳定。

## 3. 版本事实与版本组（QA §25）

- **Java**：官方 manifest `latest.release=26.4`（2026-12-08）；26.4.1 当时仅 RC/snapshot → 不列入；1.21+ 的 18 个正式版 → **7 组**：
  `26.4`（**默认**，id 6，`MC_26_4` / btree264 / ice caves / MC-262252 距离修复）、`26.3`（`MC_26_3` / btree263 / dappled forest）、
  `26.2`（`MC_26_2` / btree262 / sulfur caves）、`1.21.6–26.1.2`（`MC_26_1` / btree215；含 1.21.11、26.1、26.1.1、26.1.2）、
  `1.21.5`（`MC_1_21_5` / btree215）、`1.21.4`（`MC_1_21_4` / btree21wd / pale garden）、`1.21–1.21.3`（`MC_1_21_3` / btree20）。
- **Bedrock**：最新正式 26.71（2026-12-15）；**26.66 不存在**（重定向）；无 1.3 / 1.15；17 组（ids 100–116，新→旧）：`26.60–26.71`（**默认**，
  `MC_26_60`）、`26.40–26.52`、`26.30–26.35`、`26.20–26.23`、`1.21.60–26.13`、`1.21.50–1.21.51`、`1.20–1.21.44`、`1.19`、`1.18`、
  `1.16–1.17.41`、`1.14`、`1.7–1.13`、`1.4–1.6`、`1.2`、`1.1`、`1.0`、`0.14–0.16`。
- `approximate=true` 仅 0.14–0.16；`legacySpawn=true` 仅 ids 110–116（bedrockIndex 0..6，即 1.14 及更早）；1.16–1.17.41 为现代 D 模型（含
  pre-1.16.100 近似 + 旧 gate）。
- `defaultVersionId(Java)=6`、`defaultVersionId(Bedrock)=100`；`makeWorldGen` 对错平台 / 未知 versionId 返回 nullptr；`validateSearchConfig`
  拒绝未知 / 跨平台 versionId（未知 9999、Java+104、Bedrock+6 均拒绝；Bedrock+100 通过）。测试锁定 7 组 mc 映射、默认、`versionOptions`。
- 研究记录保留修正证据与开放风险（时间敏感：26.4.1 / 27.0 / 新 Bedrock enum）；`v0.3-contract-draft.md` 已标为过期内部草稿。

## 4. 范围 / 世界边界（QA §26）

| 场景（中心 / 半径） | 有效方块范围（含端点） | 区域范围 | 区域数（实测） |
|---|---|---|---:|
| 默认 0/0 · R=262,144 | [−262,144, 262,144]²（边长 524,289） | −512..512 × −512..512 | **1,050,625** |
| Java 输入上限 30,000,000（中心 0/0） | ±29,999,984 | −58594..58593² | 13,733,027,344 |
| Java 上限 + 角落中心 (−29,999,984, 29,999,984) | [−29,999,984, 16] × [−16, 29,999,984] | −58594..0 × −1..58593 | 3,433,374,025 |
| Bedrock 输入上限 2,097,152（中心 0/0） | ±2,097,152 | −4096..4096² | 67,125,249 |
| 中心 (29,999,984, −29,999,984) · R=100 | [29,999,884, 29,999,984] × [−29,999,984, −29,999,884] | 1×1 | 1 |
| 中心 (29,998,984, 0) · R=5,000 | [29,993,984, 29,999,984] × [−5,000, 5,000] | 58582..58593 × −10..9 | 240 |
| 中心 (15008, −2784) · R=0 | 单点 | 29×−6 | 1 |

- `computeRegionBounds` 用 floorDiv（负数向下取整）；`countRegions({−1..0,−1..0})=4`。
- 校验拒绝：中心越界、`radius<0`、Java >30,000,000、Bedrock >2,097,152、未知 / 跨平台 versionId、未知 platform、`lowY∉[−64,320]`、
  `threads<0`、`bedrockSimDistance∉[4,12]`；合法边界（r=0、阈值 −64/320、sim 4/12、threads 0/3、中心恰在边境）接受。`simDistanceForConfig` 夹 4..12。
- **边界含入实测**（已知 hit 15008/−2784）：中心 (14908,−2784) R=100 → 1 hit；R=99 → 0；中心 (15108,−2784) R=100 → hit；R=99 → 0；
  z 方向 / corner 贴边同理；每个 case 核对 `regionCount` 与 `processed`。
- 候选原点在有效范围外时不查询群系 / 地形（只计 processed）；`processed == totalRegions`；QA 锁定 `processed=1,050,625` 等。
- 反例锁定：范围（blocks）外 1 格原点不计；`regionCount` 与 `effectiveSearchBounds` 用 int64；超上限 / 空范围返回 InvalidConfiguration 或 UI 阻止。
- 超上限半径实拍核对：输入 Java r=30,000,001 + 种子 → 红色「半径超出当前平台上限：30,000,000 格。」、范围卡「搜索范围参数无效」、底部
  「半径超出上限 · 当前上限 30,000,000 格」，开始按钮禁用；**无「已自动裁剪」并存**（smoke-41）。无种子空态下曾先显示裁剪提示（空种子优先）。
  已排除该 UI 小项（QA §35.2）。

## 5. Java 26.4：11 点、早退与性能（QA §27、§30）

**11 点**（公开参考 `M33Galaxy/LowYSwampHut` README §4.2；26.4 复测与 26.3 旧参考一致；参考 Y 非官方 oracle）：

| # | X | Z | 朝向 / footprint | 参考 Y | 估算 Y | 偏差 |
|---|---|---|---|---|---|---|
| 1 | −18740992 | −18206128 | 东 / 9×7 | −54 | −55 | −1 |
| 2 | 15008 | −2784 | 东 / 9×7 | −54 | −55 | −1 |
| 3 | 7652592 | −26905808 | 西 / 9×7 | −43 | −43 | 0 |
| 4 | −12547840 | 13669712 | 北 / 7×9 | −43 | −43 | 0 |
| 5 | 8248000 | 17264960 | 南 / 7×9 | −44 | −44 | 0 |
| 6 | 12008512 | −681920 | 东 / 9×7 | −47 | −47 | 0 |
| 7 | −27133216 | 20324032 | 南 / 7×9 | −46 | −46 | 0 |
| 8 | 29190240 | −12559360 | 南 / 7×9 | −53 | −53 | 0 |
| 9 | 14535024 | −18059072 | 南 / 7×9 | −47 | −47 | 0 |
| 10 | −13654720 | −21911344 | 西 / 9×7 | −53 | −53 | 0 |
| 11 | −18756416 | 6244480 | 西 / 9×7 | −43 | −52 | −9 |

- 位置 11/11、群系 11/11；**exact 8/11、within1 10/11、within10 11/11**；平均绝对偏差 1.0；最大 −9（#11）。逐点估算值
  `[−55,−55,−43,−43,−44,−47,−46,−53,−47,−53,−52]`；每个点 centre=hit / r=0 端到端均命中；邻居区域 0 命中。
- 7 个 Java 组在 reg(29,−6) 均给出 `(15008,−2784)`、viable、exact −55、`early(−40)==exact`、`biomeAt(+4,63)=swamp`；`javaMc` 与 registry 一一对应。
- **早退**：11 个命中点 early==exact；`INT_MAX` 与 exact 相等；扫描 rx 24..34 × rz −12..0：10 个 swamp 候选、1 hit、9 个非 hit 触发早退、**0 mismatch**；
  更宽 20,000 区域探测 6 组各 265 候选 / 1 hit / 264 早退 / 0 mismatch；`early(320)==exact` 全部候选。
- 小范围：centre 0、R=102,400（regions −200..200，**160,801 区域**）→ 1 hit、0.25 s；no-hit 123456789 → 0 hit；全处理。
- 一致性 patch：centre 0、R=10,239（regions −20..19、1,600 区域）、threshold 320 → 1/4/12 线程各 33 hits、集合+顺序一致；1/4/12T 0.034 / 0.011 / 0.010 s。
- 取消 / SearchJob：预取消 processed=0；运行中取消 `cancel→wait≈0`、cancelled、processed<total；takeOutcome 一次；重启无旧结果；析构 join；
  非法配置 → InvalidConfiguration(3)、total=0、无崩溃。
- **性能（§30，45 checks）**：Java 26.4 默认 1,050,625 区域 12T ×3：**1.418 / 1.503 / 1.499 s**（best 1.418、median **1.499 s**；
  v0.2 中位 4.834 s → 约 **3.2×**）；no-hit 1.553 / 1.550 / 1.401 s（best 1.401、median 1.550）；160,000 区域 1/4/12T 1.412 / 0.414 / 0.222 s；
  1,600 区域 33-hit patch 0.034 / 0.011 / 0.010 s；tiny 0.002 / 0.001 / 0.001 s（无 100 ms tick 下限）。
- 吞吐 / 耗时只本机参考（同机有并行构建 / 截图、未绑核）；v0.2 与 v0.3 默认区域数不同（1,048,576 → 1,050,625），按各自实际区域数比较。
- **未改精度**：无官方 26.4 oracle / 真实生成对拍；不含 carver / 含水层 / 真实结构；不保证生成。

## 6. Bedrock：适配器、结构向量、门（QA §28）

- `bedrockRuntimeAvailable()==true`（DLL 位于 exe 旁；CMake POST_BUILD 复制）。
- **结构原点**：`getStructurePos` = chunk 中心 +8；跨 17 组 / 测试组不变。seed 12345：reg(−61,−31)→**(−30984,−15752)**；reg(−22,−1)→(−11256,−488)；
  reg(−23,−9)→(−11480,−4376)；reg(0,0)→(104,56)；reg(−1,−32)→(−504,−16248)。
- **群系门**：仅 swamp / swamp_hills；1.16–1.17.41 与 1.14 及更早用旧采样（1:4 或 block），1.18+ 用 1:4 y=79（≈block 316）三维群系。实测（seed 12345）：
  - reg(−61,−31)：ids 100..108 gate=1、biomeAt(origin,63)=swamp；ids 109..112 gate=0 / deep_lukewarm_ocean；ids 113..116 gate=0 / deep_ocean；
  - reg(−23,−9)：**仅 id 108（1.18）gate=1 / swamp**；ids 100..107 gate=0 / savanna；ids 109、110..116 gate=0 / forest（1.19 mangrove 引入 → 门翻转）；
  - reg(−22,−1)：ids 100..108 gate=1；ids 109..116 gate=0 / desert；reg(0,0)：所有组 gate=0。
- **窗口扫描**（rx −80..79、rz −40..39 = 12,800 区域，v104）：seed → huts：**12345→84、0→149、1→111、42→133、987654321→172**；并锁定各 seed 的 scan-first / 字典序首。
- 小方形：centre 0、R=16,384（4,225 区域）seed 12345 → 25 huts（v104）/ 33（v108，1.18）/ 25（v107，1.19）——与版本门差异一致。
- 4 个版本组结构位置的 234 向量探针（研究）`originDiffs=0`；结构位置跨版本一致、门随群系版本变化。

## 7. Bedrock 球壳模型与覆盖求解（QA §29）

- 模型（`bedrockSpawnModel`）：内 24；legacy（仅 1.14 及更早）→ 24–54、忽略 D；现代 D=4 → 24–44；D=5..12 → 24–128 且 chunk taxicab ≤ D−1。
  默认 D=4；`simDistanceForConfig` 夹 4..12。`bedrock_mechanics.h` 旧注释（<1.18）为文档遗留，以实现 / registry 为准。
- **单小屋边界 18 case 全过**（D8 / D4 / legacy）：d=24 含、23 不含；D4 44 含 / 45 不含；legacy 54 含 / 55 不含；D8 x=112 含 / x=128 不含、
  x=−112 含 / x=−111 含 / x=−128 不含；z=−112 含 / z=−128 不含；x=−112,z=15 含、z=−1 不含（taxicab 7+1>7）；wide bounds 单小屋首解
  D8 (−112,0)、D4 (−44,0)、legacy (−54,0)。
- 空输入 → invalid、count=0、center=bounds.min；单小屋无法覆盖 → invalid；重复 origin 折叠但 totalHuts 保留；双小屋 (0,0),(30,0) 三模型 count=2、
  huts 升序、逆序输入结果相同；`allowExactScan=false` 也 2；预取消 → out flag / totalHuts=20 / prompt。
- `runSearch` Bedrock 管线：seed 12345 reg(−61,−31) 附近 r=100 D8 → totalRegions=1、hits=1、coverage valid/count=1、covered=(−30984,−15752)、
  center=(−31084,−15776)、dist²=10576、chunkdiff=7、outer=128/tax7；D4 → outer=44、dist²=1936、tax0；r=0 → totalHuts=1 但 coverage invalid（d=0<24）。
  no-hut reg(0,0) r=0 → totalHuts=0、coverage invalid、completed、coveragePhase=true；版本差异 r=16,384 seed 12345 → id104 25 / id108 33 / id107 25 huts；
  线程 1/4/12 → totalHuts 25、coverage 一致；D4/D8/D12 outer/tax = 44/0、128/7、128/11；覆盖数单调不减；取消 → cancelled、coverage invalid（丢弃）、
  processed<total；非法 Bedrock R=2,097,153 / 未知 version / 跨平台 → InvalidConfiguration、无 coverage。
- **已知边界**：大簇启发式不保证全局最优（exact 预算 64M；`allowExactScan=false` 可测启发式）；并列中心依赖确定性遍历（非外部稳定契约）；
  覆盖为整数水平投影（忽略 Y；±1 格边界误差）；`totalHuts` 取消后不保留。
- 覆盖 probe：`tests/bedrock_coverage_probe.cpp` 72 checks（小 / 中 / 大簇、边界、重复、tie-break、取消、参考解递归验证、合成性能、最大半径）；
  dense 300–900 小屋 12 例 heuristic-only vs exact **0 mismatch（max gap 0）**；合成 timing case（dense 10,000 / R=128 / L=7）约 91–156 ms，
  dense 100,000 约 95–98 ms；仅为合成，不代表任意输入。

## 8. i18n / UI / 打包（QA §31–§34）

### 8.1 i18n

- **597 条**源文案 × 3（`i18n/zh_CN.ts`、`zh_TW.ts`、`en.ts` 各 597）；598? 以最终 `.ts` / QA §31 为准；`scripts/i18n_extract.py` 结果 597；
新增约 129 条（版本 / 范围 / Bedrock / 地图 / 规则 / 设置）。QA 结果：`test_i18n.ps1` **25/25 checks 全 PASS**（dist `.qm` 已随最终重打包同步；见 QA §31）。
- 覆盖：QML `qsTranslate` + `qml_bridge.cpp` `I18n::t` literal 全量；key 集合一致 / 无缺失多余；`zh_CN`==源；占位符 / `.arg()` 一致；`en` 无 CJK；
  `lrelease` 成功；外部 `.qm` probe 逐 locale 全量 0 mismatch；build / dist `.qm` 与新鲜编译字节一致；exe 不嵌入 en / zh_TW 长译文；
  `localeChanged → QQmlEngine::retranslate()` 整窗切换；`en` / `zh_TW` 最终界面截图（English 结果、深色等）。
- v0.2 的 468 → 597；v0.1 的 39 key 为历史（`docs/qa-report.md` §5 / §16 保留）。

### 8.2 UI 静态审阅（51 checks）

`tests/test_ui_static.ps1`：`backend.*` 引用 / Connections / handlers 对应；仅 2 个固定 GitHub URL、QML 无网络 API、更新仅按钮触发、404→noRelease、
`openUrl` 仅 http/https；占位标注（预览 / 规划中 / 尚未接入）≥40 处；Java 行仅来自 `outcome.hits`、Bedrock 行仅来自 `outcome.coverage.huts`；
`coverageToVariant` 唯一转换；无硬编码 15008 / 伪造行；`versionOptions` 来自 registry；`biomeGrid` → `sampleBiomeGrid`；SeedsPage 不读 hits / 不 start；
`Field` 仅 `onAccepted`；`tpOfRow` / `copyRow` / `copyAfkCenter` / copy chips；终端 9 命令；23 个 env hooks；`RESET_SETTINGS`；版本 `0.3.0`。
**未测**：真实鼠标 / 键盘点击、滑块拖动、下拉展开、剪贴板 OS 读取、逐条终端输入、地图拖拽 / 滚轮（无 CUA）。

### 8.3 UI env smoke（42 场景）

- v0.3 场景矩阵：原 33（初始 / 运行 / Java 完成 / no-hit / invalid seed / Bedrock 预览 / 农场 / Seeds / Settings / 7 弹层 / dark / English / 繁中 /
  活动栏 4 tab / update-check / min-size / 运行时切换）+ Bedrock 覆盖 / 版本 / Java 版本 / 自定义中心半径 / 非法半径 / dark Bedrock 等，共 **42 场景**；
  每个场景 `WITCHFINDER_RESET_SETTINGS=1`，整棵 QSettings 注册表树快照 / 恢复；新增 6 个 env hooks。
- QA 结果：**298 checks 全 PASS、42/42 场景 exit 0**（最终 build 19:46:08；wall 239.0 s；stderr 空、截图有效且两两不同）；含独立 dist 解压复跑细节，见 QA §33。
- 截图目检（QA / Lead）：v0.3 截图 11 张在 `docs/images/`（均 1280×860；已核对存在 / 尺寸）：`screenshot-main.png`（Java 26.4 已知种子结果）、
  `screenshot-bedrock.png`（Bedrock 26.60–26.71 seed 12345 R=30,000 D=8 覆盖 1）、`screenshot-bedrock-large.png`（R=262,144 D=8 覆盖 2）、
  `screenshot-range-clip.png`、`screenshot-no-hits.png`、`screenshot-invalid-seed.png`、`screenshot-dark.png`、`screenshot-english.png`、
  `screenshot-seeds.png`、`screenshot-settings.png`、`screenshot-activity.png`；旧 v0.2 图与 `screenshot-progress.png` 已移除。
- 已知 cosmetic / UI 观察：English 1000×650 最终 build 已改善（短标签页签 / 模式、About 换行；Settings 少量说明仍以省略号收尾，无控件丢失 / 重叠）；
  超上限半径已实拍核对为非问题（smoke-41）；恢复默认设置说明滞后（实际清结果 / 重置平台等）；
  Bedrock 取消 totalHuts 不保留；版本 / 状态 / 终端 `seed` 等小项。QA 目检未见布局溢出 / 假数据 / QML 错误；细节见 QA §33 / §35。

### 8.4 打包（QA §34）

- QA 独立解压**最终 zip** 到 `build-qa\dist-v03-unzip` 验证（1,438 文件）：**12 场景 / 87 checks 全 PASS**（03 Java 已知、06 Bedrock idle D4、
  18 English、27 locale-switch、29 min-size-en、30 settings-en-min、33 zh_TW、34 Bedrock small、35 Bedrock full、40 centre/radius r0、
  41 invalid radius、42 dark Bedrock）；stderr / stdout 空、PNG 有效。见 QA §34。
- 内容：exe、**`WitchFinderBedrock.dll`**（与 build 一致）、`WitchFinder\qmldir` + QML 元数据、3 个 `.qm`（与新鲜 lrelease 字节一致 → i18n **25/25**）、
  Qt Quick / Qml / Svg / Network DLL + QML 模块 + 插件、VC runtime、`licenses\`（含 `cubiomes-bedrock-MIT.txt`）、README / CHANGELOG / LICENSE /
  THIRD_PARTY_NOTICES / docs\USAGE.md、`docs\images\` 11 张。
- 文档一致：README 61,144 B、CHANGELOG 25,492 B、THIRD_PARTY_NOTICES 6,108 B、LICENSE 4,676 B、docs/USAGE.md 55,306 B 在仓库根 / dist / 解压目录
  SHA-256 相同；11 图一致。**zip 大小 / SHA-256 以 QA §34 与发布附件为准**（README / CHANGELOG 不硬编码）。
- 未做：干净 VM / 无 VC 运行库机器、代码签名、安装器、其它 OS。

## 9. 尚未验证 / 已知限制（v0.3）

**Bedrock（主要）**

- 未做 **BDS / 游戏内 oracle**：结构位置 / 群系门 / 实际生成 / 覆盖 / AFK 均未与 BDS 逐块对拍；`cubiomes-bedrock` 是近似库。
- **大簇启发式**不保证全局最优；exact 扫描 64M 预算；并列中心依赖确定性遍历（非外部稳定契约）；覆盖求解在极端密集簇可能变慢（未对任意输入保证）。
- **legacy 24–54** 仅 1.14 及更早的粗近似（忽略 D；1.16.20–1.16.61 实际可能 44 全距离；0.14–1.16.0.50 证据不足）；1.16–1.17.41 组含 pre-1.16.100 近似 + 旧 gate。
- **pre-1.20.50 96 格**未建模（1.16.100.57–1.20.41 D≥6 覆盖可能高估；D=4 不受影响）；**D=5 口径冲突**（实现 D>4；`Mob spawning` 页写 D≥6）。
- **组内近似**：26.60–26.65 ice caves 实验性（26.70 转正）；26.70 / 26.71 无更新 enum 可独立验证；26.40 dappled forest 实验性；0.14–0.16 MC_1_0 proxy；
  1.7–1.13 tall_birch 小差异；1.16–1.17.41 旧 gate。
- **y=63 地图 vs y≈316 gate**（1.18+）；**+8 锚点 vs NW 角**；**忽略 Y / 洞穴 / 地表名额 / 亮度 / 真实刷怪 / 农场效率**；±1 格整数化；覆盖数最大 ≠ 产出最优。
- 取消后 `coverage.totalHuts` 不保留；`bedrock_mechanics.h` 旧注释；`cubiomes_bedrock_api.h` enum 旧标签仅内部标识。

**Java / 通用**

- Java 仍近似：无 26.4 / 各组官方 oracle / 真实生成；11 点 8/10/11、#11 −9；精度与 v0.2 相同；不同 Java 组未穷举精度差异。
- 版本状态时间敏感（26.4 / 26.71 刚发布；26.4.1 / 27.0 / 新 Bedrock enum）；无自动版本更新机制；发布后需复核 manifest / Wiki。
- 范围：超上限半径实拍正确（smoke-41，无并存告警；空种子空态先显示裁剪提示）；恢复默认设置 UI 文案滞后（实际清结果 / 重置平台 / 版本 / 范围 / D；运行中忽略但可能弹 toast）；
  更新检查无显式超时 / 仅实测 404；终端 `seed` 运行中提示旧值；exe 无 VERSIONINFO；AMD 退出期规避非根治；地图图例名为英文 canonical。
- **无 CUA** → 未做真实鼠标键盘输入级回归（点击复制、版本下拉、D 滑块拖动、滚轮 / 拖动、终端逐条输入、快捷键、剪贴板读取）；由 env 钩子 + 截图 +
  静态审阅覆盖。
- 未做 4K / 高 DPI / 其它 Windows / 非 MSVC / PS7 / 干净 VM / 无 VC 运行库 / 代码签名；CI 未启用；未审校译文语义；
  `.qm` 损坏 / 缺失、系统语言自动选择的 GUI 故障注入未做。
- 未做长稳 / 内存 / 多线程 pinning；性能仅本机 Ryzen 5 5600、同机有并行任务；Bedrock 覆盖求解单独耗时不可从 benchmark 拆分（probe 有合成 case）。

## 10. 历史：v0.1 / v0.2 QA 摘要（历史，不作为 v0.3 结论）

- **v0.1**（§1–§11）：核心 394 项采样断言（非固定值；条件断言浮动）；11 点 exact 8/11、within1 10/11、within10 11/11、#11 −9；
  默认范围 12 线程中位 5.121 s（修整后）；i18n 3×39 key；发布前修整 F1–F5（F6 未改、F7 PS7 未实测）。
- **v0.2**（§12–§22）：QML 紫色界面 / 3 语 468 条 / 33 场景 235 checks / 静态 45 / 核心 392–400 断言 / 中位 4.834 s；
  AMD `amdihk64.dll` 退出期 1/28（重跑 3/3、规避后 33/33、30 次混合运行 exit 0）；B8 `Field` 失焦误触发已修；B2 English 最小窗省略号、
  B3 更新无超时等。完整见 QA 第二部分；v0.3 继承其中仍适用项。
- v0.3 的「改进」只包括 Java 热路径约 3.2× 与新增 Bedrock 覆盖 / 多版本 / 范围 / 地图；**没有精度提升声明**。

## 11. 复现命令（Windows PowerShell 5.1）

```powershell
$cmake = 'D:\Visual Studio\Visual Studio\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
$ctest = 'D:\Visual Studio\Visual Studio\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\ctest.exe'
# 1) 独立核心 + 探针 + CTest（无 Qt；需要 Bedrock DLL，构建自动生成）
& $cmake -S . -B build-qa -G "Visual Studio 18 2026" -A x64 `
    -DCMAKE_BUILD_TYPE=Release -DWITCHFINDER_BUILD_GUI=OFF -DWITCHFINDER_BUILD_TESTS=ON
& $cmake --build build-qa --config Release --parallel
.\build-qa\bin\Release\witchfinder_tests.exe
& $ctest --test-dir build-qa -C Release --output-on-failure
# 2) i18n（597 条 ×3；需生成后的 .ts 与新鲜 .qm）
.\tests\test_i18n.ps1
# 3) 基准（45 checks）
.\benchmarks\benchmark.ps1 -JsonPath .\build-qa\benchmark-results-v03.json
# 4) UI 静态 + env smoke（42 场景；先复制最终 build\bin\Release 到 build-qa\app-snapshot）
robocopy .\build\bin\Release .\build-qa\app-snapshot /MIR /NFL /NDL /NJH /NJS /NP
.\tests\test_ui_static.ps1
.\tests\test_ui_smoke.ps1 -OutDir .\build-qa\ui-shots-v03
# 独立 dist 解压版：-AppDir <解压目录>\WitchFinder -OutDir .\build-qa\dist-shots-v03 -Filter 'smoke-(...)'
```

截图 / 冒烟可用 `WITCHFINDER_*` 环境变量（23 个；见 [architecture.md](architecture.md#101-启动srcmaincpp)）与 `WITCHFINDER_RESET_SETTINGS=1`
（恢复工厂默认：浅色、系统语言、Java、26.4、中心 0/0、半径 262,144、D=4）。QA 细节与命令见 `docs/qa-report.md` §37。

## 12. 参考数据与许可

- 11 点：公开 MIT 项目 `M33Galaxy/LowYSwampHut` README §4.2（外部事实向量；不包含 / 不调用其代码）。
- 版本 / 机制：Mojang `version_manifest_v2.json`（2026-12-17）、Minecraft Wiki Java / Bedrock 版本史、Simulation distance / Mob spawning /
  Swamp Hut、Mojira MCPE-79359 / MCPE-95568 / MCPE-102197；见 `docs/research/v0.3-versions-and-bedrock-mechanics.md`。
- 世界生成：cubiomes（MIT，Java 端口；`xpple/cubiomes` @ `d7321b4`）；cubiomes-bedrock（MIT；FragrantResult186 fork，经 SlimeFinder
  `240985950d…` vendored）；`THIRD_PARTY_NOTICES.md`、`licenses/README.md`。
- 界面 / 调色板：同作者 SlimeFinder（PN 1.0.0）；原创代码 PN 1.0.0；Qt 6.11.2（LGPLv3 / GPLv3 / 商业）。
