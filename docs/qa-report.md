# WitchFinder QA 与实测报告（v0.1 历史 + v0.2.0）

> **版本导航**：第 1–11 节是 **v0.1.0**（2026-12-16，旧 `LowYWitchHutFinder` / Qt Widgets 路线）的历史 QA
> 记录，原文保留不改；v0.1 的 11 点近似误差、对拍与核心结论继续有效（v0.2 核心搜索/精度逻辑未变）。
> **WitchFinder v0.2.0**（2026-12-17，改名 + QML 界面 + 中文源 key i18n + 占位功能）的完整实测从文末
> **「第二部分：WitchFinder v0.2.0 QA 与实测报告」** 开始。

> 适用版本：**v0.1.0（近似模式）**，分支 `feat/v0.1-minimal`，QA 时 HEAD `08c038e`（工作区另含
> docs-writer / Lead 的文档改动与 QA 新增的 `tests/**`、`benchmarks/**`、本报告）。日期：2026-12-16
>（Asia/Shanghai）。任务：共享任务 `task-3` revision 3。
>
> **口径声明**：v0.1 是 cubiomes 等效算法的独立近似移植，不是精确逆向后端，也没有官方 26.3 oracle /
> 真实游戏生成对拍。本报告中的所有「通过」只表示符合 v0.1 的近似口径与公开参考点，不代表与游戏实际
> 生成逐例一致。QA 未修改 `src/**`、`CMakeLists.txt`、`README.md` 或 `docs/` 其它文件。

## 0. 结论摘要

| 项目 | 结果 |
|---|---|
| 核心自动化测试 `witchfinder_tests` | **通过**：394 项断言，退出码 0，两次完整重跑均 ~3.4 s（见 §3.1） |
| CTest `witchfinder_core_tests` | **通过**：1/1，3.39 s（见 §3.2） |
| 11 个公开参考点 | 结构位置 **11/11**、群系门 **11/11**、单区域端到端 **11/11**；估算 Y 完全一致 **8/11**、±1 格内 **10/11**、±10 格内 **11/11**；#11 偏差 **−9**（见 §3.4、§4） |
| 默认端到端搜索（区域 −512…511，阈值 −40，12 线程） | 已知种子命中 1 条 `(15008, -2784)` 估算 Y **−55**、`/tp 15008 -55 -2784`；`123456789` 0 命中（见 §4） |
| 线程数一致性 | 1 / 4 / 12 线程：小块的 33 条命中**集合与顺序逐条一致**（见 §3.1、§4.3） |
| 取消 / SearchJob / 二次启动 | 开始前取消、运行中取消、`takeOutcome`、取消后重启、非法配置错误、析构取消全部通过（见 §3.1） |
| 外部 i18n | 3 个语言文件各 39 key 且 key 集合相同、与源码使用完全一致；占位符/`.arg()` 一致；`lrelease` 成功；`.qm` 经产品自己的 `I18n` 加载器逐 key 校验 0 差异；构建/打包产物 `.qm` 与新鲜编译字节相同；exe 未内嵌译文（见 §5） |
| 性能（本机实测，12 线程） | 默认范围已知种子：3 次 4.836 / 4.918 / 4.851 s，中位 **4.851 s**、最好 **4.836 s**（≈0.217 M 区域/s）；无命中种子：4.287 / 4.854 / 4.372 s，中位 **4.372 s**、最好 **4.287 s**（见 §4） |
| 阻断性缺陷 | **未发现**（在本次覆盖范围内）。发现 1 个中低优先级 UI 状态问题与若干性能/健壮性风险，见 §6；均未改源码 |
| QA 结论 | v0.1 近似版的核心、搜索/取消、外部 i18n 与文档声明在本次覆盖范围内**可交付**；已知限制见 §7、§8 |

## 1. 环境与构建

### 1.1 环境

| 项 | 值 |
|---|---|
| OS | Windows 11 企业版，10.0.26300（x64） |
| CPU | AMD Ryzen 5 5600，6 核 / 12 逻辑处理器（`ProcessorCount=12`） |
| 内存 | 15.9 GB |
| 系统语言 | zh-CN（`I18n::initialize()` 自动选中 `zh_CN`） |
| 编译器 | Visual Studio 18 2026，MSVC `cl.exe` 19.51.36257 x64（toolset 14.51.36231） |
| CMake | 4.3.1-msvc1 |
| Qt | 6.11.2 `msvc2022_64`（Qt6Core 6.11.2.0；`lrelease.exe` 来自同一目录） |
| Shell | Windows PowerShell 5.1.26100.10248（本机未安装 `pwsh`；新增脚本兼容 5.1） |
| 分支 / HEAD | `feat/v0.1-minimal` / `08c038e` |

### 1.2 构建（独立 `build-qa`，不占用 Lead 的 `build`）

```powershell
$cmake = 'D:\Visual Studio\Visual Studio\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
& $cmake -S . -B build-qa -G "Visual Studio 18 2026" -A x64 `
    -DCMAKE_BUILD_TYPE=Release -DWITCHFINDER_BUILD_GUI=OFF -DWITCHFINDER_BUILD_TESTS=ON
& $cmake --build build-qa --config Release --target witchfinder_tests --parallel
```

- 配置、编译、链接均成功（exit 0）。产物：`build-qa\bin\Release\witchfinder_tests.exe`。
- **构建警告**：`witchfinder_core` 以 `/W4` 编译 `cubiomes_adapter.cpp` 时，随 vendored 头文件
  `cubiomes_port/generator.h`（L25/31/35）与 `terrainnoise.h`（L40/48）产生 C4201「无名称的
  结构/联合」警告；属非标准扩展提示，无 error。`witchfinder_cubiomes_port` 自身为 `/W0`。可选清理：
  把这些 vendored 头当作 external/system include，或接受现状。
- `build-qa` 仅构建 core/app/tests（`WITCHFINDER_BUILD_GUI=OFF`）；GUI 与打包由 Lead 在 `build` 完成。
  QA 运行测试期间 Lead 在并行构建/打包，因此性能数字带有同机负载抖动，见 §4.6。
- `tests/i18n_probe` 是 QA 新增的**独立**小工程（Qt6::Core，仅用于加载 `.qm`），由
  `tests/test_i18n.ps1` 配置/构建到 `build-qa/i18n-probe/`，不进入产品 target，也不改根
  `CMakeLists.txt`。

### 1.3 QA 新增/扩展的文件（均在本任务写作用域内）

| 文件 | 说明 |
|---|---|
| [`tests/test_core.cpp`](../tests/test_core.cpp) | 在 Lead 既有测试基础上扩展：保留原全部用例，新增 11 点结构/群系/单区域端到端、线程一致性、排序、进度、取消/Job 状态、非法配置；`--benchmark` 增加参数；断言 394 项 |
| [`tests/test_i18n.ps1`](../tests/test_i18n.ps1) | i18n 静态覆盖 + 占位符/`.arg()` 检查 + `lrelease` + 独立 Qt 探针 + 与构建/打包产物对照 + exe 未内嵌译文扫描 |
| [`tests/i18n_probe/main.cpp`](../tests/i18n_probe/main.cpp)、[`CMakeLists.txt`](../tests/i18n_probe/CMakeLists.txt) | 独立探针：链接产品自己的 `src/ui/i18n.cpp`，逐 locale 加载外部 `.qm`，与 `.ts` 全量逐 key 比对 |
| [`benchmarks/benchmark.ps1`](../benchmarks/benchmark.ps1) | 可复现基准：默认配置 ×3、无命中种子 ×3、线程一致性/扩展性、单区域延迟下限；支持 `-Quick`、`-FullScaling`、`-JsonPath` |
| [`docs/qa-report.md`](qa-report.md) | 本报告 |

## 2. 验证方法

1. **核心回归**：`build-qa\bin\Release\witchfinder_tests.exe` 两次完整运行；`ctest --test-dir build-qa -C Release`。
2. **i18n**：`tests\test_i18n.ps1`（Windows PowerShell 5.1）——编译 `.ts`、构建探针、加载 `.qm`、逐 key 校验。
3. **性能**：`benchmarks\benchmark.ps1 -JsonPath .\build-qa\benchmark-results.json`（完整 35.4 s，20 项检查）。
4. **UI**：审阅 Lead 实机验证后留下的 5 张截图（[main](images/screenshot-main.png)、
   [english](images/screenshot-english.png)、[progress](images/screenshot-progress.png)、
   [no-hits](images/screenshot-no-hits.png)、[invalid-seed](images/screenshot-invalid-seed.png)）
   与 `src/ui/**`、`src/app/**` 源码；QA **没有**再运行 GUI/CUA（避免与 Lead 的打包构建冲突），
   CUA 实机验证由 Lead 完成。
5. **对拍**：新路线没有旧 CLI/旧内核可对拍；"参考"是公开 11 个已知点（外部事实向量）与只读
   `reference/cubiomes` 源码的静态同构性检查，见 §7。**没有官方游戏 oracle 对拍**。

## 3. 自动化测试结果

### 3.1 `witchfinder_tests`（394 项断言全部通过）

```powershell
.\build-qa\bin\Release\witchfinder_tests.exe
# 退出码 0；两次独立运行 wall 3.4 s；末尾：ALL TESTS PASSED (394 checks)
```

运行顺序：`testSeedParsingAndConfig` → `testStructureAndBiome` → `testEstimateKnownPoints` →
`testKnownRegionsEndToEnd` → `testSearchSmallRange` → `testThreadConsistencyAndSorting` →
`testCancellationAndJob`。

| 测试组 | 实测结果 |
|---|---|
| 种子解析 | `-9223372036854775808`、`9223372036854775807`、` 123 `、`+42`、`00012`、`-0` 接受；`9223372036854775808` / `-9223372036854775809`（越界一位）、空串、`12x`、`abc`、`1 2`、`1.5`、`0x10`、`1e3`、`+`、`-`、`--1`、`+ 42`、`12\n34` 拒绝 |
| 配置校验 | 默认 `seed=0`、区域 −512…511、阈值 −40、`threads=0`；`regionCount(default)=1,048,576`；X/Z 倒置、四个越界方向、阈值 −65 / 321 拒绝且 `reason` 非空；阈值 −64 / 320 接受；全图边界 −58594…58593 接受且 `regionCount=13,733,027,344` |
| 结构位置 / 群系门 | `(29,-6) → (15008,-2784)`；11 个参考点按 `floorDiv(x,512)` 反推区域后 `structurePosition` **11/11** 还原，`isViableSwampHut` **11/11** 通过；区域 `(0,0)` 的候选 `(0,128)` 非沼泽，阈值放宽到 320 的单区域搜索 **0 命中** |
| 11 点估算 Y | 逐点 `estimateFrameY` 与实测基准值一致；exact **8/11**、within1 **10/11**、within10 **11/11**、#11 diff **−9**（明细见 §3.4） |
| 11 点单区域端到端 | 11 个参考点各自所在区域一次单区域 `runSearch`：**11/11** 命中对应坐标与估算 Y，`processed=total=1`、`hits=1`、`completed=true`；共 1.24 s |
| 相邻区域 | `(28,-6)`、`(29,-7)`、`(30,-6)` 三个单区域均 0 命中（确认不是仅靠阈值命中） |
| 小范围搜索 `[-200..200]²` | hits=1：`15008/-55/-2784`、`/tp 15008 -55 -2784`；`processed=total=160,801`、`completed=true`、`cancelled=false`、`error=None`；0.71 s（本次） |
| 进度回调 | 小范围搜索收到 7 次回调（含最终）；回调不并发重入；`processed`、`hits` 单调不减；除最后一次外 `completed=false`/`cancelled=false`；最终 `processed=160,801`、`hits=1`、`completed=true`，且与 `outcome.progress` 一致 |
| 线程一致性 / 排序 | 小块 `[-20..19]²`、阈值 320：1/4/12 线程各 **33 命中**，集合与顺序逐条一致，按 `(approxY, x, z)` 严格排序；33 条逐条独立重算一致（位置=区域候选、沼泽门通过、`estimateFrameY` 相等）；区域归属 33/33；33 个候选通过群系门的数量恰为 33；首条 `54/-5040/1632`、末条 `80/5184/7296`；时间均 ~0.11 s（受固定 tick 支配，见 §4.5） |
| 开始前取消 | `cancel` 预先置 true：`cancelled=true`、`processed=0`、`completed=false`、`error=None`、0 命中；最终进度快照 `cancelled=true` |
| 运行中取消 / SearchJob | 区域 −1024…1023（4,194,304 格）、2 线程、种子 0：看到进度后取消，`cancel→wait` **0.095 s**（第 2 次运行 9820 进度点时为同一量级）；`isFinished=true`、`isRunning=false`、`cancelled=true`、`completed=false`、`error=None`；`takeOutcome()` 第二次返回默认值；`progress()` 在取走后仍保留最终快照；`start()` 运行中再次调用返回 false |
| 取消后重启 | 同一 `SearchJob` 再启单区域 `(29,-6)`：`completed=true`、`hits=1 (15008,-55,-2784)`、无旧数据串入 |
| 非法配置 | `runSearch` 对 X 倒置、阈值 321 返回 `SearchError::InternalError`（2）、0 命中、`completed=false`；经 `SearchJob` 同样传播错误、无崩溃；`SearchJob` 运行中析构自动取消并 join，耗时 **0.116 s** |

### 3.2 CTest

```powershell
& 'D:\Visual Studio\Visual Studio\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\ctest.exe' `
  --test-dir build-qa -C Release --output-on-failure
# 1/1 Test #1: witchfinder_core_tests .................. Passed  3.39 sec
# 100% tests passed, 0 tests failed out of 1
```

### 3.3 重跑一致性

- 连续两次运行 `witchfinder_tests`：均 exit 0、394 checks、wall 3.4 s。
- 将耗时字段归一化后比较输出：只有「运行中取消」的进度计数不同（9793 vs 9820 / 4,194,304），
  这是取消时刻的调度差异；**所有命中、坐标、估算 Y、排序、配置结论、i18n 外全部断言均相同**。
- 默认范围基准在同一会话重复 3 次：已知种子命中集合始终 1 条且相同；无命中种子始终 0 条（§4）。

### 3.4 11 个公开参考点的估算误差（种子 `-143551518615525778`）

`reference Y` 来自公开 MIT 项目 M33Galaxy/LowYSwampHut README §4.2，仅作外部事实测试向量。
本实现的 `approxY` 是**按朝向 7×9 / 9×7 footprint（63 列）的 cubiomes 等效地形噪声平均地表高度、
向零截断**，不是官方结构高度。

| # | X | Z | 参考 Y | 估算 Y | 偏差 | 
|---|---|---|---:|---:|---:|
| 1 | −18740992 | −18206128 | −54 | −55 | −1 |
| 2 | 15008 | −2784 | −54 | −55 | −1 |
| 3 | 7652592 | −26905808 | −43 | −43 | 0 |
| 4 | −12547840 | 13669712 | −43 | −43 | 0 |
| 5 | 8248000 | 17264960 | −44 | −44 | 0 |
| 6 | 12008512 | −681920 | −47 | −47 | 0 |
| 7 | −27133216 | 20324032 | −46 | −46 | 0 |
| 8 | 29190240 | −12559360 | −53 | −53 | 0 |
| 9 | 14535024 | −18059072 | −47 | −47 | 0 |
| 10 | −13654720 | −21911344 | −53 | −53 | 0 |
| 11 | −18756416 | 6244480 | −43 | −52 | −9 |

统计：**exact 8/11；|diff|≤1 10/11；|diff|≤10 11/11；平均绝对偏差 1.0 格；最大偏差 −9（#11）**。
与更新后的 [docs/verification.md](verification.md) / README 声明一致。此表说明「近似」的实际含义，
不是对官方 26.3 的误差承诺；默认范围约 ±262,144 格只覆盖 #2，其余 10 点通过核心测试单独验证。

## 4. 性能基准（本机实测）

命令与原始输出位置：

```powershell
.\benchmarks\benchmark.ps1 -JsonPath .\build-qa\benchmark-results.json
# 35.4 s wall；20 项检查全 PASS；原始数据 build-qa\benchmark-results.json（build-qa 不入库）
```

环境：见 §1；基准时间 2026-12-16 22:02:36 起；Windows PowerShell 5.1；12 逻辑 CPU；
期间 Lead 的 GUI 进程存在（通常空闲）且可能正在构建/打包，**未做 CPU 隔离**；数字是本机参考。
吞吐单位是**区域格 / 秒**（1 区域格 = 32×32 区块 = 512×512 方块），不是方块数或旧路线的「格」。
默认范围 = 1,048,576 区域格。

### 4.1 默认配置，已知种子 `-143551518615525778`，12 线程，3 次

区域 −512…511，阈值 −40，`/tp 15008 -55 -2784`。

| 运行 | 耗时 | 吞吐 | 命中 | processed/total |
|---|---:|---:|---:|---|
| 1 | 4.836 s | 0.2168 M 区域/s | 1 | 1,048,576 / 1,048,576 |
| 2 | 4.918 s | 0.2132 M 区域/s | 1 | 1,048,576 / 1,048,576 |
| 3 | 4.851 s | 0.2162 M 区域/s | 1 | 1,048,576 / 1,048,576 |
| **最好 / 中位** | **4.836 s / 4.851 s** | **0.217 / 0.216 M 区域/s** | 1 | 全部完成 |

每区域墙钟 ≈ 4.85 s / 1,048,576 ≈ 4.63 µs（12 线程合计；单线程实测约 26 µs/区域，见 §4.4）。

### 4.2 默认配置，无命中种子 `123456789`，12 线程，3 次

| 运行 | 耗时 | 吞吐 | 命中 | processed/total |
|---|---:|---:|---:|---|
| 1 | 4.287 s | 0.2446 M 区域/s | 0 | 1,048,576 / 1,048,576 |
| 2 | 4.854 s | 0.2160 M 区域/s | 0 | 1,048,576 / 1,048,576 |
| 3 | 4.372 s | 0.2398 M 区域/s | 0 | 1,048,576 / 1,048,576 |
| **最好 / 中位** | **4.287 s / 4.372 s** | **0.245 / 0.240 M 区域/s** | 0 | 全部完成 |

### 4.3 线程一致性（小块 `[-20..19]²`，阈值 320，1,600 区域）

| 线程 | 耗时 | 命中数 | 命中集合/顺序 |
|---:|---:|---:|---|
| 1 | 0.110 s | 33 | 基准 |
| 4 | 0.109 s | 33 | 与 1 线程逐条相同 |
| 12 | 0.110 s | 33 | 与 1 线程逐条相同 |

该小块耗时被固定 ~100 ms 协调 tick 支配，**不能**用来比较线程速度；它只用于验证命中集与排序
不随线程数变化（`benchmark.ps1` 同时校验 `(approxY,x,z)` 严格有序）。命中列表原始值见
`build-qa\benchmark-results.json`（33 行）。

### 4.4 线程扩展性（区域 −200…199，160,000 区域，阈值 −40，单次）

| 线程 | 耗时 | 吞吐 | 相对 1 线程加速 | 命中 |
|---:|---:|---:|---:|---|
| 1 | 4.172 s | 0.0384 M 区域/s | 1.00× | 1（15008/-55/-2784） |
| 4 | 1.256 s | 0.1274 M 区域/s | 3.32× | 同上 |
| 12 | 0.713 s | 0.2244 M 区域/s | 5.85× | 同上 |

- 4 线程效率 ≈83%，12 线程 ≈49%（含每 worker 初始化、12 逻辑核为 6 物理核 SMT、同机其它负载）。
- 三种线程数命中结果相同。**默认全范围（−512…511）的 1/4/12 线程扩展性未单独跑**（单线程预计
  ~30 s；时间原因跳过）；全范围只测了 12 线程 ×3（§4.1、§4.2）。线程一致性的强断言在小块上完成。

### 4.5 极小搜索的固定延迟下限（1 个区域，单线程，3 次）

| 运行 | 耗时 | 命中 |
|---|---:|---:|
| 1 | 0.102 s | 1（15008/-55/-2784） |
| 2 | 0.113 s | 1 |
| 3 | 0.116 s | 1 |

**实测 1 个区域也要 ~0.10–0.12 s**；1,600 区域小块在 1/4/12 线程也均为 ~0.11 s。原因见 §6 F2：
`runSearch` 的协调循环无条件先 `sleep_for(100 ms)`，再检查 worker 是否结束（`src/core/search/search_engine.cpp:124-129`）。
所以 v0.1 的极小任务延迟下限约 100 ms、进度/取消完成也有同量级延迟。默认 4.85 s 中约 0.1 s（~2%）
是这个 tick；对默认体验影响小，但属于真实性能缺陷/可优化点。实际默认运行中 `onProgress` 约每
100 ms 回调一次（与 docs/architecture.md、USAGE 所述一致）。

### 4.6 抖动说明

- 默认已知种子 4.836–4.918 s（±0.8%）；无命中 4.287–4.854 s（±6%）。同一 exe、同一参数，
  差异来自调度/同机 Lead 构建打包负载/缓存状态；中位与最好值均在上表列出，结论取中位。
- 这是一台 6 核 12 线程桌面机、未绑核、未清空后台。不要把这些数字当成其它机器的承诺；
  UI/文档未写死具体耗时，由本报告提供本机实测。

## 5. i18n 外部化验证（`tests\test_i18n.ps1`）

```powershell
.\tests\test_i18n.ps1
# 全部 [PASS]；I18N TESTS PASSED；exit 0
```

1. **key 集合**：`i18n/en.ts`、`zh_CN.ts`、`zh_TW.ts` 各 **39** 个 key，三份集合完全一致
   （`context name="WitchFinder"`）。无重复 key。
2. **源码覆盖**：扫描 `src/ui/*.cpp` 得到 36 个字面 key + 由 `I18n::availableLocales()` 推导的
   3 个动态 `language.*` key（`zh_CN` / `zh_TW` / `en`），共 **39**；与 `.ts` 比较：
   **缺失 0、未使用 0**。`language.label` 等也覆盖。
3. **译文质量结构检查**：所有译文非空；三个 locale 的 `%1…%N` 占位符集合一致、编号连续；
   `main_window.cpp` 中 27 处 `uiText("...")` 调用（含 `.arg(...)` 链）的 `.arg()` 数量与译文
   最大占位符编号一致（`scope.summary` 3、`status.searching` 4、`status.completed` 2、
   `status.noHits` 1、`status.cancelled` 3、`results.count` 1、`footer.credit` 1 等）。
   `zh_CN`/`zh_TW` 与英文相同的 12 条均为符号或语言名（`#`、`X`、`Z`、`简体中文` 等），符合预期。
4. **lrelease 编译**：三个 `.ts` 均 exit 0；生成 `en.qm` 5,093 B、`zh_CN.qm` 3,307 B、
   `zh_TW.qm` 3,313 B（SHA-256 前 16 位：`7C77B3B090243B0F`、`23E3A44D8D457E8A`、`FCFA1AAA4BF041BB`）。
5. **外部 `.qm` 可加载 + 全量逐 key 校验**：`tests/i18n_probe` 链接产品自己的
   `src/ui/i18n.cpp`，从 `cwd/i18n/<locale>.qm` 加载：
   - `I18n::initialize()` 自动选中系统语言 **zh_CN**（`loaded=1`）；
   - `zh_CN` / `zh_TW` / `en` 分别：`keys=39, mismatches=0, empty=0`；
   - locale 切换 `zh_CN → en` 后 `app.title` 正确变化；`load("xx_YY")` 返回 false，且
     `currentLocale()` 与当前译文保持不变（失败不破坏旧 translator）；
   - `I18n::t(const char*)` 与 `I18n::t(const QString&)` 两个重载均校验；
   - 输出 `I18N PROBE PASSED`。
6. **与真实构建/打包产物对照**：`build\bin\Release\i18n\*.qm` 与 `dist\WitchFinder\i18n\*.qm`
   三份均与本次新鲜 `lrelease` 输出**字节相同**（前述哈希/大小一致）。说明构建与打包拷贝的正是
   当前 `.ts` 的外部资源。
7. **译文未内嵌**：扫描 `build\bin\Release\WitchFinder.exe`，英文与中文的
   `status.completed` 文本片段（`Search complete: found`、`搜索完成：找到`）在 UTF-8 与 UTF-16LE
   中均不存在；仅存在 key 字面量（如 `app.windowTitle`）。与 `resources.qrc` 只含样式/图标、
   CMake 只复制 `.qm` 到 exe 旁的实现一致。**真实 CUA 语言切换已由 Lead 实机验证**（截图
   [screenshot-english.png](images/screenshot-english.png) 可佐证）。
8. 未做：译文语义/母语润色审校（仅结构/占位符/加载校验）；未在缺 `.qm` 的 GUI 场景下做 CUA。

## 6. 发现的问题与风险（QA 未改源码）

> 分级是 QA 建议：中低 = 值得尽快修但不阻断 v0.1 发布；低 = 清理/加固。**核心判定/排序/取消未发现
> 功能错误**；以下是审阅与实测发现。

### F1（中低，UI 状态 / 可能误用旧结果）非法种子不会清掉上一轮的结果与状态

- **现象/证据**：Lead 的 [screenshot-invalid-seed.png](images/screenshot-invalid-seed.png) 显示：
  种子输入框为 `abc`，顶部出现「种子无效…」错误，但下方仍保留上一轮种子的 `15008 / -55 / -2784`
  行、100% 进度条、`搜索完成: 找到 1 个估算 Y ≤ -40 的候选。` 和「搜索完成」状态。
- **原因**：`MainWindow::onStartClicked()`（`src/ui/main_window.cpp:447-458`）校验失败时只设置
  `errorKey_ = "error.invalidSeed"` 并 `refreshError()`，没有清空 `hits_`/`lastProgress_`/结果状态；
  旧结果与旧完成状态继续可见。
- **风险**：用户改了种子后输入非法值，旧 `/tp` 仍看起来像"当前结果"，可能复制到错误种子对应的命令；
  按钮/进度/状态也与当前输入不一致。不是崩溃，不是数据错误（旧结果本身是上一轮正确结果）。
- **建议**（任选其一）：校验失败时把 `hits_`/`lastProgress_` 清空、状态恢复 `Idle` 并刷新
  （最直接，同时清掉进度条与旧空状态）；或在结果区显著标注「结果属于上一次搜索的种子 <旧种子>」并
  把旧 `activeConfig_` 记住。当前 Lead 的截图是已知行为，**请 docs-writer 至少在 USAGE 说明**，
  或发布前修 UI。
- 复现：完成一次已知种子搜索 → 把种子改为 `abc` → 点「开始搜索」。

### F2（中低，性能）`runSearch` 固定 ~100 ms 协调 tick 造成小任务延迟下限

- **证据**：§4.5：1 个区域单线程 0.102–0.116 s；1,600 区域 1/4/12 线程均 ~0.11 s；1 区域内实际
  判定远小于 1 ms（11 个单区域端到端总 1.24 s 即每点 ~0.11 s）。默认 4.85 s 中含 ~0.1 s。
- **原因**：`src/core/search/search_engine.cpp:124-129`：
  `while (activeWorkers > 0) { sleep_for(100ms); onProgress(snapshot); }`，即 worker 已结束时
  协调线程仍可能先睡满 100 ms；进度/取消完成也以该 tick 为粒度。`kProgressIntervalMs = 100`。
- **影响**：小范围/取消路径的最小延迟 ~0.1 s；线程一致性小块测试的耗时被 tick 掩盖；默认影响约 2%。
  不是正确性问题，进度与取消语义本身已测试通过。
- **建议**：用 condition_variable/atomic wait 带超时（或每 10 ms 检查活跃 worker）唤醒；保留每
  100 ms 的进度回调节流；例如在 sleep 前检查 `activeWorkers`，或 worker 最后一个结束时 notify。
  回归可断言 1 区域搜索 < 50 ms。

### F3（低，健壮性）`runSearch` 的异常路径可能 `std::terminate`

- **审阅**：`src/core/search/search_engine.cpp:117-121` 逐个 `emplace_back(worker)`；若第 N 个线程
  创建抛 `std::system_error`，已创建线程仍 joinable，`std::vector<std::thread>` 析构会
  `std::terminate`。同理 `onProgress` 回调抛异常时（L127/L156）栈展开会销毁 joinable 的
  `threads`，也会 terminate（当前 UI 回调只锁 mutex/赋 progress，实际不会抛）。
- **建议**：改用 `std::jthread`/try-catch 中 request cancel + join；或将回调异常在协调循环内捕获并
  转为 `InternalError`。触发概率低（线程创建失败/回调抛异常），但属真实未处理路径。

### F4（低，边界/加固）`regionCount` 的 int 溢出与 `threads` 校验缺失

- `src/core/model/types.cpp:23`：`config.regionMaxX - config.regionMinX + 1` 先在 `int` 中计算再
  转 `int64_t`。对合法配置（世界边界内 ≤117,188）安全；但 `runSearch` 在**非法配置**的错误路径
  （`search_engine.cpp:47-53`）仍会调用 `regionCount(config)`，若传入 `INT_MIN..INT_MAX` 之类
  极端值会有有符号溢出 UB。建议先各自转 `int64_t` 再相减。
- `validateSearchConfig` 不校验 `threads`；`threads<0` 被 `resolvedThreadCount` 当成"自动"。
  UI 不暴露线程数，当前无影响；未来若可配置，建议明确拒绝 `<0`（`0` 保持自动）。
- 两者未在当前 UI 可达路径触发，属代码审阅发现；未写会触发 UB 的断言。

### F5（低，i18n 降级路径）缺 `.qm` 时语言选择与界面不一致

- 审阅 `src/ui/main_window.cpp:541-552`：`I18n::load(locale)` 失败时显示 `error.translation`，
  但 `languageCombo_` 仍停在新选（加载失败）的 locale，而 `currentLocale()`/界面仍是旧语言；
  没有把组合框回滚到当前 locale。`src/ui/i18n.cpp:74-90` 失败时保留旧 translator 是正确的，
  但 UI 没同步选择状态。
- 若发布目录缺少整个 `i18n/` 目录：`I18n::initialize()`（`i18n.cpp:66-72`）尝试 preferred 与 en
  都失败后 `loaded=false`，界面会显示原始 key（如 `app.title`），无友好错误；而 `README`/USAGE
  已要求保留 `i18n/` 目录。当前 `dist\WitchFinder\i18n` 存在且完好（§5.6）。
- 建议：加载失败时把 combo 设回 `currentLocale()`（或禁用该项）并保留错误提示；启动若未加载任何
  catalog，可显示一条可见错误而不是裸 key。低概率（需用户删/损坏 `.qm`），当前正常安装未触发。

### F6（低，清理）`activeConfig_.lowYThreshold != 0` 的回退与不可达的 `error.init`

- `src/ui/main_window.cpp:325`：`threshold = activeConfig_.lowYThreshold != 0 ? ... : cfg.lowYThreshold`；
  v0.1 固定阈值 −40 所以永远正确；若未来允许阈值 0，状态栏会误显示 −40。属潜在陷阱，建议直接使用
  `activeConfig_.lowYThreshold` 或显式记录"是否有活动配置"。
- `error.init` / `SearchError::InitializationFailed`：`runSearch` 当前只会返回 `InternalError`
  或 `None`，`InitializationFailed` 从未产生，`error.init` 文案实际不可达；`error.startFailed`
  只在 `std::thread` 创建失败时可达。不是 bug，可清理或补真实初始化错误分类。
- `error.translation` 在文案上可见；`error.invalidSeed` 已由截图验证。

### F7（信息，文档 / 验证范围）工具链记录已对齐；PowerShell 7 未实测

- 审阅过程中 docs-writer 已把工具链记录更新为 **VS 18 2026 / VS 18.10.1 / cl 19.51.36257**、
  CMake 4.3.1、Qt 6.11.2（`docs/architecture.md:88`、`:346`、`README.md:108`），与本次
  `cl.exe` / CMake 实测一致（本机 toolset 14.51.36231）。未发现其它剩余不一致：separation 24、
  按朝向 7×9/9×7 footprint、exact 8/11、±1 10/11、±10 11/11、#11 −9、15008 估算 −55 均已与
  本报告实测对齐。
- 唯一未验证的兼容性声明：`README.md:70`、`:119` 称脚本也支持 PowerShell 7（`pwsh`）；本机只装了
  Windows PowerShell 5.1，QA 的脚本实际只在 5.1 下运行过（按 5.1 语法编写）。**PS7 未实测**；
  建议文档注明，或由有 PS7 的环境补跑 `tests/test_i18n.ps1`、`benchmarks/benchmark.ps1` 后去掉限定。

## 7. 与参考 cubiomes 的等价性（静态审阅，不是二进制对拍）

新路线不再有旧 M33 CLI 可对拍；`reference/cubiomes` 是只读 submodule（commit `d7321b4`），
其 CMake 对 MSVC 直接 `FATAL_ERROR`，本次未单独编译参考库做随机种子对拍。QA 做了代码级对照：

| 项 | `reference/cubiomes` | 本实现 | 结论 |
|---|---|---|---|
| Swamp_Hut 配置 | `finders.c:127`：`s_swamp_hut = {14357620, 32, 24, Swamp_Hut, 0,0}` | `cubiomes_adapter.cpp:23-25`：salt 14357620、spacing 32、separation 24 | 一致 |
| 区域→候选 | `finders.h:900-946` `getFeatureChunkInRegion`（LCG 常数、`(r*(s>>17))>>31`、`(s>>17)%r` 分支）与 `getFeaturePos`（`(regX*32+off)<<4`） | `cubiomes_adapter.cpp:37-73` 等效实现 | 一致（含负数区域；11 点实测命中） |
| 朝向 RNG | `finders.h:578-585` `chunkGenerateRnd`：`nextLong*chunkX ^ nextLong*chunkZ ^ seed` 后重新 setSeed | `cubiomes_adapter.cpp:79-91` `hutOrientation` | 一致（11 点 footprint 估算验证） |
| 群系门 | `finders.c:2018-2040`：mc≥1.18，Swamp_Hut → `getBiomeAt(g,0,chunk*4+2,319>>2,chunk*4+2)`，要求 `id==swamp` | `cubiomes_adapter.cpp:120-132`：`sampleBiomeNoise(bn, nullptr, chunk*4+2, 79, chunk*4+2, nullptr, 0)`，`biome==swamp` | 逐参数一致；`getBiomeAt` 的 scale-0 路径经 `genBiomeNoiseScaled→genBiomeNoise3D`（scale=1,mid=0,flags=0）等价为直接 `sampleBiomeNoise` |
| 地形 Y | `generateRegion(..., colYMin=0, colYMax=48, ys, flag=1)` 的列顶高度语义 | `cubiomes_adapter.cpp:134-178`：按朝向 7×9/9×7，最多 2×2 区块，`generateRegion` 取列顶，63 列均值向零截断 | 11 点对照通过；与参考点的差异见 §3.4 |
| footprint 方向 | 公开参考点 dir | `hutOrientation`：dir 0/2→7×9，1/3→9×7 | 与参考表一致（大小与误差结果佐证） |

> 结论：**位置/群系门/朝向的实现与 cubiomes 参考源码在静态上同构，并由 11 个公开点的位置/群系
> 及估算 Y 实测支撑**；但没有对参考库做独立编译后的随机对拍，也没有官方 26.3 oracle / 游戏验证。
> 这是一项 **v0.1 已声明的近似路线限制**，不是隐藏缺陷。

## 8. 未覆盖 / 限制 / 残留风险

- **精度**：没有官方 26.3 oracle、没有下载 server jar、没有真实游戏生成 / 实际结构框架最低 Y
  对拍。估算 Y 是 63 列地形噪声平均地表高度（向零截断），不含 carver、含水层、真实 piece 生成/
  碰撞；11 点中 3 点与公开参考不一致（2 个 −1、1 个 −9）。阈值 −40 附近可能因估算误差漏选/误选。
  不得宣称 cubiomes 精确或与游戏 100% 一致。
- **11 点只是外部参考向量**：来自 M33Galaxy/LowYSwampHut 公开 README，不是官方真值；且其中 10 点
  分布在默认搜索范围之外，只由核心测试逐点验证，不会出现在默认 UI 结果中。
- **未单独实测**：默认全范围（−512…511）在 1/4 线程下的扩展性（仅 12 线程 ×3 与 −200…199 的
  1/4/12 对照）；其它种子（仅两个）；阈值 −40、320 之外；极端线程数/范围；全图搜索（v0.1 范围固定，
  不需要）；PS7；非 MSVC 工具链；其它 Windows/DPI；zip 解压后独立启动（打包与 CUA 由 Lead 验证，
  QA 仅核对了 dist 中 `.qm` 哈希、文件存在与 exe 不内嵌译文）。
- **UI**：QA 未独立运行 GUI/CUA 事件级测试；依据 Lead 的 5 张实机截图 + 静态源审阅。F1 的非法种子
  旧结果、F5 的缺 `.qm` 降级未在 GUI 中实机操作复现（F1 有 Lead 截图直接证据）。中文/繁体译文只做
  了结构检查，未做母语语义审校。
- **并发/健壮性**：只做了 12 线程、104 万区域规模；没有压力测试/长时间稳定性/故障注入；F3 的
  线程创建失败与回调抛异常、F4 的极端配置溢出是审阅发现，未构造触发用例。
- **取消时刻**：运行中取消的 `processed` 数量随调度略有不同（9793/9820）；结果集保留已完成部分
  的语义已测试，但具体值不可复现是正常的。
- **性能数字**：同机有 Lead 的构建/打包活动、未隔离 CPU；仅本机本日参考，非承诺。吞吐按区域格计，
  与旧路线的「格/s」不可直接比较。
- **清理**：build-qa、benchmark-results.json、qa-run1/2.txt 为忽略的本地产物；未提交。

## 9. 复现命令（Windows PowerShell 5.1）

```powershell
$cmake = 'D:\Visual Studio\Visual Studio\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
$ctest = 'D:\Visual Studio\Visual Studio\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\ctest.exe'

# 1) 构建测试（独立目录，不动 Lead 的 build）
& $cmake -S . -B build-qa -G "Visual Studio 18 2026" -A x64 `
    -DCMAKE_BUILD_TYPE=Release -DWITCHFINDER_BUILD_GUI=OFF -DWITCHFINDER_BUILD_TESTS=ON
& $cmake --build build-qa --config Release --target witchfinder_tests --parallel

# 2) 核心回归（约 3.4 s）+ CTest
.\build-qa\bin\Release\witchfinder_tests.exe
& $ctest --test-dir build-qa -C Release --output-on-failure

# 3) i18n（key 覆盖 / lrelease / 外部 .qm 探针；约 10 s 首次编译探针）
.\tests\test_i18n.ps1

# 4) 基准（完整约 35 s；Quick 仅 1 次重复；FullScaling 额外跑默认范围 1/4/12）
.\benchmarks\benchmark.ps1 -JsonPath .\build-qa\benchmark-results.json
# .\benchmarks\benchmark.ps1 -Quick
# .\benchmarks\benchmark.ps1 -FullScaling -JsonPath .\build-qa\benchmark-results-full.json
```

手工单次基准例：

```powershell
.\build-qa\bin\Release\witchfinder_tests.exe --benchmark --radius 512 --threads 12 --threshold -40 --repeat 3 --dump
.\build-qa\bin\Release\witchfinder_tests.exe --benchmark --seed 123456789 --radius 512 --threads 12 --threshold -40 --repeat 3 --dump
.\build-qa\bin\Release\witchfinder_tests.exe --benchmark --radius 20 --threads 1 --threshold 320 --dump
```

## 10. 交付判断与建议

- **建议**：在保持「近似模式、非精确、进游戏确认」声明的前提下，v0.1 的本次 QA 覆盖范围内可以交付。
  没有发现错误命中/错误排序/取消失效/i18n 失效/崩溃类阻断缺陷。
- **发布前可选（按性价比）**：
  1. F1：非法种子时清理旧结果/状态（或明确标注旧结果所属种子）；避免复制到错误 `/tp`（最值得做）。
  2. F2：把协调 tick 改成可唤醒等待，去掉 100 ms 最小延迟；同时让 §4.3 的线程一致性耗时更有意义。
  3. F7：在 README/USAGE 注明 PowerShell 7 未实测，或由有 PS7 的环境补测。
  4. F3/F4：异常安全与 `regionCount` int64 计算加固（低风险清理）。
- **后续准确性里程碑（不在 v0.1）**：官方 26.3 oracle / 真实生成对拍、carver/含水层/piece 真实 Y、
  失败案例库、更多种子与阈值、更大范围性能与批次功能；这些未验证项不应被 v0.1 文案暗示为已支持。

---

*报告内所有数字均来自 2026-12-16 本机 `build-qa` 实测；原始输出见 `build-qa\qa-run1.txt`、
`build-qa\qa-run2.txt`、`build-qa\benchmark-results.json`（均为本地构建产物，不入库）。*

---

## 11. 发布前修整（Lead，2026-12-16 22:00–22:10）

QA 报告完成后，Lead 在 `feat/v0.1-minimal` 上处理了 F1–F5，并重新构建、测试与重打包：

| 项 | 状态 | 处理与复核 |
|---|---|---|
| F1 非法种子残留旧结果 | **已修** | `MainWindow::onStartClicked()` 校验失败时清空 `hits_`、进度、表格与结果状态，回到 Idle；错误条保留。CUA 实测：种子 `abc` 后 `progress=0`、`count=0 条`、状态「就绪…」、空状态、错误条正确；`screenshot-invalid-seed.png` 已重拍。 |
| F2 固定 100 ms 协调延迟 | **已修** | `runSearch` 协调循环改为 `condition_variable::wait_for` + worker 最后一个退出时 notify；保留 100 ms 进度节流。最终基准：单区域 0.002–0.003 s（原 0.102–0.116 s）；默认范围 12 线程 3 次 4.535 / 5.121 / 5.530 s（中位 5.121）；无命中种子 4.545 / 4.113 / 4.417 s（中位 4.417）；缩放 −200…199：1T 4.961 / 4T 1.249 / 12T 0.708 s。`benchmark.ps1` 20 项检查全 PASS。 |
| F3 异常路径 terminate | **已加固** | 线程创建改为计数+try/catch，失败时置 `workerFailed/abortRequested/cancelSeen` 并 join 已启动线程；`onProgress` 异常在协调器内捕获并转为失败/停止，不再穿过 joinable `threads`。未做故障注入（线程创建失败/回调抛异常未人为构造）；正常路径回归通过。 |
| F4 `regionCount` 溢出 / threads 校验 | **已修** | `regionCount` 先转 `int64_t` 再相减；`validateSearchConfig` 新增 `threads < 0` 拒绝（0 仍表示自动）。非法配置测试仍 `error=2`。极端参数与 `threads<0` 未新增自动化断言。 |
| F5 i18n 加载失败回滚 | **已修** | `onLanguageChanged` 加载失败时显示 `error.translation` 并调用 `populateLanguageCombo()` 回滚到仍加载的旧语言；正常三语切换回归通过（`tests/test_i18n.ps1`：I18N TESTS PASSED）。缺 `.qm` 的整目录降级未做 GUI 故障注入。 |
| F6 阈值回退 / 不可达 error.init | 未改 | v0.1 固定阈值 −40，不影响当前行为；留待后续版本清理。 |
| F7 PowerShell 7 未实测 | 保留声明 | 脚本仍以 Windows PowerShell 5.1 编写与实测；README/USAGE 将注明 PS7 未实测（见文档最终文本）。 |

修整后的回归（`build` 目录，VS 18 2026 / MSVC 19.51）：

```text
known points: exact=8/11 within1=10/11 within10=11/11
known regions end-to-end: matched=11/11 elapsed=0.02s
small search [-200..200]^2: hits=1 elapsed=0.68s processed=160801/160801
threads=1: hits=33 elapsed=0.066s / threads=4: 0.021s / threads=12: 0.017s
cancel mid-run: progress=9172/4194304, cancel->wait 0.002s
ALL TESTS PASSED (某次采样 394 checks；条件断言数随取消时刻略有浮动，最终打包时一次为 386)
```

`tests/test_i18n.ps1`：I18N TESTS PASSED；`benchmarks/benchmark.ps1`：BENCHMARK PASSED (20 checks)。
发布前版本的所有命中、排序、估算 Y 与 11 点误差与 QA 原报告一致；仅取消瞬间的 processed 数量与耗时随调度/修整变化（属预期）。

---

# 第二部分：WitchFinder v0.2.0 QA 与实测报告（2026-12-17）

> 适用版本：**WitchFinder v0.2.0**（近似模式，未发布）；分支 `feat/witchfinder-ui`；QA 时 HEAD
> `0cad4f5`（v0.1 main 合并点）+ 未提交的 v0.2 工作树；最终 GUI 构建 `build\bin\Release\WitchFinder.exe`
> 时间戳 **13:34:25**（含 AMD 退出钩子规避 + 验收后 `Field.qml` 仅 Enter 修复）、`i18n\*.qm` 13:17:04
> （Asia/Shanghai）；最终 dist 重打包 **13:40:02**（zip SHA-256 `211F5232…A507`；仅同步定稿文档，exe/qm
> 与此前 13:34:45 zip 相同）。任务：共享任务 `task-9`。
>
> **范围与口径**：v0.2 改名 **WitchFinder**、UI 从 Qt Widgets 换为 **QML**（紫色女巫主题，照搬
> SlimeFinder 骨架）、i18n 改为**中文源文案作 key**、新增若干占位/预览面板；**核心搜索/精度逻辑与
> v0.1 相同**（`src/core/**` 仅命名空间改名；`SearchConfig`、默认范围、阈值、估算 Y、11 点误差均
> 未变，第一部分 §3–§7 结论继续适用）。v0.2 仍是**近似模式**，不宣称 cubiomes 精确、不保证游戏内
> 真实生成、不做官方 oracle 对拍。

## 12. v0.2 结论摘要

| 项目 | 结果 |
|---|---|
| 核心 `witchfinder_tests` | **通过**：两次 1.13 s / 1.51 s、exit 0；断言数 392–400（随进度回调 6/7 次浮动）；0.2.0 版本断言、11 点、线程、取消、SearchJob、非法配置全部通过 |
| CTest `witchfinder_core_tests` | **通过**：1/1，1.09 s（总 1.16 s） |
| 11 点精度 / 默认搜索 | 与 v0.1 完全一致：exact 8/11、within1 10/11、within10 11/11、#11 −9；已知种子命中 `(15008, -55, -2784)`；`123456789` 0 命中 |
| 基准（12 线程 ×3） | 默认已知种子 **4.855 / 4.834 / 4.750 s**（中位 **4.834 s**、最好 **4.750 s**，≈0.217–0.221 M 区域/s）；无命中种子 **4.468 / 4.016 / 4.355 s**（中位 **4.355 s**、最好 **4.016 s**）；1 区域 **0.002–0.003 s**（v0.1 的 100 ms tick 已修） |
| i18n（中文源 key，468 条） | **通过**：QML 532 处 + C++ 32 处 literal 全覆盖；3 个 `.ts` 各 468 key、三集合与源码零缺失/零多余；zh_CN==源；占位符/10 处 `.arg()` 一致；en 无 CJK；lrelease 成功；外部 `.qm` probe 三语 468 keys 0 mismatch；build 的 `.qm` 与新鲜编译字节相同；exe 未内嵌 en/zh_TW 长译文 |
| UI env smoke | AMD 规避后 build（13:25:25）：**33/33 场景 exit 0、235 checks 全 PASS**（170.8 s）；**最终 build（13:34:25，仅 Field Enter-only 修复）的 zip 独立解压复跑 6 场景：45 checks 全 PASS**（known done / settings / English done / locale-switch-en / min-size-en-done / settings-en-min，43.1 s）；13:40:02 最终 zip 仅同步文档，另解压复跑 known-done exit 0（10 checks）。全部 stderr/stdout 空、截图有效且两两不同；`smoke-09-settings-page` exit 0。修复前 13:17:01 build 的 1 次退出崩溃见 §17.5 |
| UI 额外窄屏/英文/切换检查 | 已并入最终 33 场景（29–33，均 PASS）：English 1000×650 完成/设置/Validate、About、运行时切 zh_TW；English 1000×650 有若干省略号截断（控件不丢，见 §19 B2） |
| 运行中语言切换 | `WITCHFINDER_LOCALE_AFTER=en` 最终 build 上**整窗英文**（初始页、运行中页）；切 zh_TW 整窗繁中；修复前旧快照确为中英混合（见 §17.4） |
| UI 静态审阅 | **45 checks 通过**：57 个 `backend.*` 引用/3 个 Connections/5 个 handler 与 `QmlBridge` 一致；仅 2 个固定 GitHub URL；无 QML 网络 API；更新仅按钮触发；404→noRelease；占位 117 处标记；SeedsPage 不读 hits/不 start；结果仅来自 `outcome.hits`；copy `/tp` 路径完整；`Field.qml` 仅 `onAccepted`（Enter）触发；9 条终端命令存在；17 个 env hook 齐全 |
| 打包验证（dist/zip） | **通过（最终 zip）**：**36,470,090 B / SHA-256 `211F52323CA7F534F1D4C2290570846F0F4C1C50A8799BAF8FF2E83BCEBCA507`**；1,424 文件 ≈92 MB；exe SHA-256 **`44A62927CA867B1704BB7CF50BFE6526687FCAA61D426574E19287FC2B88F334`** 与 build 一致；`WitchFinder\qmldir`+src 副本、3 个 `.qm`（与新鲜编译字节相同）、Qt Quick/QML 模块、VC runtime、README/CHANGELOG/USAGE 与根 SHA 一致；13:34:45 zip 独立解压跑 6 场景 45 checks 全 PASS；**13:40:02 最终 zip 仅同步文档**（与前一 zip 文件列表相同，只有 README/CHANGELOG/USAGE 改变），另解压复跑 known-done exit 0；更早版本 zip 曾跑 12 场景 / 3 场景全 PASS（见 §18） |
| 阻断性缺陷 | 在 QA 覆盖范围内**未发现**应用逻辑级阻断缺陷；残余风险见 §19（AMD 第三方钩子退出崩溃已规避但仍属驱动级残余；English 最小窗口省略号；update 无显式超时等） |
| 发布建议 | **建议可按 v0.2.0 发布**（保持「近似模式/进游戏确认」声明；占位功能已显著标注）；发布说明应保留 §19 的残余风险，不写「全 UI/所有机器 100% 稳定」 |

## 13. 环境、构建与 QA 资产（v0.2）

### 13.1 环境

| 项 | 值 |
|---|---|
| 日期 | 2026-12-17（Asia/Shanghai） |
| OS / CPU / RAM | Windows 11 企业版 10.0.26300 x64；AMD Ryzen 5 5600 6C/12T；15.9 GB |
| 编译器 / 工具链 | MSVC `cl.exe` 19.51.36257（toolset 14.51.36231，VS 18 2026）；CMake 4.3.1-msvc1 |
| Qt | 6.11.2 `msvc2022_64`（Quick / QuickControls2 / QuickLayouts / Svg / Network / LinguistTools；Basic style） |
| Shell | Windows PowerShell 5.1.26100.10248（`pwsh` 未安装；新增脚本均为 ASCII、PS 5.1 语法） |
| 分支 / HEAD | `feat/witchfinder-ui` / `0cad4f5` + 未提交 v0.2 工作树（QA 时 `git status` 54 项变更） |
| 最终 GUI 构建 | `build\bin\Release\WitchFinder.exe` **13:34:25**（3,665,920 B，SHA-256 `44A62927CA867B17…F334`，含 AMD 退出钩子规避 + 验收后 `Field.qml` `onAccepted` 修复；AMD 规避前 13:17:01 构建的崩溃证据见 §17.5）；`i18n\*.qm` 13:17:04；`WitchFinder\qmldir` 13:17:04；最终 dist 13:40:02（仅文档同步） |
| QA 独立构建 | `build-qa`（重新创建；`WITCHFINDER_BUILD_GUI=OFF`、`WITCHFINDER_BUILD_TESTS=ON`） |

### 13.2 构建与警告

```powershell
$cmake = 'D:\Visual Studio\Visual Studio\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
& $cmake -S . -B build-qa -G "Visual Studio 18 2026" -A x64 `
    -DCMAKE_BUILD_TYPE=Release -DWITCHFINDER_BUILD_GUI=OFF -DWITCHFINDER_BUILD_TESTS=ON
& $cmake --build build-qa --config Release --target witchfinder_tests --parallel
```

- 配置/编译/链接成功（exit 0）；产物 `build-qa\bin\Release\witchfinder_tests.exe`。
- 与 v0.1 相同：`witchfinder_core` 的 `/W4` 编译 `cubiomes_adapter.cpp` 时从 vendored 头文件产生 C4201
  「无名称的结构/联合」提示（无 error）；`witchfinder_cubiomes_port` 为 `/W0`。
- 根 `CMakeLists.txt` 的 GUI 目标 `WitchFinderApp`（输出 `WitchFinder.exe`）、测试目标 `witchfinder_tests`、
  测试名 `witchfinder_core_tests`、`cmake/QmlUi.cmake` 均按 v0.2 命名；`build-qa` 不构建 GUI。
- **GUI 快照**：最终 build（13:34:25）后把 `build\bin\Release` 整目录复制到 `build-qa\app-snapshot`（**不放
  `build-qa\ui-run`**：Lead 的临时截图清理脚本会按 `*ui-run*` 杀进程，13:10 曾因此误杀 QA 场景，非应用
  问题）。快照含 exe、Qt DLL/插件、`WitchFinder\qmldir`、`i18n\*.qm`；`tests\test_ui_smoke.ps1` 默认
  使用它，亦可用 `-AppDir` 指向任意独立运行目录。

### 13.3 QA 新增/更新的文件（写作用域内）

| 文件 | 变更 |
|---|---|
| [`tests/test_core.cpp`](../tests/test_core.cpp) | 适配 `witchfinder` 命名空间 / 0.2.0；新增 `threads<0` 拒绝、极端非法边界 `regionCount(INT_MIN..INT_MAX)=2^32` 回归；保留 v0.1 全部金标准/线程/取消/Job 断言 |
| [`tests/test_i18n.ps1`](../tests/test_i18n.ps1) | **重写**为中文源 key 版：QML/C++ literal 提取（镜像 `scripts/i18n_extract.py`）、三 `.ts` 集合/源码一致性、zh_CN==源、占位符/.arg()、en 无 CJK、lrelease、外部 `.qm` probe、build/dist 哈希对照、exe 未内嵌译文扫描；旧 key 版 `.ts` 会以 `[PENDING]` exit 3 等待 |
| [`tests/i18n_probe/main.cpp`](../tests/i18n_probe/main.cpp) | 去掉旧 `app.title` 等 key 依赖；从 expected.json 动态选区分性 key，校验切换/失败保留状态；逐 locale 全量逐 key 比对 |
| [`benchmarks/benchmark.ps1`](../benchmarks/benchmark.ps1) | 名称改为 WitchFinder v0.2 / `witchfinder_tests`；新增「1 区域 <0.5 s（旧 100 ms tick 回归）」断言 |
| [`tests/test_ui_smoke.ps1`](../tests/test_ui_smoke.ps1) | **新增**：env 驱动 33 个场景定义（28 个全量矩阵 + 5 个最终英文窄屏/运行时切换检查）；.NET Process 捕获真正 exit code；检查 exit/stderr/stdout/PNG 签名/尺寸/两两不同；QSettings 快照恢复；不 kill 其它 GUI |
| [`tests/test_ui_static.ps1`](../tests/test_ui_static.ps1) | **新增**：QML↔QmlBridge 接口、Connections 信号、网络/GitHub-only、占位标注/不伪造数据、copy `/tp`、`Field` 仅 Enter、终端命令、env hooks、版本静态检查（**45 checks**） |
| [`docs/qa-report.md`](qa-report.md) | 保留 v0.1 原文，新增本 v0.2 章节 |

QA 未修改 `src/**`、`cmake/**`、`i18n/**`、`scripts/**`、`README.md`、`docs/` 其它文件。

## 14. 核心回归（核心逻辑与 v0.1 相同）

最终两次运行（`build-qa\bin\Release\witchfinder_tests.exe`，最终 build 之后）：

```text
WitchFinder 0.2.0 core regression tests
known points: structurePosition ok=11/11, biome viable=11/11
known points: exact=8/11 within1=10/11 within10=11/11
known regions end-to-end: matched=11/11 elapsed=0.02s
small search [-200..200]^2: hits=1 elapsed=0.66s processed=160801/160801
  progress callbacks=6 (final completed=1)
threads= 1: hits=33 elapsed=0.066s
threads= 4: hits=33 elapsed=0.020s
threads=12: hits=33 elapsed=0.018s
patch [-20..19]^2: viable candidates=33, hits=33, ordering/thread consistency ok
cancel-before-start: cancelled=1 processed=0
cancel mid-run: progress=7253/4194304, cancel->wait 0.002s
invalid config: error=2, hits=0, completed=0
SearchJob destructor while running: 0.040s
ALL TESTS PASSED (392 checks)
```

- 第 2 次运行：exit 0、1.51 s、`ALL TESTS PASSED (400 checks)`；进度回调 7 次，取消时进度 8029。
  **断言数 392–400 随条件性进度事件数浮动**（每次回调在循环内多做 8 项检查），不是失败/漏测；
  两次运行的全部命中、坐标、估算 Y、排序、配置结论与错误码相同，仅「运行中取消」的进度点不同
  （7253 vs 8029；调度固有）。
- **版本断言**：`kAppVersion == "0.2.0"`（输出首行也打印 `WitchFinder 0.2.0 core regression tests`）。
- **v0.2 加固回归**：`validateSearchConfig` 对 `threads=-1` 拒绝、`threads=0/3` 接受；
  `regionCount` 对 `INT_MIN..INT_MAX` 单行返回 `4,294,967,296`（int64 无溢出），同时 `validate` 拒绝。
- **11 点**：与第一部分 §3.4 表逐点一致；`15008 → approxY −55`；#11 `−52`（偏差 −9）；11 个单区域
  端到端全部命中；非沼泽候选 `(0,128)`（区域 (0,0)）过滤；相邻区域 0 命中。
- **线程一致性**：`[-20..19]^2`、阈值 320：1/4/12 线程各 33 命中，逐条集合/顺序一致、严格
  `(approxY,x,z)` 排序、33 条独立重算一致；1/4/12 耗时 0.066 / 0.020 / 0.018 s（v0.1 旧版 ~0.11 s
  各线程，tick 修复后差异可见）。
- **取消/Job**：开始前取消 `processed=0`；运行中取消 `cancel→wait 0.002 s`；取消后重启命中
  `15008/-55/-2784`；非法配置 `error=2`；运行中析构 0.040 s；`takeOutcome` 只取一次、`progress()`
  保留最终快照。
- **CTest**：`ctest --test-dir build-qa -C Release --output-on-failure` → `witchfinder_core_tests`
  1/1 Passed **1.09 s**（总 1.16 s）。

## 15. 性能基准（v0.2，`benchmarks\benchmark.ps1`）

命令：`.\benchmarks\benchmark.ps1 -JsonPath .\build-qa\benchmark-results-v02.json`（13:16:54 起，34.5 s，
21 checks 全 PASS；核心代码最终 UI rebuild 未改动，因此数据有效）。吞吐单位 = **区域格/s**
（1 区域格 = 32×32 区块 = 512×512 方块），不是方块/秒或旧路线「格/s」。同机有 Lead 的构建/截图活动，
未做 CPU 隔离；数字仅本机参考。

### 15.1 默认配置（区域 −512…511，1,048,576 区域），12 线程 ×3

| 种子 | 3 次耗时 | 最好 / 中位 | 吞吐（最好 / 中位） | 命中 |
|---|---|---|---|---:|
| `-143551518615525778` | 4.855 / 4.834 / 4.750 s | **4.750 s / 4.834 s** | **0.2208 / 0.2169 M 区域/s** | 1：`(15008, −55, −2784)` |
| `123456789` | 4.468 / 4.016 / 4.355 s | **4.016 s / 4.355 s** | **0.2611 / 0.2408 M 区域/s** | 0 |

每区域墙钟 ≈ 4.83 s / 1,048,576 ≈ 4.6 µs（12 线程合计）。与 v0.1（中位 4.851 s / 4.372 s）基本同量级，
符合「核心未变」；无命中种子方差稍大（4.02–4.47 s，因同机并行构建/截图与缓存）。

### 15.2 线程一致性与扩展性

| 场景 | 1 线程 | 4 线程 | 12 线程 | 结论 |
|---|---:|---:|---:|---|
| 一致性：`[-20..19]^2`，阈值 320 | 0.063 s，33 命中 | 0.025 s，33 命中 | 0.021 s，33 命中 | 集合+顺序逐条一致，排序正确 |
| 扩展性：`[-200..199]`（160,000 区域），阈值 −40 | 4.255 s（≈0.038 M/s） | 1.287 s（≈0.124 M/s，3.31×） | 0.726 s（≈0.220 M/s，5.86×） | 同命中 `(15008, −55, −2784)`；4T 效率 ~83%，12T ~49%（6 物理核 SMT + 同机负载） |

### 15.3 极小任务延迟（v0.1 F2 修复验证）

| 1 区域（(29,−6)，单线程）×3 | 结果 |
|---|---|
| 耗时 | **0.003 / 0.002 / 0.002 s**（v0.1 实测 0.102–0.116 s） |
| 命中 | 1：`(15008, −55, −2784)` |

`runSearch` 已改为 `condition_variable::wait_for` + 最后 worker 退出 notify；保留 100 ms 进度节流。
`benchmark.ps1` 新增 1 区域 <0.5 s 断言；小区域真实计算量也已可观测（1/4/12 线程 0.066/0.020/0.018 s）。

## 16. i18n 外部化验证（中文源文案作 key，最终 468 条）

命令：`.\tests\test_i18n.ps1`（Windows PowerShell 5.1；最终 build 的 `.ts` 13:16:31 / `.qm` 13:17:04）。
结果：**I18N TESTS PASSED（25 checks）**（含 dist 的 3 个 `.qm` 与新鲜编译字节相同）。

1. **源码提取**：29 个 QML 文件、**532 处** `qsTranslate("WitchFinder", "...")` 全为 literal；C++
   **32 处** `I18n::t("...")` 全为 literal；无可变参数调用、无 `qsTr()`/`qsTrId()` 旁路；去重得
   **468 条**中文源文案。与 `scripts/i18n_extract.py` 的只读 `collect()` 结果 468 条完全一致；
   `scripts/i18n/translations.json` 468 条 en/zh_TW 均非空。
2. **`.ts`**：`zh_CN` / `zh_TW` / `en` 各 **468** 条、key 集合完全相同、单一 context `WitchFinder`、
   无重复/缺失/未使用；与源码集合 **零差异**（468 == 468）。`zh_CN` 译文与中文源 **逐条相同**
   （0 mismatch）。
3. **译文结构**：全部非空；源与译文的 `%1..%N` 占位符多重集一致、编号连续；无来自 QML 的占位符
   （QML 用字符串拼接）；C++ 10 条带占位符的 `I18n::t(...).arg(...)` 调用与占位符数完全匹配；
   `en` 译文不含任何 CJK 字符（0 条）；与中文源相同的：`zh_TW` 64 条（多为「版本」「Java」等
   简繁同形/技术词），`en` 仅 1 条（`GitHub-only`）。
4. **lrelease**：三个 `.ts` 均 exit 0；`en.qm` **77,407 B**、`zh_CN.qm` **52,595 B**、
   `zh_TW.qm` **52,649 B**；与 `build\bin\Release\i18n\*.qm` **字节相同**。
5. **外部 `.qm` 探针**：`tests/i18n_probe`（链接产品自己的 `src/ui/i18n.cpp`）从 cwd 的 `i18n/` 加载：
   `initialize()` 自动选 `zh_CN`；`zh_CN` / `zh_TW` / `en` 各 **468 keys、0 mismatch、0 empty**；
   切换后翻译正确；`load("xx_YY")` 返回 false 且保留原语言/译文；`I18N PROBE PASSED`。
6. **未内嵌**：扫描最终 GUI exe（UTF-8 与 UTF-16LE）：en / zh_TW 两条最长译文（长度 287 / 141）
   均不存在 → 译文仅来自外部 `.qm`。（QML 中文源文案/keys 编译进模块属预期。）
7. 与 v0.1 的 39 条英文 key 不同：v0.2 以中文源文案为 key；旧 `language.zh_CN` 等键随语言分段
   控件改用字面 `简体中文/繁體中文/English` 而移除，About 遗漏 key 补齐后最终 468 条。

## 17. QML UI 环境驱动 smoke 矩阵（无 CUA）

### 17.1 方法

CUA 在本应用审批超时，按 Lead 约定改用 `src/main.cpp` 的 QA 环境钩子驱动：
`WITCHFINDER_SEED / AUTOSTART / SHOT / SHOT_DELAY / PAGE / OVERLAY / DARK / LOCALE / MODE /
PLATFORM / ACTIVITY / ACTIVITY_TAB / CHECK_UPDATES / WIDTH / HEIGHT / LOCALE_AFTER /
LOCALE_AFTER_MS`（17 个钩子均在源码中核实）。`tests\test_ui_smoke.ps1` 对每个场景：
用 .NET `Process` 启动 `build-qa\app-snapshot\WitchFinder.exe`（最终 build 13:34:25 的副本；33 场景全量在 13:25:25 的 AMD 规避 build 上先跑完，随后 13:34:25 仅改 `Field.qml` Enter 行为并重打包），等待退出并
读取**真实 exit code**、stdout、stderr；检查截图 PNG 签名、字节数（≥20 KB）、尺寸（默认 1280×860，
最小 1000×650）与两两哈希不同；启动前快照 QSettings（`ui/theme`、`ui/language`、`preview/gpuEnabled`）
并在 finally 恢复；默认等待其它 `WitchFinder` 进程退出（`-AllowOtherGui` 可关闭）。**脚本不 OCR**：
文本/布局结论由 QA 逐张目检截图得出（见 §17.3）。

### 17.2 最终 33 场景全量结果（AMD 规避后 build 13:25:25，170.8 s，235 checks 全 PASS）

命令：`.\tests\test_ui_smoke.ps1`（无 filter；33 场景一次跑完，含 7 个 autostart 搜索场景；输出
`build-qa\ui-shots\ui-smoke-results.json`，日志 `build-qa\ui-smoke-ammfix.log`）。

| 分组 | 场景 | 结果 |
|---|---|---|
| 基础 | 01 initial（zh_CN/light）、17 dark、26 min-size 1000×650 | exit 0，图有效、stderr 空 |
| 搜索 | 02 running（约 40–95% 进度、取消按钮/CPU 100%）、03 done known、04 no-hit 123456789 | exit 0；03 截图见 `15008 / −55 / −2784`、`/tp`、1 条、用时 00:04；04 无命中空状态 |
| 输入/模式 | 05 invalid seed `abc`、06 Bedrock 预览、07 farm 规划预览 | exit 0；05 红色错误条且无结果；06/07 明确「尚未接入/规划中」且开始被阻止 |
| 页面 | 08 SeedsPage、09 SettingsPage | 均 exit 0；**09 在 AMD 规避后 build 上 exit 0（2.9 s、PNG 165,968 B）**；规避前 13:17:01 build 的退出崩溃见 §17.5 |
| Overlays | 10 help、11 about、12 update(idle)、13 gpu、14 more、15 lowY、16 validate | 全部 exit 0；面板正常显示；about/validate 宽度适配 |
| 语言 | 18 English done、19 zh_TW done | exit 0；English 结果页无截断；繁中结果页正常 |
| 活动栏 | 20 progress（完成搜索 + 日志）、21 feedback、22 log、23 terminal | 全部 exit 0；日志含 25/50/75% 与完成行；feedback/log 占位文案明确；terminal 显示欢迎+输入框 |
| 更新检查 | 24 update overlay + `WITCHFINDER_CHECK_UPDATES=1` | exit 0；真实请求 GitHub API（QA 另测 API 返回 404）→「GitHub 上暂无 Release / 仓库尚未发布 Release…」；stderr 空 |
| 运行时切换 | 27 zh_CN→en（初始）、28 zh_CN→en（搜索运行中） | exit 0，**整窗英文**（见 §17.4） |
| 额外最终检查 | 29 min-size-en-done、30 settings-en-min、31 about-en、32 validate-en-min、33 zh_TW 切换 | 全部 exit 0；英文窄屏/About/Validate/繁中切换见 §17.6 |

公共结果：**33/33 场景 exit 0、235 checks 全 PASS**；**33/33 截图有效**（29 张 1280×860 + 4 张
1000×650：26/29/30/32），大小 **144,471–334,106 B**；**33/33 场景 stderr 为空、stdout 为空**
（无 QML/binding 警告）；**33 张截图两两不同**（各 env hook 均真正改变画面）。7 个 autostart 场景
wall 4.3–10.8 s（搜索约 5 s + 启动/延时），其余 2.6–6.2 s。

> 历史对照：AMD 规避前的 13:17:01 build 上，28 场景首轮（13:18–13:21，200 checks）为 27/28 exit 0、
> 1 次 `smoke-09-settings-page` 退出 0xC0000005（截图有效、3 次单独重跑 exit 0）；13:12 的修复前
> 快照上 28/28 exit 0。详见 §17.5。
>
> 最终 build 增量复验：13:34:25 仅把 `Field.qml` 的 TextInput 由 `onEditingFinished` 改为
> `onAccepted`（Enter/Return only；i18n 468 条与核心均未变）。从 13:34:45 zip（运行时同最终版）独立解压后复跑 6 场景
> （03 known done、09 settings、18 English done、27 locale-switch-en、29 min-size-en-done、
> 30 settings-en-min）：**全部 exit 0、45 checks 全 PASS、43.1 s、stderr 空、PNG 有效**。13:40:02
> 最终 zip 仅同步定稿文档（exe/qm/qmldir 哈希同前），另解压复跑 `smoke-03-done-known` exit 0
> （10 checks 全 PASS；§18）。

### 17.3 截图目检结论（QA 实际查看）

- **初始/完成/无命中**：浅色紫主题、深紫侧栏（搜索工作台/种子列表/设置 + CPU 模式卡 + 帮助/GPU/关于/
  检查更新/主题/v0.2.0）；完成态显示 `15008`、`Y −55`、`−2,784`、距离 `15,264 格`、地图琥珀点 `#1`、
  `/tp 15008 -55 -2784` 与「复制 /tp」；无命中态「没有找到估算 Y ≤ −40 的候选」+ 原因/建议。
- **运行中**：进度条/百分比/已扫描/命中/取消按钮、地图扫描 40% 提示、CPU 100% 动态状态；取消流程由
  静态审阅确认（cancel→cancelling→cancelled；本次 env 矩阵未发取消点击）。
- **错误**：`abc` 显示红色错误条 + 字段红框 + 底部状态，结果 0、无旧数据（v0.1 F1 在本轮从空会话验证；
  v0.2 `QmlBridge::setSeed` 在 completed/cancelled/failed 后改种子会 `resetSession()`，代码审阅确认
  旧结果不会留在新种子下）。
- **占位功能**：Bedrock「基岩版搜索尚未接入」、farm「农场规划尚未接入」、SeedsPage 预览/导入禁用 +
  「批量筛选尚未接入」、Settings/About/More/LowY/Validate 明确「预览/规划中/未实测」，结果表「验证/
  农场」列显示「—」或「估算」，未出现伪造结果/假数据。
- **活动栏**：进度日志、反馈占位、日志未启用说明、终端欢迎 + 提示行；面板展开后结果/地图仍可见。
- **English 1280×860**：标题/侧栏/设置/地图/结果/状态全英文，无截断；结果页、About、Validate 正常。
- **zh_TW 1280×860**：整窗繁体（搜尋工作臺、種子清單、設定、開始搜尋、估算…），无溢出。
- **dark**：深紫背景、琥珀 Y/命中点可读；初始与完成态均正常。
- **最小 1000×650**：中文页正常（左栏内部滚动、开始按钮固定、地图/结果可用）；**English 1000×650
  完成态无控件丢失/布局破坏，但若干标签以省略号截断**（`Low-Y se...`、`Farm plan...`、
  `Bedrock E...`、`Platform, version and s...`、副标题、地图坐标胶囊）→ 见 §19 B2（cosmetic）。
- **About/Validate/Settings 英文窄屏**：布局正常、内容可读，无溢出。

### 17.4 运行时语言切换（修复前 bug ↔ 修复后）

- **修复前**（快照 exe 13:04:41，尚无 `QQmlEngine::retranslate`）：`WITCHFINDER_LOCALE_AFTER=en`
  后 `smoke-27` 目检为**中英混合**——侧栏/标题/卡片标签仍中文，结果空状态/底部状态/标题栏部分变英文。
  UI 代理独立发现、Lead 在 `src/main.cpp` 加 `localeChanged → QQmlEngine::retranslate` 后修复。
- **AMD 规避后 build**（exe 13:25:25；`retranslate` 修复自 13:12 起已包含）：`smoke-27`（初始页 zh_CN→en）目检**整窗英文**（侧栏、标题、
  卡片、地图空态、结果空态、状态/底栏/语言分段均英文）；`smoke-28`（搜索运行中 3000 ms 切 en）
  目检**整窗英文**，进度/取消/活动栏/地图状态文字全部切换；`smoke-33`（新增，切 zh_TW）整窗繁中。
  三场景 exit 0、stderr 空。13:34:45 zip 解压版（运行时同最终版）复跑 `smoke-27` 仍 exit 0、PNG 301,371 B
  （sha `55CACFCA76D8`）；静态检查确认 retranslate connect 存在于 `main.cpp`。

### 17.5 AMD 钩子退出崩溃：WER 证据、规避与最终复测（重点）

- **修复前现象（13:17:01 build）**：28 场景全量中 `smoke-09-settings-page`（zh_CN light、
  `WITCHFINDER_PAGE=2`、SHOT_DELAY=1800）在 15.6 s 后以 **exit `-1073741819` = `0xC0000005`** 退出；
  **截图已写出且有效**（165,912 B、1280×860、PNG 合法）、stderr 为空、无 QML 报错；其它 27 场景
  exit 0。该场景单独重跑 **3 次**全部 exit 0（165,860–166,044 B、2.9–3.0 s）；13:12 的 28 场景全量
  （修复前快照）也 28/28 exit 0。13:10 的 2 个 exit -1 是 Lead 临时清理脚本按 `*ui-run*` 误杀 QA
  副本（已改名 `build-qa\app-snapshot` 规避），与本次崩溃不同。
- **WER 证据（修复前共 3 次）**：13:06:12、13:09:08（Lead 的 `build\bin\Release\WitchFinder.exe`）
  与 13:18:55（QA 的 `build-qa\app-snapshot\WitchFinder.exe`）；Application 1000/1001 均显示故障模块
  **`amdihk64.dll_unloaded`**（AMD 驱动 store
  `...\DriverStore\FileRepository\u0206089.inf_amd64_...\B026794\amdihk64.dll`，版本 2.0.0.1788）、
  异常 `0xc0000005`、偏移 `0x6e9c`；发生在窗口内容已保存、`app.exec()` 返回后的进程退出卸载阶段。
  说明这是**跨构建、与 settings 页面无专属关系的第三方 AMD 驱动钩子崩溃**，不是 settings
  QML/桥接逻辑路径；Lead 运行中枚举模块确认 `amdihk64.dll` 确被加载。
- **规避（Lead，13:25:25 build）**：`src/main.cpp:109-123` 在 `const int rc = app.exec();` 之后
  （`aboutToQuit` 已 `bridge.shutdown()`，QSettings/截图已落盘），若
  `GetModuleHandleW(L"amdihk64.dll") != nullptr` 则 `std::fflush(nullptr)` +
  `TerminateProcess(GetCurrentProcess(), static_cast<UINT>(rc))`，跳过第三方 DLL detach 通知；
  未加载该钩子的系统走正常 `return rc`。这是**针对性规避，不是 AMD 驱动根因修复**。
- **复测**：Lead 报告模块枚举确认加载、30 次混合页面（含 1/3 暗色、1/4 settings）全部 exit 0、同一时段
  无新的 `WitchFinder + amdihk64` WER 事件。QA 最终复测：新 build（13:25:25，SHA-256 `8514393F…6B9B`）
  上 **33/33 场景 exit 0、235 checks 全 PASS**（`smoke-09` exit 0、2.9 s、PNG 165,968 B）；13:25:30
  之后 Application 日志中 WitchFinder 1000/1001 事件数为 **0**；13:32/13:34 zip 的独立解压版再跑
  known/settings/locale-switch 3 场景也 exit 0；13:34:45 zip 解压版复跑 6 场景（含
  `smoke-09-settings-page` exit 0、2.9 s、165,879 B）全部 exit 0，仍未出现新 WER 事件；13:40:02
  最终 zip 仅同步文档，另解压复跑 `smoke-03-done-known` exit 0（10 checks）。
- **残余风险**：规避只在检测到 `amdihk64.dll` 时跳过所有 DLL detach；若其它 AMD 版本/其它第三方
  注入钩子在不同模块崩溃、或进程在 `app.exec()` 内部崩溃，则不在规避范围；该做法跳过了正常 CRT
  detach（应用层清理已完成，未见数据丢失）。因此**不宣称 100% 稳定**；发布说明保留「AMD 驱动
  环境级残余风险，已针对性规避并复测正常；建议在真实发布环境再确认」。若用户报退出崩溃，优先怀疑
  AMD Radeon 驱动/叠加层并收集 dmp。

### 17.6 额外 5 个最终检查（英文窄屏、About/Validate、运行时切 zh_TW）

已并入最终 33 场景全量（§17.2）；此前在 13:17:01 构建上单独跑同样 5 场景为 38 checks 全 PASS
（24.7 s）。最终 build 上的数据如下：

| 场景 | 环境 | 结果 |
|---|---|---|
| 29 min-size-en-done | en、1000×650、已知种子 autostart | exit 0，PNG 210,243 B；见 §17.3/§19 B2（省略号截断） |
| 30 settings-en-min | en、1000×650、PAGE=2 | exit 0，PNG 144,471 B；布局正常，部分说明以省略号收尾 |
| 31 about-en | en、OVERLAY=about | exit 0，PNG 237,058 B；About 宽度/文案正常 |
| 32 validate-en-min | en、1000×650、OVERLAY=validate | exit 0，PNG 149,602 B；面板完整可读 |
| 33 locale-switch-zh-tw | 初始 zh_CN，2000 ms 切 zh_TW | exit 0，PNG 319,834 B；整窗繁中 |

### 17.7 UI↔桥接静态审阅（`tests\test_ui_static.ps1`，45 checks 全 PASS）

- QML 中 57 个不同 `backend.<name>` 全部存在于 `QmlBridge`（47 个 Q_PROPERTY / 14 个 Q_INVOKABLE /
  15 个 signal）；3 个 `Connections { target: backend }` 中 5 个 `onXxx` handler 均对应存在 signal。
  运行 smoke 也 0 条 QML 警告。未发现悬空属性/方法/信号。
- **网络仅 GitHub**：`qml_bridge.cpp` 中只有两个固定 URL（`api.github.com/repos/PillerBean/WitchFinder/
  releases/latest` 与 `github.com/PillerBean/WitchFinder/releases`）；QML 无 `XMLHttpRequest`/`fetch`/
  `WebSocket`；`openUrl` 仅允许 http/https；QML 中 `checkForUpdates` 仅 1 处、位于 UpdateOverlay 的
  显式主按钮 `onPrimaryClicked`；`main.cpp` 仅在 QA env 下调用。**启动不联网**（smoke 中未带
  CHECK_UPDATES 的场景无网络请求；带 env 的 24 在 404 后显示 noRelease）。HTTP 404 → `noRelease` 文案
  与截图一致（`GitHub 上暂无 Release / 仓库尚未发布 Release，暂时没有可下载的新版本。`）。
- **占位透明、不伪造结果**：QML 中 preview/planned/not-wired 标记 117 处；SeedsPage 不读
  `backend.hits`、不调用 `backend.start()`，仅显示预览态；More/Validate/About/Settings 均有规划/
  预览说明；结果表「验证/农场」列显示 `—`/「估算」/「未接入」。`QmlBridge` 只有 1 处
  `hits_.append`（`pollJob` 中由 `SearchOutcome.hits` 转换）；无硬编码 `15008` 结果/`ListElement`
  假数据；SearchPage 结果模型 = `backend.hits`（仅 Java 且低 Y 模式下显示）。
- **COPY `/tp`**：`tpOf(hit)` 优先用 bridge 的 `hit.tp`（由 `tpCommand(h)` 构造）→ `copyHit()` →
  `backend.copyText(tp)` → `QGuiApplication::clipboard()->setText(text)`；整行点击与「复制 /tp」
  按钮都调用 `copyHit`；QML 无写死命令。**未在 OS 剪贴板层面自动断言**（需 CUA/输入；静态路径完整）。
- **README 交互声明静态核对**：① 点击行 /「复制 /tp」按钮 → `activateHit`/copy chip → `copyHit` →
  `backend.copyText` 已在源码对应（`SearchPage.qml:49-59, 1443-1458`；`qml_bridge.cpp:520-522`）；② 地图：
  `MapPanel.qml` 有 `onWheel → zoomBy`、`onPressed/onPositionChanged/onReleased`（>4px 为拖拽，
  放大后 `panByPixels`；未拖拽时 `hitIndexAt → hitClicked`）、放大/缩小按钮、`fit`/`resetView`、
  `focusHits`；`SearchPage.qml:1134` `onHitClicked → selectFromMap`（只选中不复制）；③ 重置设置：
  `SettingsPage.qml:25-30 resetDefaults() → backend.resetPreferences()`；④ 快捷键 `Ctrl+\``、`F11`、
  `F1` 于 `Main.qml:541-551`；⑤「清空结果」`clearResults()`（运行中由 bridge 拒绝）与终端 `clear`。
  **验收后已修（Lead，13:34:25 build）**：QA 静态发现原 `Field.qml` 的 TextInput 使用
  `onEditingFinished`（Qt 在**失焦时也触发**）→ `SearchPage.qml:430` 会在有效种子失焦时自动开始
  搜索，而 README/USAGE 只写「按 Enter 开始」。Lead 已把 `Field.qml:76` 改为
  **`onAccepted: root.editingFinished()`**（仅 Enter/Return；失焦不再触发），SearchPage 的 Field
  信号仍接 `backend.start()`；i18n 468 条不变，README 现准确。静态脚本新增 3 项断言（Field 用
  `onAccepted`、不再用 TextInput `onEditingFinished`、SearchPage 仍接信号）→ **45 checks 全 PASS**。
- **命令终端**：`runCommand` 实现 `help/status/version/seed/start/cancel/clear/theme/language` 9 条
  命令；`clear` 同时清结果与终端；`help` 文案说明预览。**仅静态审阅 + 终端初始界面截图**；未逐条
  键入执行（无 CUA）。静态发现 1 处小语义瑕疵见 §19 B4。
- 17 个 `WITCHFINDER_*` env hook 全部存在于 `main.cpp`；`retranslate` 连接已核实；版本
  `kAppVersion=0.2.0`、CMake `WitchFinder 0.2.0`、`WITCHFINDER_BUILD_*` 选项正确。

## 18. 打包验证（dist / zip）

最终打包由 Lead 于 **13:40:02** 完成（旧 `dist\LowYWitchHutFinder*` 已删除；本报告 §18 校验基于该最终 zip：
13:34:25 最终 build，含 AMD 规避 + `Field.qml` 仅 Enter 修复；13:40:02 仅同步定稿文档，exe/qm/qmldir 未变）：

| 检查 | 实测结果 |
|---|---|
| 最终 zip | `dist\WitchFinder-v0.2.0-win64.zip`：**36,470,090 B**，SHA-256 **`211F52323CA7F534F1D4C2290570846F0F4C1C50A8799BAF8FF2E83BCEBCA507`**（13:40:02 定稿文档重打包，与 Lead 最终值一致） |
| exe | `dist\WitchFinder\WitchFinder.exe` 3,665,920 B；SHA-256 **`44A62927CA867B1704BB7CF50BFE6526687FCAA61D426574E19287FC2B88F334`**，与 `build\bin\Release\WitchFinder.exe` 相同（含 AMD 规避 + Field Enter-only） |
| 内容 | **1,424 文件 ≈92 MB**：exe；`WitchFinder\qmldir` + `src`（qml）副本；`i18n\en.qm` 77,407 B / `zh_CN.qm` 52,595 B / `zh_TW.qm` 52,649 B（均与新鲜 lrelease **字节相同**）；Qt6Quick / Qt6Qml / Qt6QuickControls2 / Qt6Network / Qt6Svg / Qt6Gui 等 DLL；`qml\QtQuick`、`qml\QtQml`、`qml\QML` 模块；`platforms\qwindows.dll`、imageformats/iconengines/networkinformation 等插件；VC runtime（msvcp140/vcruntime140/concrt140 等）；README、CHANGELOG、LICENSE、THIRD_PARTY_NOTICES、docs\USAGE.md、licenses（cubiomes-MIT / Qt-LGPLv3 / GPLv3） |
| 文档一致 | README **38,216 B**、CHANGELOG **13,855 B**、THIRD_PARTY_NOTICES 2,324 B、LICENSE 4,676 B、docs/USAGE.md **50,825 B**，与仓库根目录文件 **SHA-256 相同** |
| 最终 zip 独立解压复测 | 13:40:02 最终 zip 解压到 `build-qa\dist-final3-unzip`（**1,424 files**）：exe SHA-256 = `44A62927…F334`；与 13:34:45 前一 zip 文件列表相同（1424→1424，0 增删），逐文件哈希仅 `README.md`、`CHANGELOG.md`、`docs/USAGE.md` 改变；exe、`WitchFinder\qmldir`、三 `.qm`、Qt/VC 运行库均未变；三 `.qm` 与新鲜编译字节相同、与 dist/build 一致。从该解压目录（非仓库 build）复跑 `smoke-03-done-known`（已知种子 autostart）：**exit 0、10.7 s、PNG 322,021 B、stderr 空 → 10 checks 全 PASS**（`build-qa\dist-final3-shots\` / `final3-zip-smoke.json`） |
| 最终 zip 独立解压复测（13:34:45 运行时同版） | 解压到 `build-qa\dist-final2-unzip`（**1,424 files**）；exe SHA-256 = `44A62927…F334`（与最终 zip 相同）、三 `.qm` 与新鲜编译字节相同。从解压目录运行 env smoke **6 场景**：`smoke-03-done-known` exit 0、10.9 s、PNG 322,028 B；`smoke-09-settings-page` exit 0、2.9 s、165,879 B；`smoke-18-english-done` exit 0、10.6 s、309,147 B；`smoke-27-locale-switch-en` exit 0、5.3 s、301,371 B；`smoke-29-min-size-en-done` exit 0、10.4 s、210,325 B；`smoke-30-settings-en-min` exit 0、2.6 s、144,521 B → **45 checks 全 PASS**（43.1 s，stderr 全空；`build-qa\dist-final2-shots\` / `final2-zip-smoke.json`）。最终 zip 仅同步文档，exe/qm/qmldir 哈希与此版相同 |
| 版本历史（均独立解压验证） | 13:27 的 `36,466,245 B` / `C1F3F1A7…4E9C`（exe `8514393F…6B9B`）：解压到 `build-qa\dist-unzip` 跑 **12 场景 / 88 checks 全 PASS**（84.5 s：initial、known done、no-hit、invalid、settings、English done、terminal、update-check noRelease、dark done、locale switch en、min-size-en done、settings-en-min）；13:32 的 `36,468,935 B` / `E4292919…F67F`（exe 同上）：解压到 `build-qa\dist-final-unzip` 跑 3 场景（known/settings/locale-switch）24 checks 全 PASS；13:34:45 的 `36,469,068 B` / `D898351D…3A95`（exe `44A62927…F334`，含 Field 修复）：解压到 `build-qa\dist-final2-unzip` 跑 6 场景 45 checks 全 PASS；13:40:02 的 `36,470,090 B` / `211F5232…A507`（同一 exe，仅定稿文档）：解压到 `build-qa\dist-final3-unzip` 跑 known-done 10 checks 全 PASS。核心/i18n/运行时自 13:34:25 起未变 |
| 独立目录/中文路径 | Lead 已将 zip 解压到 `D:\DeepSeek harness\_wf_dist_verify\WitchFinder 测试`（中文+空格）、工作目录设为 `C:\Windows\Temp`，env 已知种子 + autostart + shot：exit 0、13.5 s、PNG 321,917 B、stderr 空、搜索完成（`build\final-shots-v2\dist-extract-result.png`，为 AMD 规避后构建）；QA 的独立解压目录为 `build-qa\dist-final2-unzip` |

未做：干净虚拟机 / 无 VC 运行库机器、代码签名、安装器、其它 OS；zip 内容与独立解压启动已验证。

## 19. 发现的问题与风险（v0.2）

> 无应用逻辑级阻断缺陷。以下按实际证据记录残余风险/低优先级观察；QA 未改源码。

- **B1（已针对性规避，环境级残余）AMD Radeon Settings 钩子 `amdihk64.dll` 退出期崩溃**：修复前
  WER 共 3 次（13:06:12、13:09:08 于 Lead build；13:18:55 于 QA 的 13:17:01 build），异常
  `0xc0000005`/`amdihk64.dll_unloaded`/偏移 `0x6e9c`；同一场景重跑 3/3 正常、非 settings 专属。
  Lead 13:25:25 build 在 `main.cpp` 加规避：`app.exec()` 返回后若 `GetModuleHandleW(L"amdihk64.dll")`
  非空则 `fflush + TerminateProcess(rc)`；Lead 30 次混合页面全部 exit 0、无新 WER；QA 最终
  **33/33 场景 exit 0**、无新 WER；13:34:45 zip 解压版复跑 6 场景也全部 exit 0，13:40:02 最终 zip
  （同一 exe）复跑 known-done 1 场景 exit 0。**非根因修复**：第三方 AMD 驱动风险仍在，若其它钩子/
  其它版本或 exec 内崩溃不在规避范围；发布说明不写「100% 稳定」，详见 §17.5。
- **B2（低，cosmetic）English 1000×650 最小窗口多处省略号截断**：`Low-Y se...`、`Farm plan...`、
  `Bedrock E...`、`Platform, version and s...`、副标题、地图坐标胶囊在 1000×650 英文完成态被
  elide；控件均在、无重叠/越界/丢失，1280×860 英文无截断，中文/繁中 1000×650 正常。建议后续为
  最小宽度增加缩写/换行/隐藏次要标签；不阻断发布。
- **B3（低，网络健壮性）更新检查无显式超时**：`checkForUpdates()` 使用
  `QNetworkAccessManager::get`，未设 transfer timeout；若 DNS/TLS 挂起，`updateState` 可能长期停在
  `checking`，`updateInFlight_` 阻止再次点击。本次 404 快速返回（截图 noRelease）；网络失败/超时
  路径未在 GUI 实测。建议加 `QNetworkRequest::setTransferTimeout` 与重试/取消。
- **B4（低，终端边界）`runCommand("seed <值>")` 在搜索运行中调用时**：`setSeed()` 因运行中直接
  return（种子不变），但 `runCommand` 仍返回「世界种子已设为 <当前旧种子>。」——提示略误导；
  运行中其他命令有明确拒绝（start/clear/cancel 等）。非关键，建议返回「搜索中不能修改种子」。
- **B8（已修）种子输入框失焦误触发搜索**：QA 静态发现 `Field.qml` 的 TextInput 用
  `onEditingFinished`（失焦也触发）→ `SearchPage.qml:430` 会在有效种子失焦时 `backend.start()`；
  Lead 在验收后 13:34:25 build 改为 **`onAccepted: root.editingFinished()`**（仅 Enter/Return；
  失焦不再触发），i18n 468 条未变；QA 静态脚本新增 3 项断言（45 checks 全 PASS），13:34:45 zip
  解压版复跑 6 场景 exit 0，13:40:02 最终 zip 仅文档并复跑 known-done exit 0。README「输入框内按 Enter
  开始」现准确。详见 §17.7。
- **B5（低，元数据）exe 无 Windows 版本资源**：`resources/app.rc` 只有图标，`WitchFinder.exe` 的
  FileVersion/ProductVersion 为空（WER 显示 0.0.0.0）；应用内标题/Qt.application.version 为 0.2.0，
  设置/关于正确。可选：在 `.rc` 加 VERSIONINFO，便于文件属性/安装器/WER 识别。
- **B6（覆盖缺口）未做 CUA/真实点击**：env 钩子不能覆盖点击/输入/悬停/拖拽/滚动/剪贴板读取/终端
  命令输入/语言下拉真实点击/关闭按钮；这些靠静态审阅与截图，未做输入级回归。
- **B7（继承/已修核对）**：v0.1 的 F1 非法种子旧结果 → v0.2 `QmlBridge::setSeed` 在完成/停止/失败态
  改种子时 `resetSession()`，QML 空状态/错误验证（smoke-05 从空会话验证；旧结果场景由代码审阅）；
  F2 100 ms tick → 已修并实测 0.002–0.003 s；F3 异常安全 → 已加固（未做故障注入）；F4
  `regionCount`/`threads<0` → 已修且 v0.2 增加断言；F5 i18n 失败 → QmlBridge `setLocale` 失败时
  `emit localeChanged()` 让 QML 回读旧 locale 并显示错误（未做缺 `.qm` 的 GUI 故障注入）；v0.1 F6
  （`activeConfig_.lowYThreshold != 0` 回退）在新 QmlBridge 已不适用；PS7 未实测仍适用。

## 20. 未覆盖 / 限制（v0.2）

- **精度不变**：仍无官方 26.3 oracle、无真实游戏生成对拍、无旧 CLI 对拍；11 个公开点只是参考；
  不含 carver/含水层/真实结构 piece；不保证候选进游戏一定生成。v0.1 的精度/对拍限制全部继续适用。
- **UI 验证方式**：CUA 审批超时；使用 env 驱动 + 截图/退出码/stderr/静态审阅，**未做真实鼠标键盘
  交互**（点击复制、逐条终端命令、切页/关闭下拉/关闭窗口、拖拽缩放、悬停 tooltip、键盘快捷键）。
  `WITCHFINDER_*` 是 QA 专用钩子，非用户功能。
- **更新检查**：只实测了「GitHub API 404 → noRelease」路径（当前仓库未发布 Release）；未实测
  available/upToDate/error/DNS 超时等路径，未实际打开 GitHub 页面。
- **语言/排版**：逐张目检了 28+5 场景，但英文/繁中译文语义与术语一致性只做结构/占位符/无 CJK 检查，
  未做母语审校；英文 1000×650 的省略号见 B2；未测 4K/高 DPI/系统缩放/其它字体。
- **性能**：基准在同机并行构建/截图环境下完成、未绑核；只测默认范围 12 线程 ×3、−200…199 的
  1/4/12 缩放与 1 区域；未测默认范围 1/4 线程、更多种子、长时稳定性/内存；GPU 仅 UI 预览，搜索
  始终 CPU（`searchUsesGpu()` 恒 false）。
- **崩溃**：修复前 3 次 AMD 钩子退出期 WER 崩溃（§17.5），Lead 已作针对性规避；规避后 QA 33/33
  场景 exit 0、无新 WER，13:34:45 zip 解压版 6 场景（含 settings）exit 0，13:40:02 最终 zip
  （同一 exe，仅文档）解压后 known-done exit 0；未做重复 100 次启停压力、未采集完整 dump、未在
  无 AMD 驱动/其它 AMD 版本/其它 GPU 机器验证。
- **i18n**：lrelease 无 warning 输出检查仅看 exit code/输出中 Warning；未验证 `.qm` 损坏/缺失时
  的 QML 实际显示（仅 loader 单元行为）；未验证系统语言自动选择（本机 zh_CN，probe 的 initialize
  选中 zh_CN；`WITCHFINDER_LOCALE` 显式覆盖已测）。
- **打包**：见 §18；未在干净虚拟机/无 VC 运行库机器上验证；未代码签名（项目现状）。
- **PS7 / 非 MSVC / 其它 OS**：未安装 pwsh，脚本仅在 Windows PowerShell 5.1 实测。

## 21. v0.2 复现命令（Windows PowerShell 5.1）

```powershell
$cmake = 'D:\Visual Studio\Visual Studio\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\cmake.exe'
$ctest = 'D:\Visual Studio\Visual Studio\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin\ctest.exe'

# 1) 独立核心构建 + 测试 + CTest
& $cmake -S . -B build-qa -G "Visual Studio 18 2026" -A x64 `
    -DCMAKE_BUILD_TYPE=Release -DWITCHFINDER_BUILD_GUI=OFF -DWITCHFINDER_BUILD_TESTS=ON
& $cmake --build build-qa --config Release --target witchfinder_tests --parallel
.\build-qa\bin\Release\witchfinder_tests.exe
& $ctest --test-dir build-qa -C Release --output-on-failure

# 2) i18n（468 条中文源 key；含 lrelease + 独立 Qt probe + build/dist qm 对照）
.\tests\test_i18n.ps1

# 3) 核心基准（完整约 35 s）
.\benchmarks\benchmark.ps1 -JsonPath .\build-qa\benchmark-results-v02.json

# 4) UI 静态 + env smoke：先把 Lead 的 build\bin\Release 复制到 build-qa\app-snapshot
robocopy .\build\bin\Release .\build-qa\app-snapshot /MIR /NFL /NDL /NJH /NJS /NP
.\tests\test_ui_static.ps1
.\tests\test_ui_smoke.ps1                                 # 33 场景全量（约 3 min）
.\tests\test_ui_smoke.ps1 -Filter 'smoke-(29|30|31|32|33)' -AllowOtherGui   # 额外窄屏/切换
# 独立 dist 解压版： -AppDir <解压目录>\WitchFinder -OutDir .\build-qa\dist-shots
```

## 22. 发布建议（v0.2.0）

- **建议发布**：v0.2.0 的改名、QML 紫色界面、三语（468 条中文源 key）、真实单种子搜索/取消/结果/
  地图/复制 `/tp`、占位功能标注、更新检查（GitHub-only/noRelease）、外部 i18n 与默认配置在本次
  QA 覆盖范围内通过；核心精度与 v0.1 一致（仍是近似）。
- **发布前应保留的如实说明**：近似 Y 不是官方精确结构高度、不保证游戏内真实生成、未做官方 oracle；
  基岩版/批量/农场规划/真实生成验证/更多版本预设/GPU 加速为占位预览；更新检查仅用户点击时访问
  GitHub Releases；PS7 未实测。
- **残余风险须写入发布说明/issue**：B1 AMD 驱动退出期偶发崩溃（已针对性规避；修复前 3 次 WER；
  规避后 QA 33/33 与 Lead 30 次复测 exit 0、无新 WER；第三方驱动残余风险仍在、非根因修复）、
  B2 English 1000×650 省略号截断（cosmetic）、B3 update 无显式超时；
  B4/B5 小清理；以及 §20 未覆盖项。不建议写「全 UI / 所有机器 100% 稳定」。
- **后续优先**：官方 26.3 精度里程碑（oracle/真实生成）仍不在 v0.2；工程上可优先做真实鼠标键盘
  交互回归、AMD 驱动崩溃跟踪、更新检查超时、最小窗口英文排版。

---

*第二部分所有数字来自 2026-12-17 本机实测；原始数据：`build-qa\qa-v02-final-run{1,2}.txt`、
`build-qa\benchmark-results-v02.json`、`build-qa\i18n-test-final.log`、`build-qa\ui-shots\`
（`ui-smoke-results.json`、`ui-smoke-final-extra.json`、`retry-09-*.json`、截图/err 日志）与
`build-qa\dist-*`（解压/验证）——均为本地构建产物，不入库。*
