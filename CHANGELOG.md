# Changelog

All notable changes to this project are documented in this file.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [0.3.0] - 2026-12-17

> 预览版（preview）；已合并到 `main`、打 `v0.3.0` 标签；未上传 GitHub Release 资产，不含自动更新下载。
> **Java 估算 Y 仍是近似值**（精度与 v0.2 相同）；**Bedrock 覆盖是水平球壳几何模型**（非 BDS oracle、非农场产出预测）；
> 新增的版本分组 / 范围 / 群系地图 / 早退优化见下方与 [docs/qa-report.md](docs/qa-report.md) 第三部分（§23–§38）。

### Added

- **真实多版本选择**：
  - **Java 1.21+ 全部正式版 → 7 组**（新→旧）：`26.4`（**默认**；ice caves / btree264 / MC-262252 距离修复）、`26.3`（dappled forest）、`26.2`（sulfur caves）、`1.21.6–26.1.2`、`1.21.5`、`1.21.4`（pale garden）、`1.21–1.21.3`；版本表 `version_registry.*` 为唯一来源；默认 id 6 = 26.4。
  - **Bedrock 0.14.0–26.71 → 17 组**（新→旧）：`26.60–26.71`（**默认**；26.71 最新正式版）、`26.40–26.52`、`26.30–26.35`、`26.20–26.23`、`1.21.60–26.13`、`1.21.50–1.21.51`、`1.20–1.21.44`、`1.19`、`1.18`、`1.16–1.17.41`、`1.14`、`1.7–1.13`、`1.4–1.6`、`1.2`、`1.1`、`1.0`、`0.14–0.16`（`approximate`，1.0 群系 proxy）；默认 id 100。
  - 修正旧标签：**26.3 不再是默认 / 最新**；**26.66 不存在**（最新 `26.60–26.71`）；移除 1.3 / 1.15；`1.16–1.17.41`、`1.21.60–26.13`、`26.20–26.23`、`26.30–26.35`、`26.40–26.52` 等边界已按 2026-12-17 官方 manifest / Wiki 版本史修正；26.4.1 未正式发布，不列入。
- **可调搜索范围（中心 X/Z + 正方形半边长半径 R）**：含边界 `|x−cx| ≤ R && |z−cz| ≤ R`；Java 输入上限 30,000,000、Bedrock 2,097,152；裁剪到世界边境 ±29,999,984；候选原点只在有效方块范围内查询；默认中心 (0,0)、R=262,144 → 方块 [−262,144, 262,144]（边长 524,289）、区域 −512…512、**1,050,625 个区域**；范围卡实时摘要 / 方块范围 / 区域范围 / 区域数、越界裁剪提示、无效 / 超限错误、按平台记住半径；`QSettings` 持久化平台 / 版本 / 中心 / 半径 / D。
- **Bedrock 刷怪球壳覆盖搜索（真实可用）**：cubiomes-bedrock 结构位置（`getStructurePos` = **chunk 中心 +8**；salt 14357617、region 32 chunk、chunkRange 24）与群系门（仅 `swamp` / `swamp_hills`，排除 `mangrove_swamp`）；按版本组 + D 求**单方案**：覆盖数、建议 AFK 中心、覆盖小屋列表（按 `(x,z)` 升序；界面显示距 AFK）、`totalHuts`、球壳参数；默认 **D=4**（范围 4–12）；legacy 仅 1.14 及更早（24–54 近似）；1.16–1.17.41 起现代 D 模型（D=4 → 24–44；D>4 → 24–128 + chunk taxicab ≤ D−1）；Bedrock 结果表（覆盖小屋坐标 / 距 AFK / `/tp`）、AFK 复制、`/tp x ~ z`（`~` 保持当前高度）；关闭时 `coverage` 转换、`coveragePhase` 进度阶段。
- **Bedrock 独立 DLL / cubiomes-bedrock 端口**：38 个上游 C 文件原样 vendored 到 `src/core/worldgen/cubiomes_bedrock_port/`（来源 FragrantResult186/cubiomes-bedrock，经 SlimeFinder 快照；`VENDORED.md` / `TEST_VECTORS.md`）；`cmake/Bedrock.cmake` 以 C11 构建 **`WitchFinderBedrock.dll`**，仅导出 8 个 `wf_bedrock_*`（`cubiomes_bedrock_api.*`）；`WitchFinderBedrock` 目标、测试 / exe 旁复制、打包脚本复制；缺失 DLL 时 Bedrock 搜索失败、Java 不受影响。
- **真实群系上色地图 + 图例**：`biome_map.*` / `biome_palette.*`；按当前种子 / 平台 / 版本 / **可视范围**以 **y=63** 采样真实群系（48–96 × 48–96 网格，去抖 + 签名缓存），叠加搜索框 / 网格 / 命中点 / 覆盖球壳 / 覆盖小屋 / AFK 中心；图例取出现最多的前 8 种群系；调色板来自同作者 SlimeFinder；无种子 / 群系不可用时保留紫色底图；Bedrock「聚焦覆盖方案」、Java「聚焦命中」；0.14–0.16 近似标注。
- **Java 热路径优化**：`estimateFrameY` 仅采样 footprint 所需 4×4 噪声单元 + `earlyStopAbove` 早退（命中仍精确；非命中以 −64 下界剪枝）；与旧实现逐位一致（测试 0 mismatch）；默认范围 12 线程中位 **1.499 s**（v0.2 4.834 s，约 **3.2×**）、no-hit 中位 1.550 s。
- **i18n 扩展**：源文案 468 → **597 条**（三语各 597）；版本 / 范围 / 覆盖 / 地图 / 规则文案；管线、外部 `.qm`、`QQmlEngine::retranslate()` 不变。
- **帮助 / 关于 / 条件与规则 / 更多选项 / 设置更新**：v0.3 快速开始（副题「三步」、列出 4 步）；About 版本与地图 / 架构说明；`LowYConditionOverlay` 在 Bedrock 时切为「Bedrock 覆盖规则」；`MoreOptionsOverlay` 改为「平台、版本与搜索范围已开放；其余规划中」；设置页「关于本版本」与当前平台 / 版本 / 范围 / 模型；`versionOptions`、模拟距离 D 滑块（4–12）、球壳提示。
- **测试 / QA**：`witchfinder_tests` 重写（1743 checks）；新增 `tests/bedrock_coverage_probe.cpp`（72 checks；CTest 第 2 个测试）；`benchmark.ps1` 45 checks（Java 26.4 / Bedrock D4·D8 / 缩放 / tiny）；UI 静态 51 checks；UI env smoke 42 场景；23 个 `WITCHFINDER_*` QA 钩子（新增 `RESET_SETTINGS`、`VERSION`、`CENTER_X/Z`、`RADIUS`、`SIM_DISTANCE`）；`docs/qa-report.md` 追加第三部分 §23–§38。
- **文档 / 决策**：README、USAGE、requirements、architecture、verification 全面更新；ADR 0001–0004 标注 v0.3 延续 / 修订；新增 **ADR 0005**（多版本 / 范围 / 群系地图 / 早退）、**ADR 0006**（Bedrock 版本组 / 覆盖 / DLL 隔离）、**ADR 0007**（C++ 为主 / Java 端口 `.cpp` / 语言统计）；`docs/research/` 保留研究记录并标 `v0.3-contract-draft.md` 为过期内部草稿；`THIRD_PARTY_NOTICES.md` 增加 cubiomes-bedrock / SlimeFinder 调色板；新增 `licenses/README.md`、`licenses/cubiomes-bedrock-MIT.txt`。

### Changed

- 版本号 `0.2.0` → **`0.3.0`**；`kAppVersion = "0.3.0"`、CMake `WitchFinder 0.3.0`；默认 Java 版本 `26.3` → **`26.4`**；默认 Bedrock 版本 `26.60–26.71`（此前无 Bedrock 搜索）。
- **默认范围语义**：由固定区域 −512…511 / 1,048,576 区域 → 中心 (0,0) + R=262,144 的**含边界**正方形（区域 −512…512、**1,050,625** 区域；方块 ±262,144）。`SearchConfig` 移除 `regionMinX/MaxX/MinZ/MaxZ`，改为 `platform/versionId/centerX/centerZ/radius/bedrockSimDistance`；区域范围由 `effectiveSearchBounds` + `computeRegionBounds` 推导。
- **搜索引擎**：改为按行分段任务（`kRegionsPerTask=1024`）、跳过有效范围外的候选原点；Java 早退；Bedrock 扫描阶段收集 huts → 覆盖求解阶段（`phase="coverage"`，进度 100%）、单方案输出；取消丢弃部分覆盖；结果排序语义保持 `(approxY,x,z)`。
- **平台模型**：Bedrock 不再只是预览占位——有独立的版本 / 结构 / 群系门 / 球壳 / 覆盖 UI；Java 的 `低 Y 查找 / 农场规划` 分段在 Bedrock 隐藏；Bedrock 下无 Java 的 Y / 验证 / 农场列；`/tp` 的 Y 用 `~`；`bedrockSimDistance` 默认 **4**（早期契约草稿的 8 已废弃）。
- **语言 / 构建**：Java cubiomes 端口由 `.c` 改 `.cpp` 按 **C++20** 编译；新增核心全 C++20；Bedrock 上游 C 保持 C11 并隔离为 DLL；`.gitattributes` 标 `reference/**` 与 `cubiomes_bedrock_port/**` 为 `linguist-vendored`（GitHub 语言预计转为 C++ 为主，发布后核对）；`witchfinder_core` 链接 `WitchFinderBedrock`。
- **恢复默认设置**：现在重置浅色 + GPU 预览关闭 + 系统语言，并重置平台 / 版本 / 模式 / 中心 0/0 / 半径 262,144 / D=4，且清空当前会话（运行中不可用）。设置页文案仍写「不影响当前搜索结果」——已知滞后，以实际行为为准。
- **文档事实**：`26.3` 不再是「最新 / 默认」；全仓用户可见标签清除 `26.66` 等旧标签（研究文档中作为「不存在 / 已修正」说明保留）；AMD 规避 / B8 / 更新检查 / GPU 预览 / 终端等 v0.2 机制延续。

### Fixed

- **负 chunk 边界 `floorDiv` 误编译**（coverage-dev）：MSVC `/O2` 下 `-112 % 16` 被算成 −16 → floorDiv 得 −8（应 −7），导致 x / z = −112 等负 16 倍数边界小屋漏计；改为无 `%` 的 `q*b > a ? q−1 : q`；回归锁定 x=−112/z=−112 有效、−128 无效、taxicab 边界、tie-break (−112,0)。
- **默认版本 / 校验一致性**：`WorldGenSettings.versionId` 0 → 6、`makeCubiomesWorldGen` `MC_26_3` → `MC_26_4`；`validateSearchConfig` 增加 versionId 存在且属于平台校验（未知 / 跨平台拒绝）。
- **Bedrock 版本事实 / 标签**：Java 默认 26.4；Bedrock 最新 `26.60–26.71`；`26.66` 移除；1.16–1.17.41 / 1.21.60–26.13 / 1.20–1.21.44 / 26.40–26.52 等修正；legacy 仅 1.14 及更早；默认 D=4。
- 继承 v0.2 修复：AMD `amdihk64.dll` 退出规避（仍为非根因修复）、`Field.qml` 仅 `onAccepted`（B8）、`QQmlEngine::retranslate()`、非法种子 / 范围错误、i18n 回滚、`regionCount` / `threads` 校验等。

### Notes / known limitations

- **预览版**：真实可用 = Java 7 组单种子低 Y 搜索 + Bedrock 17 组单种子覆盖搜索 + 可调中心 / 半径 + 真实群系上色地图 + 主题 / 语言 / 持久化 / 终端 / 更新检查；**批量种子列表、Java 农场规划、真实生成验证、更多世界类型 / 线程 / 最大结果数 / 范围预设 / 耗时预测、反馈 / 日志、GPU/OpenCL 仍为占位 / 规划中**。
- **Java 仍近似**：无 26.4 oracle；11 点 exact 8/11、#11 −9；不含 carver / 含水层 / 真实生成；不保证生成；精度与 v0.2 相同，仅性能约 3.2× 提升。
- **Bedrock 模型近似**：结构 / 群系门来自 cubiomes-bedrock（非 BDS oracle）；覆盖是水平投影（忽略 Y、地形、洞穴、真实刷怪、农场效率）；+8 锚点；整数 ±1 格；**大簇启发式不保证全局最优**（exact 预算 64M）；legacy 24–54 仅 1.14 及更早的粗近似；1.16–1.17.41 现代 D 模型但旧群系门、含 1.16.100 前近似；pre-1.20.50 96 格未建模；D=5 规则存疑；0.14–0.16 / 26.60–26.65 / 26.40 / 1.7–1.13 等组内近似；无 BDS / 真实 AFK 实测。
- **地图 y=63 vs Bedrock gate y≈316**：地图颜色不保证群系门通过 / 真实生成；0.14–0.16 上色为 1.0 proxy。
- **已知小项 / 未覆盖**：恢复默认设置 UI 文案滞后；Bedrock 取消后 `coverage.totalHuts` 不保留；`bedrock_mechanics.h` 旧注释；`cubiomes_bedrock_api.h` enum 旧标签；更新检查无显式超时 / 仅实测 404；终端 `seed` 运行中提示旧值；exe 无 VERSIONINFO；CUA 不可用 → 无真实鼠标键盘输入级回归；AMD 驱动退出期规避非根治；PS7 / 4K 高 DPI / 干净 VM / 代码签名未测；CI 仍未启用；版本状态时间敏感（26.4 / 26.71 刚发布）。超上限半径已实拍核对正确（smoke-41，无并存告警）。
- **v0.3 QA**：`docs/qa-report.md` 第三部分 §23–§38；核心 **1743 checks**、CTest **2/2**、benchmark **45 checks**、i18n **597×3**（`test_i18n.ps1` 25 checks）、UI 静态 **51 checks**、UI env smoke **42 场景 / 298 checks 全 PASS**；最终 zip 独立解压验证见 §34（zip 大小 / SHA-256 以 QA §34 与发布附件为准）。QA 结论：覆盖范围内未发现应用逻辑级阻断缺陷，**建议发布 v0.3.0**；不写「精确 / BDS 实测一致 / 所有机器 100% 稳定」。

## [0.2.0] - 2026-12-17

> 预览版（preview），已合并 `main`；未上传 GitHub Release 资产，不含自动更新下载。
> **仍是近似模式**：搜索算法 / 估算口径与 v0.1.0 相同，没有精度或性能提升的声明。

### Added

- **改名 WitchFinder**：LowYWitchHutFinder → WitchFinder；`WitchFinder.exe`；仓库 <https://github.com/PillerBean/WitchFinder>；许可证 Required Notice 同步更新；版本号 `0.2.0`。
- **Qt 6 QML 紫色女巫界面**（照搬同作者 SlimeFinder 当前 QML 布局骨架，改编为深紫侧栏 + 紫色强调 + 琥珀 Y 徽标；**浅色默认**，可切**深色**）：
  - 深紫侧栏：搜索工作台 / 种子列表（预览）/ 设置；硬件面板（CPU / GPU 动画与开关）；帮助 / GPU 状态 / 关于 / 检查更新 / 主题切换 / 版本号；
  - 顶栏：面包屑 + 运行状态 + 终端（活动栏）/ 全屏按钮 + 细进度线；
  - 搜索工作台：搜索设置卡（平台、版本、种子、低 Y 查找 / 农场规划、更多选项）、低 Y 筛选卡、搜索范围卡、地图、结果表、候选详情条、开始/取消/进度；
  - 世界分布地图（Canvas）：搜索范围、命中点、选中高亮、缩放 / 拖动 / 适配 / 聚焦命中、点击命中选中结果；
  - 活动栏（`Ctrl+\`` / 顶栏终端图标 / 右下 pill）：进度 / 反馈 / 日志 / 命令终端；
  - 弹层：帮助与快速开始、关于 WitchFinder、检查更新、GPU 与硬件加速、低 Y 条件说明、更多选项、验证候选；`ChatToast` 轻提示。
- **真实可用的单种子搜索**（Java 26.3 · 普通世界 · 区域 −512…511 · 估算 Y ≤ −40 · 自动线程）：点击结果行或「复制 /tp」复制 `/tp <X> <估算 Y> <Z>`；选中行联动地图与详情条；结果排序 `(估算 Y, X, Z)`；无命中 / 停止 / 失败状态；清空结果。
- **QSettings 持久化**：主题（`ui/theme`）、界面语言（`ui/language`）、GPU 预览开关（`preview/gpuEnabled`）；「恢复默认设置」恢复浅色 + GPU 预览关 + 系统语言，不清结果、不中断搜索。
- **命令终端（基础命令真实可用）**：`help` / `status` / `version` / `seed` / `start` / `cancel` / `clear` / `theme` / `language`；`Tab` 补全、`↑↓` 历史、`Enter` 执行；其余终端功能仍为预览。
- **检查更新（GitHub-only）**：仅用户点击时请求 GitHub Releases API（`api.github.com`）；状态 checking / upToDate / available / noRelease / error；「打开发布页」「查看新版本」走系统浏览器；不自动下载 / 安装 / 后台轮询。已实测：当前仓库尚无 Release → 404 → 显示「GitHub 上暂无 Release」。
- **硬件与资源**：Windows CPU / GPU（PDH GPU Engine 聚合）/ RAM 采样（1 s）；侧栏硬件动画与读数（不可用显示 `—`）；**GPU 预览开关仅保存预览状态，搜索始终使用 CPU**。
- **诚实占位 / 预览**（界面可见、未接后端、不生成结果或假数据）：基岩版切换、更多版本 / 世界类型 / 精度 / 线程 / 最大结果数 / 范围预设 / 自定义范围 / 耗时预测、种子列表批量筛选（本地计数与编辑预览，无导入/导出/结果）、农场规划（可建农场评分 / 覆盖率 / AFK 挂机点说明）、真实生成验证 / 验证候选、反馈面板、日志文件、GPU/OpenCL 加速。
- **i18n 外部化升级**：中文源文案直接作为 key（`qsTranslate("WitchFinder", "…")` / `I18n::t("…")`），**三语各 468 条**；`scripts/i18n_extract.py` + `scripts/i18n/translations.json`（全量 en / zh_TW）生成 `i18n/{zh_CN,zh_TW,en}.ts` → `lrelease` → 外部 `.qm`；不嵌入 exe；英文 / 繁體中文界面与运行时切换已实机验证。
- **构建 / 测试 / 打包更新**：`WitchFinderApp` → `WitchFinder.exe`；`WITCHFINDER_BUILD_GUI/TESTS`；`cmake/QmlUi.cmake`（Qt Quick / QuickControls2 / QuickLayouts / Svg / Network）；`witchfinder_tests` / CTest `witchfinder_core_tests`；`scripts/build.ps1`、`scripts/package.ps1`（`windeployqt --qmldir`、复制 `WitchFinder\` 元数据、`i18n\*.qm`、许可/文档）→ `dist/WitchFinder/` + `dist/WitchFinder-v0.2.0-win64.zip`。
- **文档与决策记录**：README、`docs/USAGE.md`、`docs/requirements.md`、`docs/architecture.md`、`docs/verification.md` 全面重写；ADR 0001–0003 校正；新增 [ADR 0004](docs/adr/0004-qml-purple-ui-and-placeholders.md)；9 张新截图文件名（`screenshot-main/progress/no-hits/invalid-seed/seeds/settings/dark/english/activity.png`）。

### Changed

- 核心命名空间 `lywh` → `witchfinder`；`kAppVersion = "0.2.0"`；搜索算法 / 估算口径 / 线程模型行为不变。
- 构建目标与选项：`lywh_*` → `witchfinder_*`；`LYWH_BUILD_GUI/TESTS` → `WITCHFINDER_BUILD_GUI/TESTS`；GUI 目标 `WitchFinderApp`（输出 `WitchFinder.exe`）；测试目标 `witchfinder_tests`；CTest `witchfinder_core_tests`；脚本 / benchmark / i18n 探针同步改名。
- 资源：移除 Qt Widgets 的 `resources/resources.qrc`、`resources/styles.qss` 与 `src/ui/main_window.*`；新增 `src/ui/qml/**`、`src/ui/qml_bridge.*`、`src/ui/resource_monitor.*`、`cmake/QmlUi.cmake`；图标迁到 `src/ui/qml/assets/icons*/` 并以 Qt 资源编入 exe；`resources/app.ico`、`app.png` 更新为紫色女巫品牌。
- 打包输出：`dist/LowYWitchHutFinder/` + `LowYWitchHutFinder-v0.1.0-win64.zip` → `dist/WitchFinder/` + `WitchFinder-v0.2.0-win64.zip`；新增 `WitchFinder\`（QML 模块元数据）与 Qt QML 部署。
- 许可 / 第三方声明：`LICENSE` Required Notice 改为 WitchFinder；`THIRD_PARTY_NOTICES.md` 新增 SlimeFinder UI 适配说明（同作者；仅 UI 布局/视觉组件/图标；不含其搜索/缓存/GPU/基岩版逻辑）；Qt 许可说明更新到 Quick / QuickControls2 / QuickLayouts / Svg / Network 等模块。
- v0.2 QA 已完成并写入 `docs/qa-report.md` 第二部分（§12–§22；保留 v0.1 历史）；打包验证见 §18。

### Fixed

- 继承 v0.1 发布前修整（核心/应用层，v0.2 保留）：非法种子清空旧结果并回 Idle；协调循环 `condition_variable` 即时唤醒（去掉固定 100 ms 等待，保留 100 ms 进度节流）；线程创建 / 进度回调异常安全；`regionCount` 先转 `int64_t` 再计算并拒绝 `threads < 0`；i18n 加载失败回滚选择。
- v0.2 QML 会话状态：修改种子（与上次搜索不同）、切换平台/模式或清空结果会重置结果 / 进度 / 选择，避免旧种子 `/tp` 残留；非法种子实时错误提示并禁用开始；错误提示可关闭。
- 语言加载失败时保留当前语言并提示「界面语言加载失败：已保留当前语言。」；QML 语言分段随 `backend.locale` 回滚。
- **运行时语言切换**：Qt 6.11 下 QML 不会自行重算 `qsTranslate()` 绑定 → `main.cpp` 连接 `localeChanged → QQmlEngine::retranslate()`；修复切换后仅部分界面重译（中英混合）及英文 `Low-Y filter` / `Fixed condition` 标签重叠（AppCard 布局）。`zh_CN → en`（初始页、搜索运行中）与 `zh_TW` 整窗重译已验证。
- **Windows 退出期 AMD 驱动崩溃规避**：`app.exec()` 正常返回后（搜索已 shutdown、QSettings 已同步），若 `GetModuleHandleW(L"amdihk64.dll")` 非空则 `fflush` + `TerminateProcess(rc)` 跳过第三方 AMD 驱动 DLL 的卸载——针对 WER `amdihk64.dll_unloaded` 的退出时 `0xC0000005`（修复前共 3 次该模块 WER：强制结束截图轮 2 次 + QA 的 settings 场景 1 次/28 场景；截图已完成、stderr 空；该场景重跑 3/3 正常）；Lead 30 次混合页面 / 深色 / settings 运行全部 exit 0；QA 在规避后 build 上 **33/33 场景 exit 0、235 checks 全 PASS**，13:25:30 后无新 amdihk WER；非 AMD 环境正常 return rc。**这是针对性规避（非根因修复），不保证完全消除其它第三方钩子 / 驱动导致的退出异常，不宣称 100% 稳定。**
- **B8 种子失焦误触发开始（QA 验收后修复）**：`Field.qml` 的 TextInput 由 `onEditingFinished`（失焦也触发）改为 `onAccepted`（仅 Enter / Return）→ 有效种子失焦不再自动开始搜索；最终 build 13:34:25；「输入框内按 Enter 开始」现准确。

### Notes / known limitations

- **预览版**：真正可用的只有单种子 Java 26.3 普通世界搜索；基岩版、批量、农场、验证、日志/反馈、GPU/OpenCL、更多版本/预设/精度/线程/范围、耗时预测、最大结果数均为占位/只读预览。
- 估算仍是近似值（11 点：8/11 精确、10/11 ±1、11/11 ±10；#11 −9；`(15008,-2784)` 估算 −55 vs 参考约 −54）；无官方 26.3 oracle、无真实生成对拍、无精度/性能提升声明。
- 检查更新仅 GitHub Releases 且仅用户点击；无 Release → `noRelease`；不自动下载/安装；离线/API 失败显示检查失败。
- GPU 预览开关不启用 GPU 计算；搜索始终 CPU；GPU 占用为系统级采样。
- 不写日志文件、不收集遥测；不保存结果/历史；`QSettings` 仅主题 / 语言 / GPU 预览开关。
- 仅 Windows 10/11 x64；MSVC + Qt 6.11.2 `msvc2022_64`；构建/打包脚本以 Windows PowerShell 5.1 验证，PS7 未实测。
- CI 工作流示例（`scripts/github-actions-ci.yml.example`）因 token 缺 `workflow` scope 尚未启用；覆盖 core + tests，不含 QML UI。
- **v0.2 QA 摘要（详见 `docs/qa-report.md` 第二部分 §12–§22）**：核心回归两次通过（392–400 项断言，随条件断言浮动；CTest 1/1）；默认范围 12 线程中位约 4.83 s、无命中中位 4.36 s（§15）；三语 468 条 i18n 全量通过（25 checks；QML 532 处 + C++ 32 处 literal 覆盖、占位符 / 10 处 `.arg()`、probe 三语 468 keys 0 mismatch、外部 `.qm` 与新鲜编译字节一致、exe 不内嵌、运行时整窗切换）；**UI 33 场景 / 235 checks 全 PASS**（AMD 规避后 build；最终 zip 独立解压复跑 6 场景 45 checks 全 PASS）、静态审阅 **45 checks** 通过；最终 build 13:34:25（含 AMD 规避 + B8 修复）；打包验证见 §18。
- **残余风险 / 未覆盖**：B1 AMD 驱动退出期偶发崩溃（修复前 3 次 WER；已加上述规避，30 次混合复测 + QA 33/33 场景 exit 0、13:25:30 后无新 WER；非根因修复，仍不保证其它第三方驱动/钩子）；B2 English 1000×650 省略号截断（控件不丢）；B3 更新检查无显式超时（本次仅实测 404 → noRelease）；B4 运行中终端 `seed` 提示不准确；B5 exe 无 Windows VERSIONINFO；B6 无 CUA 真实鼠标键盘输入级回归；B8 已修。详见 QA 报告 §19–§20，不宣称「全 UI / 所有机器 100% 稳定」。

## [0.1.0] - 2026-12-16

> 已合并 `main` 的首个最小闭环版本；核心估算与搜索逻辑被 v0.2 沿用。

### Added

- 最小 Qt 6 Widgets 界面：种子输入、开始 / 停止、进度条、状态行、结果表（`#` / 估算 Y / X / Z / `/tp 命令`）、无命中 / 停止 / 失败空状态、非法种子内联错误。
- 固定 v0.1 配置：Minecraft Java 26.3、普通世界、区域 X/Z −512…511（1,048,576 个区域，约 ±262,144 格）、估算 Y ≤ −40；按 `(估算 Y, X, Z)` 升序，搜索结束后一次性填充结果。
- 估算 Y（近似）：按实际朝向 footprint（7×9 / 9×7，63 列）在 cubiomes 等效 26.3 地形噪声下的平均地表高度，`sum / 63` 向零取整；结构位置 / 朝向 / 群系门由 `WorldGenAdapter` / `CubiomesWorldGen` 提供。
- 分层：`ui → app → core`（core/app 无 Qt）；`WorldGenAdapter`、`SearchJob`、`runSearch` 多线程 / 进度 / 取消 / 确定性排序。
- cubiomes 算法子集移植 `src/core/worldgen/cubiomes_port/`（C11，MIT；`reference/cubiomes` 固定 commit 只读 submodule，不参与构建）。
- 三语外部翻译（39 条 UI 状态 key）：`i18n/zh_CN.ts`、`zh_TW.ts`、`en.ts`；`lrelease` 生成 `.qm` 走外部文件；不嵌入 exe；首选语言缺失回退 English。
- 构建 / 打包：`scripts/build.ps1`、`scripts/package.ps1`（`windeployqt`、`.qm`、VC 运行库、许可/文档 → `dist/LowYWitchHutFinder/` + `LowYWitchHutFinder-v0.1.0-win64.zip`）。
- 测试 / QA：`tests/test_core.cpp`（`lywh_tests` / `lywh_core_tests`）、`tests/test_i18n.ps1` + `i18n_probe/`、`benchmarks/benchmark.ps1`、`docs/qa-report.md`。
- 文档与许可：README、USAGE、requirements、architecture、verification、ADR 0001–0003、`docs/images/` 5 张截图；PN 1.0.0 + 第三方声明；`licenses/`（cubiomes MIT、Qt LGPLv3、GPLv3）。

### Fixed

- 发布前修整 QA 发现：F1 非法种子清空旧结果 / 进度 / 表格并回到就绪；F2 协调循环改用 `condition_variable::wait_for` 即时唤醒；F3 线程创建 / 进度回调异常安全；F4 `regionCount` 先转 `int64_t` 并拒绝 `threads < 0`；F5 语言加载失败回滚语言下拉框。
- 更正初始变更记录中固定参考 submodule 的路径笔误（`eference/cubiomes` → `reference/cubiomes`）。

### Notes / known limitations

- 近似模式：无官方 26.3 oracle / 真实生成对拍；不含雕刻层、含水层与真实结构生成；不保证进游戏生成；11 点 8/10/11（#11 −9）；`(15008,-2784)` 估算 −55 vs 参考约 −54。
- 仅 26.3 普通世界；范围 / 阈值固定；无批量、验证、地图、导出、一键复制、暂停、历史记录、设置持久化。
- 无 GitHub Release 资产；CI 工作流示例未启用（缺 `workflow` scope）；构建脚本以 Windows PowerShell 5.1 验证，PS7 未实测。
