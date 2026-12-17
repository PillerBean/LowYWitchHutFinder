# 已确认需求（v0.2，2026-12-17）

> 本文件记录 WitchFinder **v0.2.0 预览版**的目标、范围与口径。v0.1 的历史需求/实现摘要见
> [CHANGELOG.md](../CHANGELOG.md)；v0.1 的 QA 实测见 [qa-report.md](qa-report.md)（历史数据）。
> 产品规格以本文件 + 源码为准；估算/验证口径见 [verification.md](verification.md)，架构见
> [architecture.md](architecture.md)。

## 产品定位

**WitchFinder（低 Y 女巫小屋查找器）** 是面向 Minecraft Java 版的本地桌面工具。长期形态参考
SlimeFinder 的工作台体验：给定种子与版本，在可接受时间内找出范围内的女巫小屋候选，完成低 Y 地形/覆盖
验证，输出可建农场的候选排序，并支持批量种子筛选（不做条件逆推）。

v0.2 的定位是**预览版界面重构**：把 v0.1 的最小 Qt Widgets 窗口替换为照搬同作者 SlimeFinder 当前 QML
布局的**紫色女巫主题工作台**（浅色默认 + 深色），同时诚实保留基岩版、检查更新（GitHub）、GPU/OpenCL、
种子列表批量、农场规划、候选验证、日志/反馈、命令终端等入口——**只有单种子 Java 26.3 搜索真实可用**，
其余以占位 / 预览呈现，不接后端、不生成假数据。长远目标不变；v0.2 不提高估算精度。

长期优先级：**兼容性 > 正确性 > 可复现性 > 性能 > 功能广度**。

长期非目标：CUDA 绑定、首版覆盖全部结构查找、把 GPU 作为核心依赖。

## 已确认的长期工程要求

- **技术栈**：C++20、CMake ≥ 3.21、Qt 6（桌面优先；v0.2 起 QML / Qt Quick + Quick Controls 2 + Quick
  Layouts + Svg + Network + LinguistTools）；Windows 构建链为 MSVC + CMake + Qt 6.11.2 `msvc2022_64`
  （见 [ADR 0002](adr/0002-msvc-qt6-build.md)）。
- **算法**：cubiomes 仅作算法参考，做**独立等效移植**并封装为 `WorldGenAdapter`；不把 cubiomes 作为
  构建/运行时依赖；`reference/cubiomes` 是固定 commit 的只读 submodule，不参与构建。
- **不基于现有女巫小屋查找器二次开发**：本仓库不包含其它女巫小屋查找器的实现代码；仅把公开 README 的
  11 个已知点作为外部参考数据（见 `docs/verification.md`）。
- **SlimeFinder UI 适配**：界面 QML 骨架、主题/组件约定与部分通用组件/图标改编自**同一作者**的
  SlimeFinder（PN 1.0.0）；只复用界面布局/视觉代码与通用控件，不引入其搜索、史莱姆区块/图案、缓存、
  GPU 或基岩版逻辑。声明见 [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md)。
- **分层隔离**：`QML UI → QmlBridge（Qt/C++）→ SearchJob → core`；`core` / `app` 无 Qt 依赖；QML 不直接
  调用世界生成或搜索实现；`QmlBridge` 是 core 类型 ↔ QML 属性的唯一转换点。
- **翻译外部化**：所有用户可见文案走翻译源（中文源为 key：`qsTranslate("WitchFinder", "…")` /
  `I18n::t("…")`）；`i18n/*.ts` 由脚本生成，`lrelease` 编译为 `.qm`，运行期从磁盘加载，不嵌入 exe；
  三语（简体中文 / 繁體中文 / English）；支持运行时切换。
- **文件树/边界**：`src/ui/qml/**`（页面/组件/图标）、`src/ui/qml_bridge.*`、`src/ui/resource_monitor.*`、
  `src/ui/i18n.*`、`src/app/search_job.*`、`src/core/**`、`cmake/QmlUi.cmake`、`scripts/**`、`tests/**`、
  `benchmarks/**`、`docs/**`。
- **公开仓库**：`PillerBean/WitchFinder`（<https://github.com/PillerBean/WitchFinder>），许可证沿用
  **PolyForm Noncommercial 1.0.0**（“PN 协议”）；按规范开发（分支、提交记录、文档、测试、CI）。
  CI 工作流示例已准备为 `scripts/github-actions-ci.yml.example`，**因 token 缺 `workflow` scope 尚未启用**。
- **长期能力预留**：批量种子列表/导入导出、可建农场排序、真实生成验证/oracle、命令终端/任务序列化、
  结构化日志/搜索快照/失败案例库、CPU 多线程 + 可选 OpenCL 统一后端接口。

## v0.2 范围

### 真实可用（必须有后端、可验证）

1. **改名与仓库**：LowYWitchHutFinder → **WitchFinder**；`WitchFinder.exe`；版本 `0.2.0`；仓库
`PillerBean/WitchFinder`；合并到 `main`；许可证 Required Notice 更新。
2. **单种子搜索（Java 26.3 · 普通世界）**：种子输入（int64，支持示例填入/清空/Enter 开始）、开始/取消、
   进度（按钮/顶栏/活动栏）、结果按 `(估算 Y, X, Z)` 升序、无命中/停止/失败状态、清空结果。
3. **结果与地图**：点击结果行或「复制 /tp」复制 `/tp <X> <估算 Y> <Z>` 并 toast；选中行/候选详情条；
   地图命中点、搜索范围、缩放/平移/适配/聚焦命中、点击命中点选中结果、选中高亮。
4. **主题与语言**：浅色默认 + 深色切换；简体中文 / 繁體中文 / English；立即生效；`QSettings` 持久化。
5. **活动栏**：进度列表（真实）；命令终端基础命令 `help/status/version/seed/start/cancel/clear/theme/language`
   （真实，Tab 补全 / ↑↓ 历史 / Enter）；反馈与日志为占位。`Ctrl+\``、顶栏终端图标、活动 pill 展开/收起。
6. **设置**：主题、语言、GPU 预览开关（仅保存预览状态）、恢复默认（浅色 + GPU 预览关 + 系统语言，
   不清结果/不中断搜索）；搜索参数、日志、高级其余项只读或占位。
7. **侧栏/硬件面板**：真实 CPU / GPU / RAM 采样（Windows；不可用显示 `—`）；GPU 预览开关与 CPU 搜索状态。
8. **检查更新**：仅用户点击时访问 GitHub Releases API；状态 checking / upToDate / available / noRelease /
   error；打开 Releases / 新版本页面（系统浏览器）；不自动下载/安装。
9. **说明性弹层**：帮助与快速开始、关于 WitchFinder、低 Y 条件说明、GPU 与硬件加速（评估中）。
10. **i18n 管线**：**468** 条中文源文案（最终 `i18n/*.ts`；QML / C++ 分解以 `scripts/i18n_extract.py` 提取为准）；`scripts/i18n_extract.py`
    从 QML/C++ 提取并由 `scripts/i18n/translations.json`（全量 en / zh_TW）生成三份 `.ts`（各 468 条）；外部 `.qm`；
    英文 / 繁體中文界面与运行时切换已实机验证。
11. **构建/打包/测试**：`WitchFinderApp` → `WitchFinder.exe`；`WITCHFINDER_BUILD_GUI/TESTS`；
    `cmake/QmlUi.cmake`；`witchfinder_tests` / CTest `witchfinder_core_tests`；`scripts/build.ps1`、
    `scripts/package.ps1` → `dist/WitchFinder/` + `dist/WitchFinder-v0.2.0-win64.zip`。
12. **文档**：README、USAGE、requirements、architecture、verification、ADR 0001–0004、CHANGELOG
    （v0.2.0 + v0.1.0 历史）；新截图 9 张（`docs/images/screenshot-*.png`，由 Lead 写入）。

### 占位 / 预览（界面可见，未接后端，不生成结果/假数据）

- **基岩版**：搜索设置平台切换、种子列表预览平台、更多选项、GPU/批量说明；切到基岩版**不能开始搜索**。
- **更多版本 / 世界类型 / 精度 / 线程 / 最大结果数 / 范围预设 / 自定义范围 / 耗时预测**：「更多选项」只读、
  范围卡预设仅弹 toast、耗时预测只展开说明；实际固定 Java 26.3 · 普通世界 · 区域 −512…511 · 自动线程 ·
  估算模式 · 全部结果。v0.2 不支持 26.4 快照、1.18–26.1、巨型/单一沼泽群系或自定义矩形。
- **种子列表批量筛选**：可编辑/粘贴种子、本地预览计数（`^[+-]?\d{1,20}$` 粗计，空行/# 跳过）、粘贴示例、
  清空；「导入 TXT」仅 toast；「开始筛选」「导出 CSV」禁用；无批量搜索、无导出、无导入、无结果。
- **农场规划**：模式切换后只显示「可建农场评分 / 覆盖率 / AFK 挂机点」预览说明；不能开始搜索；结果表
  「农场」列恒为 `—`。
- **真实生成验证 / 验证候选**：结果表「验证」列恒为「估算」；验证弹层为可编辑预览表单，「开始验证（规划中）」
  禁用；不执行计算、不修改结果；低 Y 条件说明里明确写着规划中。
- **反馈面板 / 日志**：活动栏占位说明；设置 → 日志只读；不写日志文件、不收集遥测。
- **GPU / OpenCL 加速**：界面保留状态/开关/指标；`gpuEnabled` 仅保存预览状态，`gpuAvailable=false`、
  `searchUsesGpu=false`；搜索始终 CPU；GPU 占用读数是系统级采样；规划路线写明评估中。
- **检查更新**是真实网络功能，但不是自动更新：不下载、不安装、不后台轮询；无 Release 时显示 `noRelease`。

### 明确不做（v0.2）

- 基岩版搜索；其它游戏版本 / 世界类型 / 精度 / 线程 / 范围配置；条件逆推；农场评分；真实生成验证/oracle；
  批量筛选/导入/导出；GPU/OpenCL 计算；日志文件、失败案例库、遥测/账号/云同步；自动更新下载；
  存档修改、游戏注入、服务器连接；CLI（v0.2 仅 GUI）。

## v0.2 口径（核心沿用 v0.1，未改变）

- **估算 Y**：cubiomes 26.3 等效地形噪声下，按实际朝向的 footprint（7×9 或 9×7，共 63 列）求平均地表
  高度，`sum / 63` 向零取整；是近似排序/筛选指标，不是官方“结构框架最低 Y”。
- **候选位置/群系门**：cubiomes 26.3 `Swamp_Hut` 结构位置算法（salt 14357620、spacing 32、separation 24）+
  候选 chunk 中心采样群系，仅 `swamp`。
- **固定配置**：Minecraft Java 26.3、普通世界、区域 X/Z −512…511（1,048,576 个区域，约 ±262,144 格）、
  估算 Y ≤ −40、自动线程（全部逻辑核心）。
- **排序**：估算 Y 升序 → X 升序 → Z 升序；同一输入结果确定。
- **不包含**：雕刻层（carver）、含水层、真实结构 piece 生成与碰撞；不保证进游戏一定生成。
- **已知数据不变**：11 个公开参考点 8/11 精确、10/11 ±1 格内、11/11 ±10 格内（#11 −9）；种子
  `-143551518615525778` → 1 条 `(15008, -2784)` 估算 Y −55（公开参考约 −54）；种子 `123456789` → 0 条。
- **声明**：v0.2 **不宣称**精度或性能提升；没有官方 oracle / 真实生成对拍。

## v0.2.0 实现状态（2026-12-17，预览版）

- 已落地：WitchFinder 改名、QML 紫色界面（侧栏/顶栏/工作台/地图/结果/详情/活动栏/弹层）、浅色默认+深色、
  三语外部翻译、`QSettings` 持久化、命令终端基础命令、检查更新（GitHub-only）、硬件采样与 GPU 预览开关、
  占位模块（基岩版/种子列表/农场/验证/更多选项/日志/反馈/GPU）、新的构建/打包/测试骨架。
- 实机 / 截图验证（2026-12-17）：CUA 对本应用不可用，改用环境变量钩子 + 截图验证各页面 / overlay / 状态；
  浅色初始、搜索中、完成态（种子 `-143551518615525778` → `15008 / −55 / −2784`；地图标记、复制 `/tp`、
  详情条、活动 pill 正常）、英文 / 繁體中文界面与运行时切换（`QQmlEngine::retranslate`，整窗重译）均已验证；
  检查更新已实测（当前仓库无 Release → 显示「GitHub 上暂无 Release」）。最终 9 张截图由 Lead 从最终构建拍摄并
  写入 `docs/images/`（1280×860，已替换旧图）。
- QA（`docs/qa-report.md` 第二部分 §12–§22；该报告另保留 v0.1 历史）：核心回归两次通过（392–400 项条件断言；
  CTest 1/1）、默认范围 12 线程中位 4.834 s（§15）；三语 468 条 i18n 全量通过（literal 覆盖、占位符、probe 逐
  locale、外部 `.qm`、exe 不内嵌、运行时整窗切换；25 checks）；**UI 33 场景 / 235 checks 全 PASS**、静态 45 checks
  通过；最终 zip 独立解压复跑 6 场景 45 checks 全 PASS。修复前共有 3 次 `amdihk64.dll_unloaded` WER 崩溃
  （强制结束截图轮 2 次 + QA `settings` 场景 1 次/28 场景；BEX64 `0xC0000005`；截图已生成、stderr 空；该场景
  重跑 3/3 exit 0）。Lead 已在 `main.cpp` 加规避：`app.exec()` 正常返回后若 `GetModuleHandleW(L"amdihk64.dll")`
  非空 → `fflush` + `TerminateProcess(rc)` 跳过第三方 DLL 卸载；30 次混合页面 / 深色 / settings 运行全部 exit 0；
  QA 在规避后 build 上 33/33 场景 exit 0、13:25:30 后无新 WER；非 AMD 环境正常 return rc；最终 build 13:34:25
  （含 AMD 规避 + `Field` Enter-only / B8 修复）。**这是针对性规避（非根因修复），不保证消除其它第三方钩子 / 驱动
  导致的退出异常，不宣称所有机器 / 重复启动 100% 稳定**。QA 结论：覆盖范围内无应用逻辑级阻断缺陷，建议可按
  v0.2.0 发布；残余风险见 QA §19–§20；打包验证见 §18（发布附件为准）。
- CI：`scripts/github-actions-ci.yml.example` 已准备，**尚未启用**（token 缺 `workflow` scope）；当前以本地
  构建/测试为准。脚本以 Windows PowerShell 5.1 验证；PS7 未实测。
- 未验证 / 待办：真实生成 oracle、GPU/OpenCL、批量/农场/验证等占位功能接入；CUA 不可用 → 未做真实鼠标键盘
  输入级回归；更新检查仅实测 404 → noRelease（无显式超时）；English 1000×650 省略号截断；exe 无 VERSIONINFO；
  AMD 驱动退出期残余风险建议在真实发布环境再确认（详见 QA §19–§20）。

## 后续里程碑（不在 v0.2 开工）

- **准确性里程碑**：官方 26.3 真值源 → 逆向结构实际生成与结构高度 → 官方 oracle / 对拍 / 失败案例库；
  在此之前「验证」列仅表示估算。
- **接入占位**：基岩版、更多版本/预设/精度/线程/范围、批量种子与导入导出、农场评分/覆盖率/AFK、真实生成
  验证、日志/反馈、更多语言。
- **性能/后端**：OpenCL 设备探测 → 内核移植 → 与 CPU 逐位对拍 → 可切换 GPU 后端；CPU 线程池优化。
- **工程化**：任务 JSON / 命令终端扩展、结构化日志/搜索快照、CI 启用（workflow scope）、自动更新评估。
