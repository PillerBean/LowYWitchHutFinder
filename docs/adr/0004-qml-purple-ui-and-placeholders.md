# ADR 0004: QML 紫色女巫界面与「诚实占位」策略（v0.2）

- 日期：2026-12-17
- 状态：已接受（v0.2.0 预览版）；**v0.3 延续**：同一紫色 QML 主题与「诚实占位」策略；v0.3 新增真实功能见 ADR 0005–0007

## 背景

v0.1.0 是最小 Qt Widgets 窗口（单页：种子、开始/停止、进度、结果）。用户随后要求：

1. 项目改名 **WitchFinder**；
2. 照搬同作者 SlimeFinder 当前的 QML 布局/组件骨架，改为**紫色女巫主题**（深紫侧栏、浅色默认 + 深色切换）；
3. 保留基岩版切换、检查更新（GitHub）、GPU/OpenCL 状态与硬件面板、种子列表批量、农场规划、候选验证、
   更多选项、活动栏（进度/反馈/日志/命令终端）等入口；
4. 批量、农场、验证、日志、终端等可以占位，但**真实可用的单种子搜索不能退步**。

v0.2 是预览版：无法在同一版本内把上述全部能力接通后端（尤其批量、农场评分、真实生成验证、OpenCL 都涉及
新的正确性/性能工作）。需要明确「哪些真实、哪些只是预览」，避免用户把占位界面误当功能，也避免为撑门面
伪造结果。

## 决定

1. **UI 技术栈改为 Qt Quick / QML**：`src/ui/qml/**`（`Main.qml`、`Theme.qml`、`pages/`、`components/`、
   `assets/icons*/`），采用 Qt Quick Controls 2 的 Basic 风格 + 深度自定义控件。页面骨架、主题/组件约定与
   部分通用 QML 组件/图标**改编自同一作者的 SlimeFinder**（PillerBean，PN 1.0.0）；只复用 UI 布局/视觉代码
   与通用控件/图标，**不引入** SlimeFinder 的搜索、史莱姆区块/图案、缓存、GPU 或基岩版逻辑；不把 SlimeFinder
   作为运行时/构建依赖。详见 `THIRD_PARTY_NOTICES.md` 与 `src/ui/qml/assets/icons/README.md`。
2. **紫色女巫主题**：深紫侧栏（`#241536 → #1A1027 → #150C20` 渐变）、紫色品牌色阶、琥珀色 Y 徽标与命中点；
   **浅色为默认**，深色保留同一侧栏与强调色；`Theme.qml` 单例提供 token；主题即时切换并写入 `QSettings`
   （`ui/theme`）。地图画布无论主题均为深紫。
3. **范围诚实**：v0.2 唯一完整的真实功能是**单种子 Java 26.3 普通世界搜索**：种子输入（int64）、开始/取消、
   进度、结果排序、点击复制 `/tp`、地图标记/缩放/平移/适配/选中联动、候选详情条、清空结果、主题/语言切换、
   活动栏进度、终端基础命令、设置持久化、检查更新、硬件采样。
4. **占位 / 预览清单**（界面可见、未接后端、**不生成结果/假数据**）：基岩版切换；更多版本/世界类型/精度/线程、
   范围预设/自定义范围、最多结果数、耗时预测；种子列表批量筛选（仅本地编辑与预览计数，导入/导出/筛选均不可用）；
   农场规划（可建农场评分/覆盖率/AFK 说明）；真实生成验证 / 验证候选（表单可编辑但按钮禁用、不计算）；
   反馈面板、日志文件、日志启用；GPU/OpenCL 加速（保留状态、开关、指标与规划说明）；自动更新下载（不提供）。
   每个占位入口在界面中有「预览 / 规划中 / 评估中 / 尚未接入」等明确标识与说明文案。
5. **拦截点**：占位不进入 core。`QmlBridge::startBlockReason()` 对 `platform == 1`（`bedrock`）与 `mode == 1`
   （`farmMode`）返回非空，`canStart()` 为 false，`start()` 直接返回且不调用 `SearchJob`；`SearchPage` 的
   `activeHits` 在基岩版/农场模式下为空；`SeedsPage.qml` 不引用 `backend`；`ValidateCandidateOverlay` 的
   「开始验证」`enabled:false`；`feedbackLog`/`logText` 无写入路径；`gpuAvailable`/`searchUsesGpu` 恒 false；
   更多选项只读；预设点击仅 toast；`version()` 恒 `"26.3"`，无写 `SearchConfig` 的 UI 路径。
6. **GPU / OpenCL 策略**：保留 `GpuOverlay`、侧栏 `HardwareActivityPanel`、设置 → 后端与 GPU、GPU/RAM/CPU
   指标。`gpuEnabled` 仅作为**界面预览状态**保存（`QSettings: preview/gpuEnabled`）并驱动侧栏预览动画；
   搜索**始终使用 CPU 多线程**，不改变结果或速度。等准确性里程碑（真实生成 oracle）完成后再评估 OpenCL：
   设备探测 → 内核移植 → 与 CPU 逐位对拍 → 可切换 GPU 后端。
7. **检查更新策略**：仅 GitHub Releases，且仅在用户点击「检查更新」时请求
   `https://api.github.com/repos/PillerBean/WitchFinder/releases/latest`（`User-Agent: WitchFinder/0.2.0`）；
   200 → 比较 `tag_name` 与 `0.2.0`（`available`/`upToDate`）；404 → `noRelease`；其它/网络错误 → `error`；
   用系统浏览器打开发布页/新版本链接；**不自动下载、不自动安装、不后台轮询**；除此之外只有「打开外部链接」
   会使用系统浏览器，搜索和占位完全离线。
8. **活动栏与终端**：`ActivityDock` 四个标签——进度（真实累积日志：开始、25/50/75%、完成/停止/失败）；
   反馈（占位）；日志（占位、不写文件）；命令终端（**基础命令真实**：`help/status/version/seed/start/cancel/
   clear/theme/language`，`Tab` 补全、`↑↓` 历史）。终端仍标注「预览」，后续才扩展为完整命令中心。
9. **持久化 / 采样**：`QSettings` 只存主题、语言、GPU 预览开关；「恢复默认设置」恢复浅色 + GPU 预览关 +
   系统语言，不清结果、不中断搜索。`ResourceMonitor` 做本机 CPU（`GetSystemTimes`）/ RAM（`GlobalMemoryStatusEx`）/
   GPU（PDH `GPU Engine(*)\Utilization Percentage` 聚合）采样，1 s 刷新；GPU 读数是系统级占用，不是本程序 GPU 搜索。
10. **i18n**：继续外部翻译策略（见 ADR 0003）；中文源为 key，最终 468 条；脚本生成 `.ts`、`lrelease` 生成外部
    `.qm`；QML 文件与图标编入 exe；`WitchFinder/` 元数据复制到 exe 旁；`.qm` 不嵌入。
11. **构建/测试**：`WitchFinderApp` → `WitchFinder.exe`；`WITCHFINDER_BUILD_GUI/TESTS`；`cmake/QmlUi.cmake`；
    `witchfinder_tests` / CTest `witchfinder_core_tests`（无 Qt）；`reference/cubiomes` 不参与构建。
12. **公开文档**：README/USAGE 用「真实可用 vs 占位/预览」清单与状态徽标说明；验证文档明确「v0.2 QA 见报告
    第二部分（§12–§22）；v0.1 数字为历史」；不声称精度/性能提升，不声称未验证的占位功能已实现。
13. **验证方式**：CUA 对本应用不可用，改用 `main.cpp` 的环境变量钩子 + 截图验证各页面 / overlay / 状态（浅色/深色、
    简中/繁中/English 与运行时切换、活动栏、弹层、检查更新 `noRelease` 等）；最终截图由 Lead 从最终构建写入
    `docs/images/`；QA v0.2 回归章节已写入 `docs/qa-report.md` 第二部分（§12–§22）：**33/33 场景 exit 0、235 checks
    全 PASS**、静态 45 checks、i18n 25 checks；B8（种子失焦误触发开始）验收后已修（`Field.qml` 仅 `onAccepted`）；
    打包验证见 QA §18。

## 备选方案与取舍

- **备选 A：保留 v0.1 Qt Widgets 最小界面，只做改名/换色**。改动小、风险低，但不符合用户“照搬 SlimeFinder
  QML 布局、紫色女巫主题、保留各功能入口”的要求；放弃。
- **备选 B：为占位页面填充模拟数据（假结果、假农场评分、假日志）**。视觉更“满”，但会误导用户、违背真实性；
  放弃，采用显式「预览/规划中/评估中」占位。
- **备选 C：在 v0.2 内一次性接通全部占位（批量、农场、验证、OpenCL 等）**。范围过大且依赖尚未完成的准确性
  里程碑（真实生成 oracle）与性能工作；放弃，留待后续里程碑逐项接入。
- **备选 D：在运行时/构建时依赖 SlimeFinder 的 QML 组件**。会引入跨仓库耦合与许可/版本风险；改为**同作者
  许可（PN 1.0.0）内的 UI 适配**：复制/修改布局、主题 token 与通用组件/图标到本仓库，声明出处，不链接其逻辑。
- **备选 E：不做检查更新，保持完全离线**。用户要求保留检查更新入口；采用「仅用户点击、仅 GitHub Releases、
  不自动下载」的受限实现，并在界面/文档写明唯一联网行为。

## 后果

- 优点：界面与 SlimeFinder 体验一致、主题辨识度高；真实功能仍聚焦单种子搜索且不退步；占位不伪造数据，用户能
  一眼分辨；核心/算法/测试未受 UI 重构影响；QML 编入 exe + 外部 `.qm` 兼顾单目录分发与翻译可维护性。
- 代价 / 风险：UI 代码量与文案量（468 条 × 3 语言）显著增加；QML 运行时、`WitchFinder/` 元数据、Qt QML 插件部署
  更复杂（缺目录会 `QML root failed to load`）；占位入口多，需在后续版本逐项接后端并维护状态一致性；QML
交互逻辑当前没有自动化 UI 测试，依赖环境变量钩子 + 截图与 v0.2 QA；GPU 仅预览可能让用户误以为已加速，界面与
  文档必须持续标注「评估中 / 搜索始终 CPU」。
- 后续：v0.2 QA 已完成并建议发布 v0.2.0（报告 §12–§22；残余风险见 §19–§20）；再按准确性里程碑（官方 oracle）与「接入占位」路线推进
  （见 `docs/requirements.md` 后续里程碑）；OpenCL 后端在准确性里程碑后另行评估。

## v0.3 修订（2026-12-17）

- 主题 / 布局 / 组件 / 活动栏 / 弹层 / 终端 / 设置 / 更新 / GPU 预览等框架延续；v0.3 将**版本下拉、中心 / 半径、Bedrock 模拟距离、
  Bedrock 覆盖结果、真实群系上色地图与图例**从占位 / 只读变为真实功能（ADR 0005–0006）。
- 占位清单更新：批量种子列表、Java 农场规划、真实生成验证、更多世界类型 / 线程 / 最大结果数 / 范围预设、日志 / 反馈、GPU/OpenCL
  仍为预览；**「更多选项」不再声称平台 / 版本 / 范围只读**，改为「平台、版本与搜索范围已开放；其余规划中」。
- 「诚实占位」原则继续：占位不产生结果 / 不伪造数据；Bedrock 覆盖结果为几何模型并明确标注（非 BDS oracle、非农场产出预测）；
  新增限制（大簇启发式、legacy 近似、1.20.50 前 96 格、y=63 地图 vs y≈316 门等）进入 README / USAGE / verification。
- 旧「可建农场评分 / 覆盖率 / AFK 挂机点」仍规划中；`验证候选` 仅 Java；Bedrock 结果不显示 Java 的 Y / 验证 / 农场列。
- 2026-12-17 v0.3 QA（§23–§38）与残余风险见报告；CMD/终端 9 命令、AMD 规避、`Field` Enter-only 等继续沿用。

## v0.3.1 修订（2026-12-17 晚）

- 同一紫色 QML 主题 / 布局 / 组件 / 占位策略延续；v0.3.1 的 UI 修复与精度升级（见 ADR 0005/0008 修订）：
  地图矩形铺满 / fit 感知 0.5–8 px/block 缩放 / 减号禁用 / 缩放读数；D 行「模拟距离 D = N」与 4..12 对齐刻度；
  Java 精确档徽标「第三方精确档」/「近似估算」、精度提示框、低 Y 卡「精确 Y 门槛」、结果表「小屋精确坐标 (X / 精确 Y / Z)」「精确」徽标、地图胶囊「精确 Y」、
  Help「Java 精度档（v0.3.1）」/ LOWY 精确 4 节与近似保留 / MoreOptions / Settings 动态、About v0.3.1。
- 占位不变量：批量种子列表、Java 农场规划、真实生成验证、更多世界类型 / 线程 / 最大结果数 / 范围预设、反馈 / 日志、GPU/OpenCL 仍预览；
  「精确」徽标只表示第三方精确档，**不等于已进游戏验证**；Bedrock 覆盖 / 地图仍是模型；26.4 默认仍近似（UI 必须显示「近似估算」）。
- v0.3.1 截图 13 张（11 同名重拍 + `screenshot-java-exact.png` + `screenshot-bedrock-96.png`）；QA §39–§53 记录最终 UI / 目检（UI 静态 73、smoke 52 场景 / 368 checks）；
  v0.3.0 的 96 未建模 / 方形地图 / 48–96 网格等描述已由 v0.3.1 修订。
