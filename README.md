# LowYWitchHutFinder · 低 Y 女巫小屋查找器

面向 Minecraft Java Edition 的本地桌面小工具。**v0.1.0（最小可用版本）**只做一条最短流程：
输入世界种子 → 开始搜索 → 得到固定范围内按「估算 Y」从低到高排序的沼泽女巫小屋候选与 `/tp` 命令。

> **当前是 v0.1 近似模式，不是精确逆向后端。** 估算 Y 来自 cubiomes 等效地形噪声，不是官方 26.3 的精确结构高度，也不保证候选能在游戏里真实生成；准确度与实机对拍留待后续里程碑。详见[已知限制与准确性声明](#已知限制与准确性声明)。

![单种子搜索结果：种子 -143551518615525778，1 条候选，估算 Y -55，/tp 15008 -55 -2784](docs/images/screenshot-main.png)

上图为 v0.1.0 实际界面（简体中文）：种子 `-143551518615525778`，固定配置下命中 1 条——估算 Y `-55`，坐标 `(15008, -2784)`，`/tp 15008 -55 -2784`。

## 当前版本速览

| 项目 | v0.1.0 |
|---|---|
| 游戏版本 | Minecraft Java **26.3** |
| 世界类型 | **普通世界**（固定） |
| 搜索范围 | 区域 X/Z **−512 ～ 511**，共 1,048,576 个区域；约 ±262,144 格（每区域 512×512 格） |
| 低 Y 门槛 | **估算 Y ≤ −40**（固定） |
| 排序 | 估算 Y 升序 → X 升序 → Z 升序 |
| 界面 | 最小 Qt 6 Widgets 窗口：种子、开始/停止、进度、状态、结果表 |
| 语言 | 简体中文 / 繁體中文 / English；外部 `.ts` → `.qm`，运行期加载，可即时切换 |
| 平台 | Windows 10/11 x64；MSVC + Qt 6.11.2 构建 |
| 许可 | 原创代码 PolyForm Noncommercial 1.0.0；算法参考 cubiomes（MIT） |

**状态：** v0.1.0 尚未正式发布（unreleased），开发分支 `feat/v0.1-minimal`；当前以源码构建 / 本地打包为主。

## v0.1 做什么、不做什么

### 已实现

- 输入种子并开始搜索：种子为十进制有符号 64 位整数（−2^63 ～ 2^63−1），回车或点「开始搜索」均可。
- 固定配置搜索：Minecraft Java 26.3、普通世界、区域 −512 ～ 511、估算 Y ≤ −40；不从界面读取其它配置。
- 后台线程搜索：可点「停止」取消（完成当前区域后生效）；关闭窗口时会先取消并等待后台线程结束。
- 进度与状态：进度条、百分比、已扫描区域数 / 总数、实时命中计数、运行 / 完成 / 已停止 / 失败文案。
- 结果表：`#`、`估算 Y`、`X`、`Z`、`/tp 命令`；按 `(估算 Y, X, Z)` 升序；搜索结束后一次性填充。
- 无命中 / 已停止 / 搜索中 / 失败的空状态说明；非法种子内联错误提示，并清空上一轮结果、回到就绪状态。
- 三语界面：简体中文、繁體中文、English；外部 `.qm` 按系统语言自动选择，也可在右上角随时切换；语言文件不嵌入 exe。
- 离线运行：不联网、无账号、无遥测、不读写游戏存档；结果不落盘。

### 不包含（v0.1 明确不做）

- 不可配置游戏版本、世界类型、搜索范围或低 Y 阈值；不支持 26.4、1.18–26.1 或基岩版。
- 无批量种子筛选、单点验证、世界地图、农场评分、条件逆推、命令终端。
- 无导出、无「一键复制 `/tp`」按钮：`/tp` 命令直接显示在表格最后一列。
- 无暂停（只有停止）、无历史记录/结果持久化；语言选择不保存，重启后按系统语言重新判断。
- 无自动更新、无日志/失败案例 UI、无 OpenCL。

## 快速开始

### 方式 A：运行便携包

若已有 `dist\LowYWitchHutFinder\` 目录或 `dist\LowYWitchHutFinder-v0.1.0-win64.zip`：

1. 解压 / 打开整个目录，双击 `LowYWitchHutFinder.exe`（无需安装、无需 JDK / Python）。
2. 保持同目录下的 Qt DLL、`platforms\` 等插件、`i18n\`、`licenses\` 与可执行文件在一起，不要只单独移动 exe。
3. 在「世界种子」输入 `-143551518615525778`，点「开始搜索」（或在输入框直接按回车）。
4. 等待进度到 100%：应看到 1 条结果，`估算 Y -55`、`X 15008`、`Z -2784`、`/tp 15008 -55 -2784`。
5. 换成 `123456789` 再搜索：固定范围与阈值下无命中，界面显示无命中空状态（见[无命中截图](docs/images/screenshot-no-hits.png)）。

> `dist/` 是本地打包产物（被 `.gitignore` 忽略，不随仓库提交）。没有现成包时，请按[从源码构建](#从源码构建)生成；打包命令见[打包](#打包便携目录)。

### 方式 B：从源码构建后运行

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build.ps1
.\build\bin\Release\LowYWitchHutFinder.exe
```

脚本会自动寻找 CMake、Visual Studio 生成器与 Qt 6.11.2，并默认运行核心测试；已在 Windows PowerShell 5.1 下验证（脚本只用 5.1 兼容语法；PowerShell 7 未实测）。细节与手动 CMake 命令见[从源码构建](#从源码构建)。

### 更多界面截图

| 搜索进行中 | 无命中 |
|---|---|
| ![搜索进行中：51.5%，已扫描 539926 / 1048576 个区域，命中 1](docs/images/screenshot-progress.png) | ![种子 123456789：0 条结果](docs/images/screenshot-no-hits.png) |

| 非法种子 | English |
|---|---|
| ![种子 abc：内联提示种子无效，结果清空并回到就绪状态](docs/images/screenshot-invalid-seed.png) | ![English 界面：种子 123456789，无命中，0 found](docs/images/screenshot-english.png) |

完整操作说明（含按钮状态、各状态文案、语言切换、排错）见 [docs/USAGE.md](docs/USAGE.md)。

## 估算 Y 与固定范围

### 估算 Y 是什么

- 对每个候选区域，先用 cubiomes 26.3 等效的 `Swamp_Hut` 结构位置算法求出候选原点，再检查区块中心群系是否为 `swamp`。
- 对通过群系门的候选，按 `setLargeFeatureSeed(seed, chunkX, chunkZ).nextInt(4)` 等效公式求出朝向：
  **北 / 南 → 7×9 footprint，东 / 西 → 9×7 footprint**（X×Z，共 63 列）。
- 取这 63 列在 **cubiomes 等效 26.3 地形噪声** 下的地表高度，求和后做整数除法 `sum / 63`（向零取整）。这就是界面上的「估算 Y」。
- 只保留 **估算 Y ≤ −40** 的候选，并按 `(估算 Y, X, Z)` 升序输出。

「估算 Y」是**近似排序指标**，不是官方结构高度，也不是玩家站立脚底 Y：它不含雕刻层（carver）、含水层、真实结构 piece 生成与碰撞等步骤；与参考值的偏差可能达到数格（11 个参考点中 8 个一致、10 个在 ±1 格内，1 个偏差 −9 格）。已知种子 `-143551518615525778` 的 `(15008, -2784)`：公开参考约 `-54`，本工具估算 `-55`（差 −1）。

### 范围与坐标

- 1 个结构区域 = 32×32 区块 = **512×512 格**，一个区域最多产生一个女巫小屋候选。
- 固定搜索 **区域 X/Z −512 ～ 511**：1024×1024 = **1,048,576 个区域**；换算为方块坐标 X/Z ∈ [−262,144, 262,143]，边长 524,288 格（约 ±262,144 格）。
- 结果表的 `X` / `Z` 是候选小屋原点的**方块坐标**；`/tp` 最后一列形如 `/tp 15008 -55 -2784`，中间的 Y 是估算 Y。
- 固定范围之外（更远的世界）在 v0.1 中不会搜索；也不能修改范围。

## 从源码构建

### 环境

- Windows 10/11 x64。
- Visual Studio（MSVC，C++20）与 Windows SDK；本项目在 **Visual Studio 18 2026（VS 18.10.1，cl 19.51.36257）** 下构建与验证。
- CMake ≥ 3.21（验证使用 4.3.1）。
- Qt **6.11.2 msvc2022_64**（Widgets + LinguistTools；CMake 要求 Qt ≥ 6.7）。Qt 仅 GUI 需要；只构建核心与测试时可 `-DLYWH_BUILD_GUI=OFF`。
- 无需 JDK / Python；`reference/cubiomes` submodule 不参与构建，不必初始化（保留它只用于溯源与审阅；需要核对时可 `git submodule update --init reference/cubiomes`）。

### 一键脚本

```powershell
powershell -ExecutionPolicy Bypass -File scripts\build.ps1
```

- 自动探测 CMake、Visual Studio 生成器（2026 / 2022 / 2019）与 Qt；找不到 Qt 时用 `-QtPrefix C:\Qt\6.11.2\msvc2022_64`（或环境变量 `QT_PREFIX`）指定。脚本已在 Windows PowerShell 5.1 下验证；PowerShell 7 未实测（脚本只用 5.1 兼容语法）。
- `-NoGui`：只构建核心与测试，不需要 Qt。
- `-SkipTests`：跳过构建后的 `lywh_tests.exe` 运行。
- 产物：`build\bin\Release\LowYWitchHutFinder.exe`、`build\bin\Release\lywh_tests.exe`、`build\bin\Release\i18n\*.qm`。

### 手动 CMake

```powershell
cmake -S . -B build -G "Visual Studio 18 2026" -A x64 `
  -DCMAKE_PREFIX_PATH=C:/Qt/6.11.2/msvc2022_64
cmake --build build --config Release --parallel
```

- 如果本机没有 2026 生成器，可换成已安装的生成器（如 `"Visual Studio 17 2022"`）；`scripts/build.ps1` 会自动选择。
- 选项：`-DLYWH_BUILD_GUI=OFF`（只构建 core / app / tests，无需 Qt）、`-DLYWH_BUILD_TESTS=OFF`（不构建测试）。
- 运行时把 `build\bin\Release\i18n\` 与 exe 放在一起；构建后它已自动复制到 exe 旁。

### 测试

```powershell
# 方式一：CTest（测试名 lywh_core_tests）
ctest --test-dir build -C Release --output-on-failure
# 方式二：直接运行
.\build\bin\Release\lywh_tests.exe
```

核心测试为无 Qt 的控制台测试（`tests/test_core.cpp`），覆盖种子解析、配置校验、结构位置/群系门、11 个参考点近似误差、小范围搜索、线程一致性、取消与再次启动；QA 另提供外部 i18n 检查（`tests/test_i18n.ps1` + `tests/i18n_probe/`）与可复现的基准 / 确定性脚本（`benchmarks/benchmark.ps1`）。用法、环境与实测结果统一见 [docs/qa-report.md](docs/qa-report.md)。

> **CI 状态：** 可用的 GitHub Actions 核心测试配置已保存为 `scripts/github-actions-ci.yml.example`；由于当前推送 token 缺少 `workflow` scope，工作流文件尚未推送到 `.github/workflows/`，**CI 尚未启用**。启用后它会在 `windows-latest` 上以 `-DLYWH_BUILD_GUI=OFF` 构建并运行 CTest；当前验证以本地构建与测试为准。

### 打包便携目录

```powershell
powershell -ExecutionPolicy Bypass -File scripts\package.ps1
```

- 输出 `dist\LowYWitchHutFinder\` 与 `dist\LowYWitchHutFinder-v0.1.0-win64.zip`；`windeployqt` 复制 Qt DLL 与插件，脚本同时复制外部 `i18n\*.qm`、VC 运行库（若找到）、`licenses\`、README、LICENSE、CHANGELOG、`THIRD_PARTY_NOTICES.md` 与 `docs\USAGE.md`。已在 Windows PowerShell 5.1 下验证可运行。
- 改动 README / 文档后请重新运行打包脚本，让 `dist` 中的文档同步。

## 语言与外部翻译

| 文件 | 说明 |
|---|---|
| `i18n/zh_CN.ts` / `zh_TW.ts` / `en.ts` | 三语翻译源文件（Qt Linguist `.ts`，同一 `Lywh` context，key 形式） |
| `build/i18n/*.qm` → `build/bin/Release/i18n/*.qm` | 构建时由 `lrelease` 生成并复制到 exe 旁；**不嵌入 exe** |
| `dist/LowYWitchHutFinder/i18n/*.qm` | 便携包内的外部语言文件，必须与 exe 一起分发 |

- 启动时按系统语言选择：`zh_TW` / `zh_HK` / `zh_MO` → 繁體中文；其它 `zh*` → 简体中文；其余 → English；首选语言文件缺失时回退 English。
- 运行期在 exe 所在目录及其向上最多 5 层父目录的 `i18n\`（共 6 个候选位置）以及当前工作目录的 `i18n\` 中查找 `<locale>.qm`；切换语言立即重译界面，不重启程序；失败时内联提示「无法加载语言文件。」。
- 若完全找不到 `.qm`，界面文本会退回显示原始翻译 key；请保持 `i18n\` 目录完整。语言选择不写入配置，重启后按系统语言重新判断。
- 新增或修改文案：同时更新三个 `.ts` 文件后重新构建；构建会调用 `lrelease` 并复制 `.qm`。详见 [docs/USAGE.md](docs/USAGE.md#5-语言切换) 与 [docs/architecture.md](docs/architecture.md)。

## 目录结构

```text
LowYWitchHutFinder/
├─ CMakeLists.txt              # 5 个库/可执行目标 + 外部 i18n 规则
├─ scripts/build.ps1           # 配置、构建、运行测试
├─ scripts/package.ps1         # 便携目录 + zip（windeployqt、i18n、许可、文档）
├─ scripts/github-actions-ci.yml.example  # 已准备但尚未启用的 CI 配置（需 workflow scope）
├─ src/
│  ├─ main.cpp                 # QApplication、主题、字体、i18n 初始化
│  ├─ ui/                      # 唯一窗口 main_window、外部 .qm 加载 i18n
│  ├─ app/                     # SearchJob：后台搜索任务（无 Qt）
│  └─ core/
│     ├─ model/types.h/.cpp    # SearchConfig / SearchHit / SearchProgress / SearchOutcome
│     ├─ search/               # 多线程区域搜索、进度、取消、排序
│     └─ worldgen/             # WorldGenAdapter + CubiomesWorldGen + cubiomes_port/（C11 移植）
├─ i18n/                       # zh_CN.ts / zh_TW.ts / en.ts
├─ resources/                  # app.ico / app.png / app.rc / styles.qss / resources.qrc
├─ tests/                      # test_core.cpp（lywh_tests）、test_i18n.ps1 + i18n_probe/（外部 i18n 检查）
├─ benchmarks/benchmark.ps1    # QA：可复现基准、线程一致性与无命中种子检查
├─ docs/                       # requirements / architecture / verification / USAGE / qa-report / adr / images
├─ licenses/                   # cubiomes-MIT.txt / Qt-LGPLv3.txt / GPLv3.txt
├─ reference/cubiomes/         # pinned 只读 submodule（d7321b4…），不参与构建
└─ dist/                       # 本地打包输出（gitignore；不随仓库提交）
```

依赖方向固定为 `ui → app → core`；`core` 与 `app` 不包含 Qt 头文件，UI 不直接引用世界生成实现。详见 [docs/architecture.md](docs/architecture.md)。

## 验证数据

### 11 个已知低 Y 参考点

种子 `-143551518615525778`，版本 26.3、普通世界。参考 Y 来自公开项目 `M33Galaxy/LowYSwampHut` 的 README §4.2，仅作为外部事实测试向量；本项目不包含、不调用该项目的代码。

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

- 11 个点中：**8/11 完全一致，10/11 在 ±1 格内，11/11 在 ±10 格内**；平均绝对偏差 1.0 格，最大偏差 −9 格（#11）。这就是「近似」的实测含义。
- 这 11 个点分布在全图，固定范围（约 ±262,144 格）只覆盖 #2；验证其余点需要走核心测试的逐点估算（`tests/test_core.cpp`），不是界面搜索。
- 端到端：固定范围、默认配置下，种子 `-143551518615525778` 命中 **1 条**：`(15008, -2784)`，估算 Y `-55`，`/tp 15008 -55 -2784`；其公开参考约 `-54`，差 −1。种子 `123456789` 在固定范围与阈值下 **0 命中**。
- 自动化测试：`lywh_core_tests` 全部通过（QA 报告某次采样 **394 项断言**；少量条件断言会随取消时刻的轮询次数略有浮动），CTest 1/1；测试用 401×401 小范围（`−200..200`）复核同一命中与排序；结果按 `(估算 Y, X, Z)` 确定性排序。外部 i18n 检查通过（3 个语言文件各 39 key；key 集合、占位符、`lrelease`、外部 `.qm` 加载与「不内嵌 exe」）；`benchmarks/benchmark.ps1` 20 项检查通过。
- QA 本机实测（AMD Ryzen 5 5600，6 核 12 线程，未隔离负载；**仅本机参考、不是性能承诺**）：修整后构建、默认范围 12 线程下，已知种子 3 次为 4.535 / 5.121 / 5.530 s（中位 **5.121 s**）；无命中种子 4.545 / 4.113 / 4.417 s（中位 **4.417 s**）；1 个区域的极小搜索 0.002–0.003 s。修整前 QA 构建的对应中位为 4.851 s / 4.372 s。完整环境、命令、线程扩展性（1/4/12）、抖动与发布前修整见 [docs/qa-report.md](docs/qa-report.md) §4 与 §11；方法与未验证项见 [docs/verification.md](docs/verification.md)。

## 已知限制与准确性声明

**准确性（最重要）**

- v0.1 **不是**精确逆向官方 26.3 的实现，也没有官方游戏 oracle 对拍；它只是 cubiomes 算法的独立等效移植，用来尽快打通「种子 → 搜索 → 结果」闭环。
- 估算 Y 是按朝向 footprint 的**地形噪声平均地表高度**，不含雕刻层 / 含水层 / 结构 piece 生成与碰撞等；不是官方「结构框架最低 Y」，也不保证候选在游戏中一定生成。
- 11 个参考点有 3 个不一致（2 个差 −1、1 个差 −9）；筛选阈值附近的误差可能改变「是否 ≤ −40」的判定。请把结果当作候选线索，进游戏确认后再使用。
- 群系门只采样候选区块中心的一个点；与完整结构生成判定并不等价。

**范围与功能**

- 仅支持 Minecraft Java 26.3 普通世界；不支持基岩版、26.4 快照、1.18–26.1 等其它版本，也不支持巨型生物群系 / 单一沼泽群系。
- 搜索范围固定区域 −512 ～ 511、阈值固定 −40，均不可调；更远的小屋不会被搜索到。
- 只有「停止」，没有暂停；运行中不能改种子，结果表只在搜索结束后显示（命中计数在运行中实时更新）。
- 没有批量、验证、地图、导出、一键复制、历史记录、结果保存；关闭或重新搜索后旧结果丢失。
- 界面语言依赖外部 `.qm`；缺少 `i18n\` 时不会本地化（显示 key）。语言选择不持久化。
- 仅 Windows 10/11 x64；v0.1 构建链为 MSVC + Qt 6.11.2 msvc2022_64，未验证其它编译器。

**声明**

- 本工具是本地离线工具：不联网、无账号、无遥测、无自动更新；不修改存档、不注入游戏、不连接服务器。
- 与 Mojang / Microsoft、Cubitect、Qt Group 无关联或背书；Minecraft 是 Mojang Studios / Microsoft 的商标。

## 后续路线（不在 v0.1）

- **准确性里程碑**：以官方 26.3 为真值来源做逆向与 oracle 对拍，补齐结构实际生成、雕刻/含水层等步骤，定义并验证正式的结构高度指标，建立失败案例库。
- **工作台**：可调版本 / 范围 / 阈值，世界地图、候选详情、农场可用性评分、批量种子列表、单点验证、导出。
- **工程化**：任务 JSON 与命令终端、结构化日志与搜索快照、更多语言、CPU 线程池与可选 OpenCL 统一后端。

## 致谢与许可

- **本应用原创代码**：PolyForm Noncommercial License 1.0.0（“PN 协议”），见 [LICENSE](LICENSE)。Required Notice：`Copyright 2026 PillerBean (Guodong). LowYWitchHutFinder — https://github.com/PillerBean/LowYWitchHutFinder`。商业使用需另行授权。
- **cubiomes（MIT）**：算法参考来自 [xpple/cubiomes](https://github.com/xpple/cubiomes)（固定 commit `d7321b4892b59efb08a704c233a8e34c44207bc9`），上游为 [Cubitect/cubiomes](https://github.com/Cubitect/cubiomes)（Copyright (c) 2020 Cubitect）。`src/core/worldgen/cubiomes_port/` 是独立编译进本项目的自适应移植子集（非链接 submodule）；`reference/cubiomes/` 仅作固定版本的只读参考，**不参与构建**。许可文本见 `licenses/cubiomes-MIT.txt` 与 `reference/cubiomes/LICENSE`，移植改动见 `src/core/worldgen/cubiomes_port/PORT_NOTES.md`。
- **Qt 6.11.2**：界面使用 Qt Widgets；Qt 以 LGPLv3 / GPLv3 / 商业许可提供。便携包动态分发 Qt 库，许可文本见 `licenses/Qt-LGPLv3.txt`，分发时须遵守相应条款（如 LGPLv3 的声明与可替换库要求）。
- **验证参考值**：11 个已知低 Y 参考点取自 [M33Galaxy/LowYSwampHut](https://github.com/M33Galaxy/LowYSwampHut) 的公开 README；仅作外部事实测试向量，本项目不包含、不调用其代码，也不基于其二次开发。
- 完整第三方声明与许可文本索引见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。

## 常见问题

**为什么 `(15008, -2784)` 的估算 Y 是 −55，而参考值约 −54？**
v0.1 只按地形噪声计算 footprint 平均地表高度，不含雕刻层、含水层等，取整也会带来 1 格差异；这是已知的近似误差（−1 格）。

**为什么种子 `123456789` 没有结果？**
固定范围与 −40 阈值内没有估算 Y 达标的候选，这是正常结果而非错误；v0.1 不能调范围或阈值。换种子试试，或等待后续版本。

**为什么结果到搜索结束才出现？**
v0.1 有意如此：运行中只更新进度与命中计数，结束后一次性按序填充结果表。运行中见到「搜索结果 1 条」而下方仍显示「正在搜索…」是预期现象。

**点「停止」后还会有结果吗？**
会保留停止前已找到的候选，并显示「已停止：已扫描 … 保留 N 条结果。」；若一条都没有，则提示「搜索已停止；目前没有命中结果。」。

**怎么复制 `/tp` 命令？能导出吗？**
v0.1 没有一键复制或导出，请直接按结果表最后一列手动输入；导出/复制在后续版本规划中。

**需要联网、安装运行库或改存档吗？**
都不需要。便携包已带 Qt / VC 运行库（打包脚本能找到时）；程序离线运行，不读写游戏存档。

**界面显示的是英文/中文不对，或是 `app.title` 这样的 key？**
界面默认跟随 Windows 显示语言，可在右上角切换；`i18n\` 目录缺失时会出现原始 key 或「无法加载语言文件。」，请保留完整便携目录或重新构建。

更多排错见 [docs/USAGE.md](docs/USAGE.md#7-错误提示与排错)。
