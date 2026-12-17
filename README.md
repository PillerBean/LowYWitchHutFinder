# WitchFinder · 低 Y 女巫小屋查找器

面向 Minecraft Java 版的本地桌面工具。**v0.2.0（预览版）**换上了全新的**紫色女巫主题 QML 界面**：
深紫侧栏、浅色默认 + 深色主题、搜索工作台、世界分布地图、结果表、候选详情、活动栏与命令终端。
当前真正可用的核心仍是**单种子 Java 26.3 低 Y 搜索**；基岩版、种子列表批量筛选、农场规划、
真实生成验证、GPU/OpenCL 等以「预览 / 规划中」占位呈现——**界面可见，但未接后端，不会生成结果或伪造数据**。

> **近似模式 + 预览版声明**
> v0.2.0 没有改变估算算法：估算 Y 仍是 cubiomes 等效地形噪声下按朝向 footprint（7×9 / 9×7）计算的
> 平均地表高度，**不是**官方 26.3 的精确结构高度，也不保证候选在游戏中真实生成；**没有**精度或性能
> 提升的声明。请把结果当作候选线索，进游戏确认。详见[已知限制与准确性声明](#已知限制与准确性声明)。

![搜索工作台（浅色）：种子 -143551518615525778 命中 1 条，估算 Y -55，地图上有命中标记与候选详情条](docs/images/screenshot-main.png)

上图为 v0.2.0 预览版实际界面（简体中文、浅色主题）：种子 `-143551518615525778`，固定配置下命中 1 条——
估算 Y `-55`，坐标 `(15008, -2784)`，`/tp 15008 -55 -2784`；结果行、地图标记、候选详情条与活动 pill 联动。

## 当前版本速览

| 项目 | v0.2.0 |
|---|---|
| 项目名 | **WitchFinder**（低 Y 女巫小屋查找器；英文副题 Low-Y Witch Hut Finder） |
| 仓库 / 分支 | <https://github.com/PillerBean/WitchFinder> · `main` |
| 游戏版本 | Minecraft Java **26.3** · **普通世界**（固定；界面里的其它版本/世界类型为规划中） |
| 搜索范围 | 区域 X/Z **−512 ～ 511**，1,048,576 个区域；约 ±262,144 方块（每区域 512×512 格） |
| 低 Y 门槛 | **估算 Y ≤ −40**（固定）；结果按 `(估算 Y, X, Z)` 升序 |
| 界面 | **Qt 6 QML（Qt Quick / QuickControls2）**：深紫侧栏、紫色女巫主题；**浅色为默认**，可切换深色 |
| 真实可用 | 单种子搜索、取消、进度、地图、结果排序、点击复制 `/tp`、候选详情、主题/语言切换、活动栏与终端基础命令、检查更新（仅 GitHub Releases） |
| 占位 / 预览 | 基岩版、更多版本/世界类型/精度/线程、种子列表批量筛选、农场规划、真实生成验证、反馈面板、日志文件、GPU/OpenCL 加速 |
| 语言 | 简体中文 / 繁體中文 / English；三语各 **468** 条源文案（中文源为 key）；外部 `.qm` 运行期加载；英文 / 繁中界面与运行时切换已实机验证 |
| 平台 | Windows 10/11 x64；MSVC C++20 + CMake + Qt 6.11.2 `msvc2022_64` |
| 许可 | 原创代码 **PolyForm Noncommercial 1.0.0**；cubiomes（MIT）；UI 布局/组件改编自同作者 SlimeFinder（PN 1.0.0） |

**状态：** v0.2.0 是**预览版**（已合并到 `main`，未上传 GitHub Release 资产）；v0.1.0 的标签与历史见
[CHANGELOG.md](CHANGELOG.md)。v0.2 的回归 / i18n / 打包 / 性能数据见
[docs/qa-report.md](docs/qa-report.md) 的 **v0.2 章节**（第二部分 §12–§22）；该报告同时保留 v0.1 的历史实测。

## v0.2 新变化

- **改名**：LowYWitchHutFinder → **WitchFinder**；可执行文件 `WitchFinder.exe`，便携目录 `dist\WitchFinder\`，压缩包 `dist\WitchFinder-v0.2.0-win64.zip`；仓库地址改为 <https://github.com/PillerBean/WitchFinder>。
- **QML 紫色女巫界面**：界面从 v0.1 的单个 Qt Widgets 窗口改为照搬 SlimeFinder 当前 QML 布局的骨架（侧栏 / 顶栏 / 卡片 / 弹层 / 活动栏），改为深紫侧栏 + 紫色强调 + 琥珀 Y 徽标；**浅色默认，可切深色**。
- **三个页面**：搜索工作台、种子列表（预览）、设置；侧栏带硬件面板（CPU/GPU/RAM 实时采样）、帮助、GPU 状态、关于、检查更新、主题切换与版本号。
- **搜索工作台**：搜索设置卡（平台、版本、种子、低 Y 查找 / 农场规划、更多选项）、低 Y 筛选卡、搜索范围卡、世界分布地图（命中点、缩放/平移/适配）、结果表、候选详情条、开始/取消/进度。
- **地图与复制**：结果行 / 复制按钮点击即复制 `/tp` 并弹出 toast；地图命中点可点击选中并联动结果行；选中行在地图上高亮。
- **活动栏**（顶部终端图标、右下活动 pill 或 `Ctrl+\``）：进度、反馈、日志、命令终端四个标签；**进度与终端基础命令是真实的**，反馈与日志是占位。
- **命令终端**：`help` / `status` / `version` / `seed` / `start` / `cancel` / `clear` / `theme` / `language` 可用；支持 `Tab` 补全、`↑`/`↓` 历史。
- **设置持久化**：主题、界面语言、GPU 预览开关通过本机 `QSettings` 保存；不再每次启动回到默认。
- **检查更新**：仅查询 GitHub Releases API（用户点击时才联网）；不自动下载/安装；无 Release 时显示「GitHub 上暂无 Release」——当前仓库尚无 Release，已实测得到该状态。
- **GPU 状态 / 硬件面板**：CPU / GPU / RAM 采样展示；GPU 预览开关只保存界面状态，**搜索始终使用 CPU**。
- **诚实的占位**：基岩版、批量、农场、验证、日志、GPU 等均明确标注「预览 / 规划中 / 评估中」，不会产生假结果。
- **工程**：`WitchFinderApp` → `WitchFinder.exe`；CMake 选项 `WITCHFINDER_BUILD_GUI/TESTS`；测试目标 `witchfinder_tests` / CTest `witchfinder_core_tests`；`cmake/QmlUi.cmake`；脚本与测试名同步；版本号 `0.2.0`。

## 功能状态：哪些是真的，哪些只是占位

### 真实可用

| 功能 | 说明 |
|---|---|
| 单种子搜索（Java 26.3 · 普通世界） | 输入 64 位有符号整数种子 →「开始搜索」；固定区域 −512…511、估算 Y ≤ −40、全部逻辑核心 |
| 取消 / 进度 | 运行中「取消」；已找到的结果保留；进度条、百分比、已扫描区域数、用时、实时命中数 |
| 结果与复制 | 按 `(估算 Y, X, Z)` 升序；点击结果行或「复制 /tp」复制 `/tp <X> <估算 Y> <Z>` 并提示「已复制 /tp」 |
| 地图 | 固定范围 + 命中点（琥珀色）；滚轮缩放、放大/缩小按钮、放大后拖动平移、「适配」复位、自动聚焦命中；点击命中点选中对应结果 |
| 候选详情 | 选中行后显示 `#排名 · 估算 Y · 群系：沼泽（群系门通过） · 真实生成：未验证（规划中） · 农场评分：未接入` |
| 清空结果 | 「清空结果」重置当前会话（结果 / 进度 / 状态），不影响种子文本 |
| 主题 | 浅色（默认）/ 深色；侧栏、卡片、地图、弹层同步换肤；持久化 |
| 界面语言 | 简体中文 / 繁體中文 / English；选择后立即重译界面；持久化；外部 `.qm` |
| 帮助 / 关于 / 低 Y 条件 / GPU 状态 / 更多选项 / 验证候选 | 弹层可打开；其中帮助、关于、低 Y 条件、GPU 状态为说明性真实内容；「更多选项」为只读列表，「验证候选」为可编辑但不执行的预览表单 |
| 检查更新 | 仅访问 `api.github.com` 的 GitHub Releases 最新发布；显示检查中 / 已是最新 / 发现新版本 / 暂无 Release / 失败；「打开发布页 / 查看新版本」用系统浏览器打开 |
| 活动栏 · 进度 / 命令终端 | 进度日志（开始、25/50/75%、完成/停止/失败与用时）；终端基础命令（见下） |
| 硬件面板 / 资源采样 | 侧栏 CPU / GPU / RAM 动画与底部实时读数（Windows 采样；不可用时显示 `—`）；GPU 预览开关持久化 |
| 设置 | 主题、语言、GPU 预览开关、恢复默认设置（恢复浅色 + GPU 预览关闭 + 系统语言，不清结果、不中断搜索） |

### 占位 / 预览（界面可见，未接后端；不会产生结果）

| 入口 | 界面现状 | 实际行为 |
|---|---|---|
| 基岩版切换 | 搜索设置卡「Java / 基岩版」分段、种子列表预览平台、更多选项、GPU/批量说明 | 切到基岩版只显示预览提示；**不能开始搜索**，不产生结果 |
| 农场规划模式 | 「低 Y 查找 / 农场规划」分段、预览卡、地图空态 | 只展示「可建农场评分 / 覆盖率 / AFK 挂机点」规划说明；**不能开始搜索**；可点「返回低 Y 查找」 |
| 更多版本 / 世界类型 / 精度 / 线程 / 范围预设 | 「更多选项」弹层、范围卡「附近 / 局部 / 全局 / 世界」、耗时预测 | 均只读或仅弹 toast；实际搜索固定 Java 26.3 · 普通世界 · 区域 −512…511 · 自动线程 · 估算模式 |
| 种子列表批量筛选 | 种子列表页：文本区、本地预览计数、导入 TXT、粘贴示例、清空、筛选条件、开始筛选、导出 CSV、结果表 | 可编辑/粘贴种子并看本地计数；**导入 TXT 只弹提示**、「开始筛选」禁用、无批量搜索、无导出、无结果 |
| 真实生成验证 / 验证候选 | 结果表「验证」列 =「估算」；详情条「验证候选」按钮；验证弹层（种子/X/估算 Y/Z + 「开始验证（规划中）」） | 弹层仅预览；按钮禁用；不执行计算、不修改结果 |
| 可建农场评分 | 结果表「农场」列 = `—`；低 Y 筛选卡「可建农场评分 · 规划中」 | 未接入 |
| 反馈面板 / 日志 | 活动栏「反馈」「日志」标签；设置 → 日志 | 占位说明；不写日志文件、不收集遥测；`logText` / `feedbackLog` 为空 |
| GPU / OpenCL 加速 | GPU 状态弹层、侧栏 GPU 预览开关、设置 → 后端与 GPU、GPU 占用读数 | **搜索始终使用 CPU**；开关只保存预览状态，不改变结果或速度；GPU 占用是系统级采样 |
| 耗时预测 / 最大结果数 / 自定义范围 | 范围卡、更多选项 | 规划中 / 只读；v0.2 无预估、不限制结果数、不支持自定义范围 |

> 占位入口的共同约定：**不联网、不启动后台任务、不显示虚构数据**。唯一会发起网络请求的界面操作是
> 「检查更新」（以及点击 GitHub 链接在系统浏览器打开页面）；搜索本身完全离线。

## 界面截图

| 搜索进行中 | 无命中 |
|---|---|
| ![搜索进行中：进度按钮显示已扫描区域、百分比与用时，可点取消](docs/images/screenshot-progress.png) | ![无命中：固定范围内没有估算 Y ≤ −40 的候选，结果区显示空状态](docs/images/screenshot-no-hits.png) |

| 非法种子（错误提示） | 种子列表（预览） |
|---|---|
| ![非法种子：输入框边框变红，操作区出现红色错误条，开始搜索不可用](docs/images/screenshot-invalid-seed.png) | ![种子列表页（预览）：可粘贴种子并查看本地预览计数，批量筛选尚未接入](docs/images/screenshot-seeds.png) |

| 设置页 | 深色主题 |
|---|---|
| ![设置页：主题、语言、GPU 预览开关与各模块开放状态](docs/images/screenshot-settings.png) | ![深色主题下的搜索工作台（完成态）](docs/images/screenshot-dark.png) |

| English 界面 | 活动栏 |
|---|---|
| ![English 界面（完成态）：整窗英文的搜索工作台与结果](docs/images/screenshot-english.png) | ![活动栏（进度标签，完成态）：展开的进度日志与四个标签](docs/images/screenshot-activity.png) |

> 截图文件位于 `docs/images/`。完整操作步骤、字段与状态说明见 **[docs/USAGE.md](docs/USAGE.md)**。

## 快速开始

### 方式 A：运行便携包

若已有 `dist\WitchFinder\` 目录或 `dist\WitchFinder-v0.2.0-win64.zip`：

1. 解压 / 打开**整个目录**，双击 `WitchFinder.exe`（无需安装、无需 JDK / Python）。
2. 保持目录完整：同级的 Qt DLL / QML 插件、**`WitchFinder\`（QML 模块元数据 qmldir/qmltypes）**、`i18n\`、`licenses\` 都要在；不要只移动 exe。缺少 `WitchFinder\` 目录时 QML 界面无法加载。
3. 在「搜索工作台」的「世界种子」输入 `-143551518615525778`，点「开始搜索」（或点「填入示例」；输入框内按 Enter 也可开始）。
4. 等待进度到 100%：应看到 1 条结果——`估算 Y -55`、`X 15008`、`Z -2784`、`/tp 15008 -55 -2784`；地图出现命中标记，点击结果行即可复制 `/tp`。
5. 换成 `123456789` 再搜索：固定范围与阈值下无命中，显示「没有找到估算 Y ≤ -40 的候选」空状态。
6. 可继续体验：点击结果行复制 `/tp`；地图缩放 / 拖动 / 适配；右上角终端图标或 `Ctrl+\`` 打开活动栏，切到「命令终端」输入 `help`；侧栏切换主题；设置页切换语言。

> `dist/` 是本地打包产物（被 `.gitignore` 忽略，不随仓库提交）。没有现成包时按[从源码构建](#从源码构建)生成；
> 打包命令见[打包便携目录](#打包便携目录)。

### 方式 B：从源码构建后运行

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build.ps1
.\build\bin\Release\WitchFinder.exe
```

脚本自动寻找 CMake、Visual Studio 生成器与 Qt 6.11.2，并默认运行核心测试。Windows PowerShell 5.1 已验证；
PowerShell 7 未实测（脚本只使用 5.1 兼容语法）。细节见[从源码构建](#从源码构建)。

## 估算 Y 与固定范围（核心未变）

- 对每个候选区域，先用 cubiomes 26.3 等效的 `Swamp_Hut` 结构位置算法（salt 14357620、spacing 32、separation 24）求出候选原点，再在候选区块中心采样群系，只保留 `swamp`（不是红树林沼泽）。
- 对通过群系门的候选，按 `setLargeFeatureSeed(seed, chunkX, chunkZ).nextInt(4)` 等效公式求朝向：**南 / 北 → 7×9 footprint，东 / 西 → 9×7 footprint**（X×Z，共 63 列）。
- 取这 63 列在 cubiomes 等效 26.3 地形噪声下的地表高度，求和后做整数除法 `sum / 63`（**向零取整**）——这就是界面上的「估算 Y」。
- 只保留 **估算 Y ≤ −40** 的候选，并按 `(估算 Y, X, Z)` 升序输出。界面中的「越低越稀有」是经验性提示，不是统计承诺。
- 搜索范围固定 **区域 X/Z −512 ～ 511**：1024×1024 = 1,048,576 个区域；换算为方块坐标 X/Z ∈ [−262,144, 262,143]（边长 524,288 格，约 ±262,144 格）。范围之外不会搜索。

「估算 Y」是**近似排序指标**，不是官方结构高度，也不是玩家脚底 Y：它不含雕刻层（carver）、含水层、真实结构 piece
生成与碰撞。11 个公开参考点中 8 个完全一致、10 个在 ±1 格内、11 个在 ±10 格内；第 11 点偏差 −9 格。
已知种子 `-143551518615525778` 的 `(15008, -2784)`：公开参考约 `-54`，本工具估算 `-55`（差 −1）。
**v0.2 未修改该算法，因此精度与 v0.1 相同；没有“更准”或“更快”的声明。**

## 语言、主题与设置

- **主题**：浅色为默认；深色保留同一套紫色强调色与深紫侧栏。切换入口：侧栏「切换深色/浅色主题」、设置 → 通用 → 界面主题。主题保存在本机 `QSettings`。
- **语言**：简体中文 / 繁體中文 / English。首次启动按系统语言选择（`zh_TW`/`zh_HK`/`zh_MO` → 繁體中文；其它 `zh*` → 简体中文；其余 → English），之后可保存选择；也可以随时在设置 → 通用或命令终端 `language <zh_CN|zh_TW|en>` 切换。切换会立即重译界面，不重启、不清空当前会话。
- **外部翻译**：`i18n/zh_CN.ts`、`i18n/zh_TW.ts`、`i18n/en.ts` 由脚本生成，构建时 `lrelease` 编译为 `i18n/*.qm` 并复制到 exe 旁；运行期从磁盘加载，**不嵌入 exe**。中文源文案即 key（`qsTranslate("WitchFinder", "……")` / `I18n::t("……")`），当前 468 条源文案。
- **本机保存**：`QSettings` 仅保存主题、界面语言、GPU 预览开关三项（`ui/theme`、`ui/language`、`preview/gpuEnabled`）；不保存搜索结果、历史或日志。设置页「恢复默认设置」会恢复浅色、关闭 GPU 预览、切回系统语言，不影响当前结果、不中断搜索。
- **翻译源维护**：`scripts/i18n_extract.py --inventory` 提取 QML/C++ 源文案并列出缺失；`scripts/i18n/translations.json` 保存三语对照；`--build` 生成三个 `.ts`（要求占位符一致且无缺失）。随后正常构建即可产出 `.qm`。详见 [docs/architecture.md](docs/architecture.md#9-外部-i18n-与源文案管线)。

## 从源码构建

### 环境

- Windows 10/11 x64。
- Visual Studio（MSVC，C++20）与 Windows SDK；本项目在 **Visual Studio 18 2026（VS 18.10.1，cl 19.51.36257）** 下构建与验证。
- CMake ≥ 3.21（验证使用 4.3.1）。
- Qt **6.11.2 msvc2022_64**，含 **Qt Quick、Quick Controls 2、Quick Layouts、Svg、Network、LinguistTools**（CMake 要求 Qt ≥ 6.7；Qt 仅 GUI 需要）。
- 无需 JDK / Python 即可构建；仅当修改/重新生成翻译源时需要 Python 运行 `scripts/i18n_extract.py`。`reference/cubiomes` submodule 不参与构建，不必初始化（需要核对时可 `git submodule update --init reference/cubiomes`）。

### 一键脚本

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build.ps1
```

- 自动探测 CMake、Visual Studio 生成器（2026 / 2022 / 2019）与 Qt；找不到 Qt 时用 `-QtPrefix C:\Qt\6.11.2\msvc2022_64`（或环境变量 `QT_PREFIX`）指定。
- `-NoGui`：只构建 core / app / tests，不需要 Qt；`-SkipTests`：跳过构建后的 `witchfinder_tests.exe` 运行。
- 产物：`build\bin\Release\WitchFinder.exe`、`build\bin\Release\witchfinder_tests.exe`、`build\bin\Release\i18n\*.qm`、`build\bin\Release\WitchFinder\`（QML 模块元数据，运行必需）。
- 脚本已在 Windows PowerShell 5.1 验证；PowerShell 7 未实测。

### 手动 CMake

```powershell
cmake -S . -B build -G "Visual Studio 18 2026" -A x64 `
  -DCMAKE_PREFIX_PATH=C:/Qt/6.11.2/msvc2022_64
cmake --build build --config Release --parallel
```

- 没有 2026 生成器时换成已安装的生成器（如 `"Visual Studio 17 2022"`）；`scripts/build.ps1` 会自动选择。
- 选项：`-DWITCHFINDER_BUILD_GUI=OFF`（只构建 core / app / tests，无需 Qt）、`-DWITCHFINDER_BUILD_TESTS=OFF`（不构建测试）。
- QML 文件编译进 exe 资源；`WitchFinder\` 元数据目录由构建后置步骤复制到 exe 旁；`i18n\*.qm` 同样复制到 exe 旁。

### 测试

```powershell
# 方式一：CTest（测试名 witchfinder_core_tests）
ctest --test-dir build -C Release --output-on-failure
# 方式二：直接运行
.\build\bin\Release\witchfinder_tests.exe
```

核心测试为无 Qt 的控制台测试（`tests/test_core.cpp`）：覆盖种子解析、配置校验、结构位置/群系门、11 个参考点近似误差、
小范围搜索、线程一致性、取消与再次启动，以及 v0.2 的 `regionCount` 大边界 / `threads < 0` 校验。
QA 另提供外部 i18n 检查（`tests/test_i18n.ps1` + `tests/i18n_probe/`）、可复现基准（`benchmarks/benchmark.ps1`）与
env 钩子截图矩阵（`tests/test_ui_smoke.ps1`，无需 CUA）；用法与结果见 [docs/qa-report.md](docs/qa-report.md)。**v0.2 的回归 / i18n / 打包 / 性能数字见该报告的 v0.2 章节（第二部分）；文中亦保留 v0.1 历史实测。**

> **CI 状态：** 可用的 GitHub Actions 核心测试配置保存在 `scripts/github-actions-ci.yml.example`；由于推送 token
> 缺少 `workflow` scope，尚未推送到 `.github/workflows/`，**CI 尚未启用**。启用后它会在 `windows-latest` 上以
> `-DWITCHFINDER_BUILD_GUI=OFF` 构建并运行 CTest；当前验证以本地构建与测试为准。

### 打包便携目录

```powershell
powershell -ExecutionPolicy Bypass -File scripts\package.ps1
```

- 输出 `dist\WitchFinder\` 与 `dist\WitchFinder-v0.2.0-win64.zip`；`windeployqt --qmldir src\ui\qml` 复制 Qt DLL、
> QML 插件与模块；脚本同时复制 **`WitchFinder\` 元数据目录**、外部 `i18n\*.qm`、VC 运行库（若找到）、`licenses\`、
> README、LICENSE、CHANGELOG、`THIRD_PARTY_NOTICES.md` 与 `docs\USAGE.md`。
- 改动 README / 文档后请重新运行打包脚本，让 `dist` 中的文档同步。

### 重新生成翻译源（可选，开发者）

```powershell
python scripts\i18n_extract.py --inventory   # 提取源文案、列出缺失并更新 translations.json
# 在 scripts\i18n\translations.json 中补齐 en / zh_TW（保持 %1..%n 占位符一致）
python scripts\i18n_extract.py --build       # 生成 i18n/zh_CN.ts、zh_TW.ts、en.ts
```

随后重新构建，`lrelease` 会生成并复制 `.qm`。i18n 提取器从 `src/ui/qml/**/*.qml` 的
`qsTranslate("WitchFinder", "…")` 与 `src/ui/qml_bridge.cpp` 的 `I18n::t("…")` 收集源文案；当前 468 条。

## 目录结构

```text
WitchFinder/
├─ CMakeLists.txt              # 核心/测试/GUI 目标；GUI 细节在 cmake/QmlUi.cmake
├─ cmake/QmlUi.cmake           # Qt Quick 应用、QML 模块、图标资源、外部 i18n 规则
├─ scripts/
│  ├─ build.ps1                # 探测 CMake / VS / Qt；配置、构建、运行 witchfinder_tests
│  ├─ package.ps1              # windeployqt + QML 模块 + i18n + VC 运行库 + 许可/文档 → dist/
│  ├─ i18n_extract.py          # 从 QML / QmlBridge 提取源文案，生成三个 .ts
│  ├─ i18n/translations.json   # 中文源 → English / 繁體中文 对照（468 条）
│  └─ github-actions-ci.yml.example  # 已准备、尚未启用的 CI 配置（需 workflow scope）
├─ i18n/                       # zh_CN.ts / zh_TW.ts / en.ts（外部翻译源；中文源为 key）
├─ src/
│  ├─ main.cpp                 # QGuiApplication、QQmlApplicationEngine、QmlBridge 上下文
│  ├─ ui/
│  │  ├─ qml/                  # Main.qml、Theme.qml、pages/、components/、assets/icons*/
│  │  ├─ qml_bridge.h/.cpp     # Qt/QML 适配：会话、日志、终端、GPU 预览、更新、QSettings
│  │  ├─ resource_monitor.*    # Windows CPU / GPU(PDH) / RAM 采样
│  │  └─ i18n.h/.cpp           # 外部 .qm 查找/加载
│  ├─ app/search_job.h/.cpp    # SearchJob 后台任务（无 Qt）
│  └─ core/                    # 模型、WorldGenAdapter/CubiomesWorldGen、runSearch、cubiomes_port/（C11）
├─ resources/                  # app.ico / app.png / app.rc（QML 图标在 src/ui/qml/assets）
├─ tests/                      # test_core.cpp、test_i18n.ps1、i18n_probe/、test_ui_smoke.ps1（QA：env 钩子截图矩阵）
├─ benchmarks/benchmark.ps1    # QA：可复现基准 / 确定性（v0.2 更新命名）
├─ docs/                       # USAGE / requirements / architecture / verification / qa-report / adr / images
├─ licenses/                   # cubiomes-MIT.txt / Qt-LGPLv3.txt / GPLv3.txt
├─ reference/cubiomes/         # pinned 只读 submodule（不参与构建）
└─ dist/                       # 本地打包输出（gitignore；不随仓库提交）
```

依赖方向：`QML UI → QmlBridge → SearchJob → core`；`core` / `app` 不包含 Qt；QML 不直接调用世界生成或搜索实现。
详见 [docs/architecture.md](docs/architecture.md)。

## 验证数据

### 11 个已知低 Y 参考点（核心估算未变）

种子 `-143551518615525778`，26.3、普通世界。参考 Y 来自公开项目 `M33Galaxy/LowYSwampHut` 的 README §4.2，
仅作外部事实测试向量；本项目不包含、不调用该项目的代码。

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

- **8/11 完全一致，10/11 在 ±1 格内，11/11 在 ±10 格内**；平均绝对偏差 1.0 格，最大偏差 −9 格（#11）。
- 这 11 个点分布在全图，固定范围（约 ±262,144 格）只覆盖 **#2**；其余点由核心测试逐点估算，不会出现在默认界面结果里。
- 端到端（同一估算器）：种子 `-143551518615525778` → 固定范围内 1 条：`(15008, -2784)`，估算 Y `-55`，`/tp 15008 -55 -2784`；公开参考约 −54。种子 `123456789` → 0 命中。
- 三语翻译已完成：`i18n/zh_CN.ts`、`zh_TW.ts`、`en.ts` **各 468 条**，`scripts/i18n/translations.json` 全量；英文 / 繁體中文界面与运行时切换已实机验证；`.qm` 外部加载。
- **v0.2 QA 已完成并写入 [docs/qa-report.md](docs/qa-report.md) 第二部分（§12–§22）**：核心回归通过（两次 1.13 / 1.51 s；392–400 项断言，随条件断言浮动；CTest 1/1）；默认范围 12 线程 4.750–4.855 s（中位 4.834 s）、无命中中位 4.355 s（§15）；三语 468 条 i18n 全量通过（25 checks）；**UI 33 场景 / 235 checks 全 PASS**（AMD 规避后 build；最终 build 13:34:25 含 AMD 规避 + `Field` Enter-only / B8 修复）、静态审阅 **45 checks**；最终 zip 独立解压复跑 6 场景 45 checks 全 PASS（§18，发布附件以 QA 报告为准）。QA 结论：覆盖范围内无应用逻辑级阻断缺陷，**建议可按 v0.2.0 发布**；残余风险见 QA §19 与本文限制。该报告保留 v0.1 历史实测（核心算法未变，可作准确度参考；不得当作 v0.2 性能结论）。验证方法与未验证项见 [docs/verification.md](docs/verification.md)。

## 已知限制与准确性声明

**准确性**

- v0.2 仍是**近似模式**，不是精确逆向后端，也没有官方 26.3 oracle 对拍；估算 Y 不含雕刻层 / 含水层 / 真实结构生成与碰撞。
- 11 个参考点有 3 个不一致（2 个差 −1、1 个差 −9）；阈值附近的误差可能改变「是否 ≤ −40」的判定。不保证候选进游戏一定生成，也不保证找到全部低 Y 候选。
- 群系门只采样候选区块中心一点。v0.2 **没有**提高精度或性能的声明；核心估算与 v0.1 相同。

**功能边界**

- 真正可用的只有**单种子 Java 26.3 普通世界**搜索；其余平台、版本、预设、批量、农场、验证均为占位或只读预览。
- 搜索范围固定区域 −512…511、阈值固定 −40、线程自动（全部逻辑核心）；不可在界面调整；无自定义范围、无耗时预测、无最大结果数限制。
- GPU/OpenCL 未接入：GPU 预览开关只保存界面状态；搜索始终使用 CPU。GPU 占用读数来自系统采样，不代表本程序在跑 GPU 搜索。
- 检查更新只访问 GitHub Releases；不自动下载或安装更新。本应用不会自动联网；唯一主动联网操作为「检查更新」与点击外部链接。
- 不写日志文件、不收集遥测、不保存搜索历史/结果；`QSettings` 只保存主题、语言、GPU 预览开关。
- 结果只在当前会话内有效：重新搜索、修改种子（与上次搜索不同）、切换平台/模式或关闭窗口后丢失；没有导出、没有批量、没有历史记录。
- 只有「取消」，没有「暂停」；取消后保留已找到的结果。结果表只在搜索结束后填充（运行中显示实时命中计数）。
- 依赖外部文件：`WitchFinder\`（QML 模块元数据）必须与 exe 同目录；`i18n\*.qm` 必须可被找到，否则界面显示原始中文 key 或语言加载失败提示。
- 仅 Windows 10/11 x64；v0.2 在 MSVC + Qt 6.11.2 msvc2022_64 下构建。PowerShell 构建/打包脚本在 Windows PowerShell 5.1 验证；PS7 未实测。

**稳定性 / 验证**

- **AMD 驱动退出期崩溃与规避**：修复前共出现 **3 次** `amdihk64.dll_unloaded` WER 崩溃（Lead 强制结束截图轮 2 次 + QA 的 `settings` 场景 1 次/28 场景；BEX64 `0xC0000005`；截图已正常生成、stderr 空；非应用逻辑；该场景重跑 **3/3** 正常）。Lead 已在 `src/main.cpp` 加入针对性规避：`app.exec()` 正常返回后（搜索已 shutdown、QSettings 已同步），若 `GetModuleHandleW(L"amdihk64.dll")` 非空则 `fflush` + `TerminateProcess` 跳过第三方 DLL 卸载；非 AMD 环境正常 return rc。复测：该模块加载时 Lead **30 次**混合页面 / 深色 / settings 运行全部 exit 0；QA 在规避后 build 上 **33/33 场景 exit 0、235 checks 全 PASS**，13:25:30 后无新 amdihk WER；最终 zip 独立解压复跑（含 settings）也 exit 0。**这是对本机 AMD 驱动的规避（非根因修复），不保证完全消除其它第三方钩子 / 驱动导致的退出异常；不宣称所有机器 / 所有重复启动 100% 稳定。**
- **QA 验收后已修（B8）**：`Field.qml` 原用 TextInput `onEditingFinished`（失焦也触发）→ 有效种子失焦即自动开始搜索；最终 build 13:34:25 已改为 `onAccepted`（仅 Enter / Return 触发），失焦不再开始；「输入框内按 Enter 开始」的说明现准确。
- **其它 QA 观察（低优先级 / 未覆盖）**：更新检查未设显式超时（网络 / DNS 挂起时可能停留在「正在检查更新…」；本次仅实测 404 → `noRelease`，未实测 available / upToDate / error / 超时）；English 1000×650 最小窗口有若干省略号截断（控件不丢，1280×860 无截断）；exe 尚无 Windows VERSIONINFO（文件属性版本为空，应用内为 v0.2.0）；CUA 不可用，未做真实鼠标键盘输入级回归（点击复制、终端逐条键入、拖拽缩放等靠静态审阅 / 截图）。详见 QA 报告 §19–§20。
- v0.2 的三语 i18n 全量校验（468 条 × 3）、核心回归、打包验证等结果与遗留项，以 [docs/qa-report.md](docs/qa-report.md) 的 v0.2 章节为准。

**声明**

- 本工具为本地离线工具：不修改存档、不注入游戏、不连接服务器、无账号、无自动更新、无遥测。
- 与 Mojang / Microsoft、Cubitect、Qt Group 无关联或背书；Minecraft 是 Mojang Studios / Microsoft 的商标。
- 界面布局与部分通用组件/图标改编自同一作者的 SlimeFinder（见[致谢与许可](#致谢与许可)）；不包含 SlimeFinder 的搜索/缓存/GPU/基岩版逻辑。

## 后续路线（不在 v0.2）

- **准确性里程碑**：以官方 26.3 为真值来源做逆向 / oracle 对拍，补齐真实结构生成、雕刻 / 含水层与正式高度指标；在此之前「验证」列只代表估算。
- **接入占位功能**：基岩版、更多版本 / 世界类型 / 精度 / 线程、范围预设与自定义、批量种子筛选与导入导出、农场评分 / 覆盖率 / AFK 挂机点、真实生成验证、日志 / 反馈面板。
- **性能 / 后端**：评估 OpenCL / GPU 加速（先做设备探测、内核移植与 CPU 逐位对拍）；更细的线程控制。
- **工程化**：结构化日志与快照、更多语言、CI 启用（需 `workflow` scope）、自动更新（当前仅检查更新）。

## 致谢与许可

- **本应用原创代码**：**PolyForm Noncommercial License 1.0.0**（“PN 协议”），见 [LICENSE](LICENSE)。Required Notice：
  `Copyright 2026 PillerBean (Guodong). WitchFinder — https://github.com/PillerBean/WitchFinder`。商业使用需另行授权。
- **SlimeFinder UI 适配**：WitchFinder 的 QML 页面骨架、主题 / 组件约定与部分通用 QML 组件 / 图标改编自同一作者的
  **SlimeFinder**（PillerBean，PolyForm Noncommercial 1.0.0）。只复用界面布局 / 视觉代码与通用控件；不包含 SlimeFinder 的
  搜索、史莱姆区块 / 图案、缓存、GPU 或基岩版逻辑。SlimeFinder 独立维护，与本仓库不共享运行时；详见
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 与 `src/ui/qml/assets/icons/README.md`。
- **cubiomes（MIT）**：算法参考来自 [xpple/cubiomes](https://github.com/xpple/cubiomes)（固定 commit `d7321b4892b59efb08a704c233a8e34c44207bc9`），上游为 [Cubitect/cubiomes](https://github.com/Cubitect/cubiomes)（Copyright (c) 2020 Cubitect）。`src/core/worldgen/cubiomes_port/` 是独立编译进本项目的自适应移植子集（非链接 submodule）；`reference/cubiomes/` 仅作固定版本的只读参考，不参与构建。许可文本见 `licenses/cubiomes-MIT.txt` 与 `reference/cubiomes/LICENSE`，移植改动见 `src/core/worldgen/cubiomes_port/PORT_NOTES.md`。
- **Qt 6.11.2**：界面基于 Qt Quick / Quick Controls 2 / Quick Layouts / Svg / Network / Gui / Core；Qt 以 LGPLv3 / GPLv3 / 商业许可提供。便携包动态分发 Qt 库、QML 模块与插件；许可文本见 `licenses/Qt-LGPLv3.txt`（含 `licenses/GPLv3.txt` 引用），分发时须遵守相应条款（如 LGPLv3 的声明与可替换库要求）。
- **验证参考值**：11 个已知低 Y 参考点取自 [M33Galaxy/LowYSwampHut](https://github.com/M33Galaxy/LowYSwampHut) 的公开 README；仅作外部事实测试向量，本项目不包含、不调用其代码，也不基于其二次开发。
- 完整第三方声明与许可文本索引见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

## 常见问题

**v0.2 的界面变了，搜索功能变了吗？**
没有。搜索/估算核心仍是 v0.1 的同一套 cubiomes 等效近似算法；v0.2 主要是 QML 紫色界面、地图/复制/详情、主题/语言持久化、检查更新、硬件面板与大量带标注的占位。

**为什么种子 `(15008, -2784)` 估算 Y 是 −55，而参考约 −54？**
估算只取 footprint 的地形噪声平均地表高度（向零取整），不含雕刻层、含水层等；这是已知的近似误差（−1 格）。v0.2 没有改变它。

**为什么很多按钮/页面是灰的或写着「规划中 / 预览 / 评估中」？**
v0.2 是预览版：只有单种子 Java 26.3 搜索真实可用。基岩版、批量、农场、验证、GPU、日志等先展示界面与说明，**不会生成假数据**。请以界面上的状态徽标为准。

**点击结果行会发生什么？地图上的点能点吗？**
点击结果行或「复制 /tp」按钮会复制 `/tp <X> <估算 Y> <Z>` 并弹出「已复制 /tp」；点击地图上的琥珀色命中点只会选中对应结果行（不复制），选中行会在地图上高亮。

**怎么打开活动栏 / 命令终端？快捷键有哪些？**
顶部右侧的终端图标、右下角「活动」pill，或 `Ctrl+\``（反引号）打开活动栏；切到「命令终端」输入 `help`。`F11` 全屏，`F1` 帮助，`Esc` 关闭弹层；终端里 `Tab` 补全、`↑`/`↓` 历史、`Enter` 执行。

**「检查更新」会联网吗？会自动更新吗？**
只有你点击「检查更新」时才会访问 GitHub Releases API（`api.github.com`）；不发送个人信息、不使用其它更新源、不自动下载或安装。仓库暂无 Release 时显示「GitHub 上暂无 Release」——当前仓库尚无 Release，已实测得到该状态。点击 GitHub 链接会用系统浏览器打开页面。

**GPU 开关打开了，为什么搜索没有变快？**
GPU/OpenCL 后端尚未接入（评估中）。开关只保存界面预览状态；搜索始终使用 CPU。侧栏的 GPU 占用是系统级 GPU 引擎采样，不代表本程序在 GPU 上搜索。

**种子输错 / 改成新种子后旧结果还会在吗？**
不会。修改种子（与上次搜索的种子不同）会清空当前会话的结果与进度；非法种子会显示红色错误条并禁用「开始搜索」。切换平台（基岩版）或农场规划模式也会清空会话并阻止开始。

**为什么结果/语言设置有时不生效？**
结果只存当前会话；`QSettings` 只保存主题、语言、GPU 预览开关，不保存结果/历史。语言需要外部 `i18n\*.qm` 完整；运行目录还必须有 `WitchFinder\`（QML 模块元数据）。请从完整便携目录运行；缺文件时请重新构建/重新解压。

**为什么界面显示的不是中文 / 文字变成原始中文？**
首次按系统语言选择；也可在设置 → 通用里切换。缺 `.qm` 时界面会退回显示中文源 key，或提示「界面语言加载失败：已保留当前语言」。请保留 `i18n\` 目录与 exe 在一起。

**这个工具会改存档、需要联网或安装运行库吗？**
不修改存档/不注入游戏/不连接服务器；搜索离线。便携包已带 Qt / QML / VC 运行库（打包脚本能找到时）；无需安装 JDK/Python。仅「检查更新」和打开外部链接时会联网。

## 文档索引

- [docs/USAGE.md](docs/USAGE.md) — 完整图文使用教程（三个页面、地图、活动栏、命令终端、设置、占位说明、排错）。
- [docs/requirements.md](docs/requirements.md) — v0.2 已确认需求、真实/占位口径与后续里程碑。
- [docs/architecture.md](docs/architecture.md) — QML UI → QmlBridge → SearchJob → core 架构、算法、i18n 管线、更新/GPU/终端、构建。
- [docs/verification.md](docs/verification.md) — 验证口径、11 点误差、v0.2 UI/i18n 现状与 v0.1 历史 QA。
- [docs/qa-report.md](docs/qa-report.md) — QA 实测报告（v0.1 历史 + 第二部分 v0.2 章节 §12–§22）。
- [docs/adr/](docs/adr/) — ADR 0001–0004（cubiomes 独立移植、MSVC + Qt 6 构建、外部 i18n 与隔离、QML 紫色界面与诚实占位）。
- [CHANGELOG.md](CHANGELOG.md) — v0.2.0 与 v0.1.0 变更历史。
- [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) / [LICENSE](LICENSE) — 第三方声明与许可。
