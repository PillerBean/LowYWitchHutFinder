# v0.1 QA 与实测报告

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
| 核心自动化测试 `lywh_tests` | **通过**：394 项断言，退出码 0，两次完整重跑均 ~3.4 s（见 §3.1） |
| CTest `lywh_core_tests` | **通过**：1/1，3.39 s（见 §3.2） |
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
    -DCMAKE_BUILD_TYPE=Release -DLYWH_BUILD_GUI=OFF -DLYWH_BUILD_TESTS=ON
& $cmake --build build-qa --config Release --target lywh_tests --parallel
```

- 配置、编译、链接均成功（exit 0）。产物：`build-qa\bin\Release\lywh_tests.exe`。
- **构建警告**：`lywh_core` 以 `/W4` 编译 `cubiomes_adapter.cpp` 时，随 vendored 头文件
  `cubiomes_port/generator.h`（L25/31/35）与 `terrainnoise.h`（L40/48）产生 C4201「无名称的
  结构/联合」警告；属非标准扩展提示，无 error。`lysh_cubiomes_port` 自身为 `/W0`。可选清理：
  把这些 vendored 头当作 external/system include，或接受现状。
- `build-qa` 仅构建 core/app/tests（`LYWH_BUILD_GUI=OFF`）；GUI 与打包由 Lead 在 `build` 完成。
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

1. **核心回归**：`build-qa\bin\Release\lywh_tests.exe` 两次完整运行；`ctest --test-dir build-qa -C Release`。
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

### 3.1 `lywh_tests`（394 项断言全部通过）

```powershell
.\build-qa\bin\Release\lywh_tests.exe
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
# 1/1 Test #1: lywh_core_tests .................. Passed  3.39 sec
# 100% tests passed, 0 tests failed out of 1
```

### 3.3 重跑一致性

- 连续两次运行 `lywh_tests`：均 exit 0、394 checks、wall 3.4 s。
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
   （`context name="Lywh"`）。无重复 key。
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
6. **与真实构建/打包产物对照**：`build\bin\Release\i18n\*.qm` 与 `dist\LowYWitchHutFinder\i18n\*.qm`
   三份均与本次新鲜 `lrelease` 输出**字节相同**（前述哈希/大小一致）。说明构建与打包拷贝的正是
   当前 `.ts` 的外部资源。
7. **译文未内嵌**：扫描 `build\bin\Release\LowYWitchHutFinder.exe`，英文与中文的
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
  已要求保留 `i18n/` 目录。当前 `dist\LowYWitchHutFinder\i18n` 存在且完好（§5.6）。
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
    -DCMAKE_BUILD_TYPE=Release -DLYWH_BUILD_GUI=OFF -DLYWH_BUILD_TESTS=ON
& $cmake --build build-qa --config Release --target lywh_tests --parallel

# 2) 核心回归（约 3.4 s）+ CTest
.\build-qa\bin\Release\lywh_tests.exe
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
.\build-qa\bin\Release\lywh_tests.exe --benchmark --radius 512 --threads 12 --threshold -40 --repeat 3 --dump
.\build-qa\bin\Release\lywh_tests.exe --benchmark --seed 123456789 --radius 512 --threads 12 --threshold -40 --repeat 3 --dump
.\build-qa\bin\Release\lywh_tests.exe --benchmark --radius 20 --threads 1 --threshold 320 --dump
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
