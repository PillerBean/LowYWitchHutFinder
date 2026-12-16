# 架构与目录约定

> 适用版本：**v0.1.0**（`feat/v0.1-minimal`，2026-12-16）。本文件描述当前实际实现，与 [requirements.md](requirements.md)、[verification.md](verification.md) 配套。设计决策记录见 [docs/adr/](adr/)。

## 1. 产品边界

v0.1 是最小闭环：**输入种子 → 开始搜索 → 按估算 Y 升序得到候选**。固定为 Minecraft Java **26.3**、**普通世界**、区域 X/Z **−512 ～ 511**、估算 Y **≤ −40**；界面只暴露「种子」与开始 / 停止 / 语言切换。v0.1 是 **cubiomes 等效算法的独立近似移植**，不是精确逆向后端，也不保证游戏内真实生成。长线优先级为兼容性 > 正确性 > 可复现性 > 性能 > 功能广度。

## 2. 分层与依赖方向

```text
src/ui     Qt 6 Widgets：MainWindow（种子、按钮、进度、结果表）、I18n（外部 .qm 加载/切换）
   │       只包含 app/search_job.h 与 core/model/types.h 的公开值类型
   ▼
src/app    SearchJob：后台线程任务 + 线程安全进度/结果（无 Qt）
   │
   ▼
src/core   C++20：WorldGenAdapter / CubiomesWorldGen、SearchEngine、模型（无 Qt）
   │
   ▼
src/core/worldgen/cubiomes_port   C11：独立编译的 cubiomes 算法子集（MIT，保留版权）
```

强制规则：

- `src/core/**`、`src/app/**` 不 `#include <Q...>`、不使用 Qt 类型或宏（已由源码审阅与测试确认；CMake 中这两个库不链接 Qt）。
- `src/ui/**` 不包含 `core/worldgen/**` 或 `core/search/**` 的内部头文件；只通过 `app/search_job.h`（它包含 `core/model/types.h` 的值类型）使用功能。
- 错误在 `core` 中用 `SearchError` 枚举表达；`ui` 负责把错误映射到外部翻译 key，核心不返回界面句子。
- 所有用户可见界面文本以翻译 key 引用，来自外部 `.qm`；不硬编码在 UI、也不嵌入可执行文件。
- `reference/cubiomes/` 是固定 commit 的只读 submodule，**不参与构建**；实际编译的是 `src/core/worldgen/cubiomes_port/`。

## 3. 文件树

```text
CMakeLists.txt
README.md / CHANGELOG.md / LICENSE / THIRD_PARTY_NOTICES.md
scripts/
  build.ps1                       # 探测 CMake / VS / Qt；配置、构建、运行 lywh_tests
  package.ps1                     # windeployqt + i18n + VC 运行库 + 许可/文档 → dist/ + zip
  github-actions-ci.yml.example   # 已准备、尚未启用（推送 token 缺 workflow scope）
i18n/
  zh_CN.ts / zh_TW.ts / en.ts     # 外部翻译源（Qt Linguist 格式，Lywh context）
licenses/
  cubiomes-MIT.txt / Qt-LGPLv3.txt / GPLv3.txt
resources/
  app.ico / app.png / app.rc      # 图标（多尺寸 ico 作为 Windows 资源）
  styles.qss / resources.qrc      # 运行时样式表与应用图标（qrc）
reference/cubiomes/               # 只读 submodule：xpple/cubiomes @ d7321b4…，不构建
src/
  main.cpp                        # QApplication、Fusion、深色 palette、字体、QSS、I18n 初始化
  ui/
    main_window.h/.cpp            # 唯一窗口、状态机、结果表、语言切换
    i18n.h/.cpp                   # 外部 .qm 查找/加载/回退、按 key 翻译
  app/
    search_job.h/.cpp             # SearchJob（后台线程、进度快照、取消、结果移交）
  core/
    model/types.h/.cpp            # 配置/命中/进度/结果/错误、种子解析、校验
    search/search_engine.h/.cpp   # runSearch：区域枚举、线程、进度、取消、排序
    worldgen/
      world_gen_adapter.h         # 抽象接口 WorldGenAdapter
      cubiomes_adapter.h/.cpp     # CubiomesWorldGen：位置、群系门、朝向、估算 Y
      cubiomes_port/              # cubiomes 算法子集（C11）+ tables/ + PORT_NOTES.md + LICENSE
tests/
  test_core.cpp                   # lywh_tests（无 Qt）：回归 + --benchmark 入口
  test_i18n.ps1 / i18n_probe/     # QA：.ts key 覆盖、lrelease、外部 .qm 与加载器探针
benchmarks/
  benchmark.ps1                   # QA：可复现基准（默认/无命中/线程一致性/扩展性）
docs/
  requirements.md / architecture.md / verification.md / USAGE.md / qa-report.md
  adr/0001…0003.md
  images/screenshot-*.png
```

## 4. 构建目标（CMake）

| 目标 | 类型 | 说明 |
|---|---|---|
| `lysh_cubiomes_port` | 静态库（C11） | cubiomes 移植子集：biomes / biomenoise / generator / layers / noise / terrainnoise / sin / xrms；不编译 `reference/cubiomes` |
| `lywh_core` | 静态库（C++20） | `types.cpp`、`cubiomes_adapter.cpp`、`search_engine.cpp`；链接 `lysh_cubiomes_port` 与 `Threads::Threads` |
| `lywh_app` | 静态库（C++20） | `search_job.cpp`；链接 `lywh_core` |
| `lywh_tests` | 控制台 exe | `tests/test_core.cpp`；`add_test(NAME lywh_core_tests)` |
| `LowYWitchHutFinder` | WIN32 GUI exe | `src/main.cpp` + `src/ui/*`；链接 `lywh_app` 与 `Qt6::Widgets`；AUTOMOC/AUTORCC；打包图标与 qrc |
| `lywh_i18n` | 自定义目标 | `lrelease` 把 `i18n/*.ts` 编成 `build/i18n/*.qm`；GUI 的后置步骤复制到 exe 旁 `i18n/` |

- CMake ≥ 3.21；`CMAKE_C_STANDARD 11`、`CMAKE_CXX_STANDARD 20`、`CXX_EXTENSIONS OFF`；`project(... VERSION 0.1.0)`。
- 选项：`LYWH_BUILD_GUI`（默认 ON）、`LYWH_BUILD_TESTS`（默认 ON）。
- 编译设置：cubiomes 移植 `MSVC /W0 /fp:precise /source-charset:utf-8`（非 MSVC：`-O2 -ffp-contract=off -w`）；`lywh_core`/`lywh_app` `MSVC /W4 /utf-8 /fp:precise`（非 MSVC：`-Wall -Wextra -O2`）；GUI 使用 `/utf-8`。**不启用 `/fp:fast` 或任何允许 FP 重结合的选项**——浮点一致性是复现性的前提。
- GUI 需要 `Qt6 6.7+` 的 `Widgets` 与 `LinguistTools`（验证环境：Qt 6.11.2 `msvc2022_64`，Visual Studio 18 2026 / VS 18.10.1 / cl 19.51.36257，CMake 4.3.1）。`reference/cubiomes` 未纳入任何 target。
- `scripts/build.ps1` 负责探测工具链并运行 `lywh_tests.exe`；`scripts/package.ps1` 用 `windeployqt` 生成 `dist/LowYWitchHutFinder/` 与 `dist/LowYWitchHutFinder-v0.1.0-win64.zip`，并复制外部 `i18n/*.qm`、VC 运行库、许可和文档。
- **CI 尚未启用**：`.github/workflows/ci.yml` 因推送 token 缺少 `workflow` scope 未推送，可用配置保存在 `scripts/github-actions-ci.yml.example`（`windows-latest`、`-DLYWH_BUILD_GUI=OFF -DLYWH_BUILD_TESTS=ON`、CTest）。当前验证以本地构建与测试为准。

## 5. WorldGenAdapter 与 v0.1 算法

### 5.1 接口

`src/core/worldgen/world_gen_adapter.h` 只暴露玩法相关结果，不暴露 cubiomes 类型：

```cpp
struct StructurePosition { int x = 0; int z = 0; };

class WorldGenAdapter {
public:
    virtual ~WorldGenAdapter() = default;
    // 结构区域 (regionX, regionZ) 内候选小屋原点的方块坐标
    virtual StructurePosition structurePosition(int regionX, int regionZ) const = 0;
    // 群系门：候选是否位于沼泽（26.3 普通世界，chunk 中心采样）
    virtual bool isViableSwampHut(int x, int z) const = 0;
    // v0.1 近似低 Y：按实际朝向 footprint 的平均地表高度（向零取整）
    virtual int estimateFrameY(int x, int z) const = 0;
};

std::unique_ptr<WorldGenAdapter> makeCubiomesWorldGen(std::int64_t seed);
```

`CubiomesWorldGen` 的构造以 seed 初始化 `Generator`（群系）与 `TerrainNoise`（地形），
`MC_26_3`、`DIM_OVERWORLD`、flags = 0（普通世界）。搜索时**每个工作线程各自构造并独占一个
adapter 实例**，不跨线程共享世界生成状态；`WorldGenAdapter` 的边界保证后续准确性里程碑可以
替换实现而不改 UI / app / 搜索逻辑。

### 5.2 候选位置（结构区域 → 方块原点）

cubiomes 的 `Swamp_Hut` 配置（1.13+ 至 26.3）为 **salt 14357620、spacing 32、separation 24**；
`cubiomes_adapter.cpp` 独立移植 `getFeatureChunkInRegion` / `getFeaturePos` 的算法（不调用
`reference/cubiomes` 源码）：

```text
s = uint64(seed) + regX*341873128712 + regZ*132897987541 + 14357620
s = (s ^ 0x5deece66d); s = (s * 0x5deece66d + 0xb) & ((1<<48)-1)
offsetX = (s >> 17) % 24;  s = LCG(s);  offsetZ = (s >> 17) % 24
chunkX = regX*32 + offsetX;  chunkZ = regZ*32 + offsetZ
x = int32(chunkX << 4);      z = int32(chunkZ << 4)
```

区域 `(rx, rz)` 对应唯一一个候选原点；v0.1 的搜索范围即区域 `rx, rz ∈ [−512, 511]`。

### 5.3 群系门

对候选原点所在 chunk（`chunkX = floorDiv(x, 16)`、`chunkZ = floorDiv(z, 16)`）取中心 quart 坐标
`(chunkX*4+2, 79, chunkZ*4+2)`（`79 = 319 >> 2`），用 cubiomes 26.3 多噪声群系采样
`sampleBiomeNoise(&biome.bn, nullptr, quartX, quartY, quartZ, nullptr, 0)`，仅当结果为 `swamp`
时通过。**不接受 `mangrove_swamp`**。该门只是候选区块中心一点采样，不等价于完整结构生成判定。

### 5.4 朝向、footprint 与估算 Y

`CubiomesWorldGen::estimateFrameY(x, z)`：

1. **朝向**：用与 `WorldgenRandom.setLargeFeatureSeed(worldSeed, chunkX, chunkZ).nextInt(4)`
   等效的公式（`setSeed(seed)` → `a = nextLong()`、`b = nextLong()` →
   `setSeed((a*chunkX) ^ (b*chunkZ) ^ seed)` → `nextInt(4)`）得到 `dir ∈ {0,1,2,3}`，
   对应 北 / 东 / 南 / 西。
2. **footprint 形状**：`dir ∈ {0, 2}`（北 / 南）→ **7(X) × 9(Z)**；`dir ∈ {1, 3}`（东 / 西）→
   **9(X) × 7(Z)**。两种形状都恰好 **63 列**。footprint 以候选原点 `(x, z)` 为最小 X/Z 角，
   向 +X、+Z 延伸，可能跨越 2×2 共 4 个 chunk。
3. **逐列地表高度**：对覆盖的每个 chunk 调用移植的
   `generateRegion(&terrain, chunkX, chunkZ, 1, 1, nullptr, colYMin=0, colYMax=48, ys, flag=1)`；
   `ys` 是该 chunk 16×16 列的列顶高度（`flag=1`：最高实心方块上方的空气 Y，即 `generateRegion`
   的地表高度语义）。每个所需 chunk 只生成一次，共 63 个值。
4. **取整**：`sum = Σ 63 列高度`（`int64_t`），`approxY = static_cast<int>(sum / 63)`，
   C++ 整数除法，**向零截断**（不是 floor）。
5. 不包含：雕刻层（carver）、含水层 / 灌水判定、真实结构 piece 的边界 / 生成 / 碰撞、
   其它结构或版本分支。

### 5.5 筛选与排序

`runSearch` 对每个通过群系门的候选计算 `approxY`；`approxY <= config.lowYThreshold`（默认且
v0.1 固定为 **−40**）的进入结果集；最终按 **`(approxY, x, z)` 升序**排序（`x`、`z` 为方块坐标）。
排序完全由结果值决定，与线程完成次序无关。

### 5.6 与正式目标的差距（必须如实告知）

- v0.1 是 cubiomes 的**独立等效移植**，不是对官方 26.3 的逆向复刻，没有官方 oracle 对拍。
- 估算 Y 只是 footprint 的地形噪声平均地表高度，不是官方「结构框架最低 Y」；不含 carver /
  含水层 / 实际生成。11 个公开参考点中 8 个一致、10 个在 ±1 格内、1 个偏差 −9 格。
- 群系门只采样 chunk 中心；真实生成还可能有其它条件。因此**不保证候选在游戏里生成，也不保证
  找出全部低 Y 候选**；结果仅作候选线索，建议进游戏确认。
- 这些差距由后续「准确性里程碑」建立官方 oracle 后替换 / 校准；`WorldGenAdapter` 即替换边界。

## 6. 搜索执行与并发

### 6.1 配置与校验

`SearchConfig`（`core/model/types.h`）：`seed`（int64）、`regionMinX/MaxX/MinZ/MaxZ`
（默认 −512 / 511）、`lowYThreshold`（默认 −40）、`threads`（0 = 硬件并发）。
`validateSearchConfig` 检查：区域 min ≤ max；区域在世界边界 `[−58594, 58593]` 内；
`lowYThreshold ∈ [−64, 320]`；`threads ≥ 0`（0 仍表示自动，负数拒绝）。`regionCount` = 区域格数，
默认 **1,048,576**；实现先将边界转成 `int64_t` 再相减，避免非法极端输入下 `int` 溢出。

UI 只填 `seed`，其余取 `defaultSearchConfig()` 的固定值；因此范围 / 阈值 / 版本不可从界面改变。

### 6.2 线程模型

`runSearch(config, cancelRequested, onProgress)` 由 `SearchJob` 的工作线程调用，在其内部再启动
`threadCount` 个工作线程：

- `threadCount = max(1, min(rows, config.threads > 0 ? min(hw, config.threads) : hw))`；
  `rows = maxZ − minZ + 1 = 1024`。默认 `threads = 0` → 全部逻辑 CPU。UI 不提供线程数设置。
- 通过原子 `nextRow` 动态领取 **一整行 Z**：每个 worker 取一个 `rz`，内层按 `rx` 升序扫描；
  扫描完再领取下一行。每个 worker 在开始前构造自己的 `CubiomesWorldGen`。
- 每个区域：`structurePosition` → `isViableSwampHut` →（通过时）`estimateFrameY` → 过滤。
  群系门不通过的候选只做廉价采样，不进入地形噪声。
- 命中收集：共享 `std::vector<SearchHit>` + `mutex`，`hitCount` 原子计数；`processed` 在每个区域
  处理完后原子 +1（包括群系门淘汰的区域）。
- 全部 worker join 后统一排序；`outcome.elapsedSeconds` 是 wall-clock 秒数（不参与结果）。

### 6.3 进度

- `processedRegions` / `totalRegions`（= 1,048,576）/ `hits` 由原子量提供快照。
- 协调循环（`runSearch` 所在线程）用 `std::condition_variable::wait_for` 等待：运行期间约每 **100 ms**
  调用一次 `onProgress`（`completed=false`）；**最后一个 worker 退出时会通知并立即唤醒协调线程**，
  因此短任务不再固定等待一个 tick（QA §11：1 个区域 0.002–0.003 s）。结束时再发最终快照
  （`completed` 仅在无错误、未取消且 `processed ≥ total` 时为 true）。
- 回调不会并发重入。`SearchJob` 在回调里把进度写到互斥保护的 `progress`；UI 用 **80 ms** `QTimer`
  轮询 `job.progress()`，因此界面更新是节流的，不随每次原子变化重绘。
- 进度百分比 = `processed / total`；UI 进度条内部 0–1000，显示取整百分比。

### 6.4 取消

- `cancelRequested` 是原子布尔；worker 在**每个区域开始前**及行循环边界检查。取消后当前区域会跑完
  再退出（不会保留半处理区域），因此停止 / 关闭窗口的延迟通常远小于一次完整搜索。
- 已找到的命中保留；最终结果仍按 `(approxY, x, z)` 排序。`cancelled = cancelSeen && !failed`，
  `progress.completed = false`；`processedRegions` 为实际完成的区域数。
- UI 点「停止」：`Cancelling` 状态 → 禁用控件 → 等 `SearchJob` 结束 → 进入 `Cancelled`，显示
  「已停止：已扫描 a / b 个区域，保留 n 条结果。」并展示已有结果。没有暂停功能。

### 6.5 错误与结果

- 工作线程异常：捕获后置 `workerFailed` / `cancelSeen`；`outcome.error = InternalError`，
  `cancelled = false`，UI 清空结果并显示「搜索过程中发生错误。」。
- 异常安全（QA F3 加固）：线程创建用计数 + `try/catch`，失败时置 `workerFailed` /
  `abortRequested` / `cancelSeen` 并 join 已启动线程；进度回调异常在协调器内捕获并转为失败 / 停止，
  不会穿过仍可 join 的 `threads` 造成 `std::terminate`。未做故障注入（QA §11）。
- 配置校验失败：`runSearch` 直接返回 `InternalError`（UI 中配置固定，正常不会触发）。
- `SearchError::InitializationFailed` 是预留枚举值：`runSearch` 当前不产生它；初始化阶段的异常
  同样走 `InternalError`。UI 为两种 error 都准备了翻译文案。
- `outcome.progress.completed` 只有在完整跑完（未取消、未出错、`processed ≥ total`）时为 true。
  `outcome.hits` 为排序后的全部命中；取消时是停止前已找到的部分。

### 6.6 结果确定性

- 最终排序 `(approxY, x, z)` 是全序，与线程调度 / 行领取顺序无关；同一构建、同一输入下结果集与
  顺序可复现。线程数只影响调度与耗时，不影响判定结果（QA 以 1 / 4 / 12 线程复测，见
  [qa-report.md](qa-report.md)）。
- 浮点计算统一使用 `/fp:precise`（port 在非 MSVC 为 `-ffp-contract=off`），不使用 fast-math；
  更换编译器、FP 选项或 cubiomes 移植版本时，结果（尤其边界附近的近似 Y）不保证逐位一致。

## 7. app 层：SearchJob

`SearchJob` 是 UI 与 `runSearch` 之间唯一的后台任务封装（无 Qt）：

- `start(config)`：若已有任务运行返回 false；否则 join 上一个 worker，重置取消 / 进度 / 结果，
  启动 `std::thread` 执行 `runSearch`，传入 `cancelRequested` 与进度回调。
- `requestCancel()`：置原子取消标志（线程安全，任意线程可调）。
- `progress()`：互斥锁保护下返回最新 `SearchProgress` 快照（UI 80 ms 轮询）。
- `isRunning()` / `isFinished()`：原子标志；完成后 `outcome` 已写好。
- `takeOutcome()`：移动出一份 `SearchOutcome` 并重置内部 outcome；只在 finished 后由 UI 调用。
- `wait()`：join worker；析构时也先 `requestCancel()` 再 join，避免残留线程。
- 回调绝不直接进入 UI：UI 不注册回调，只轮询进度、结束后取结果，因此没有跨线程 QWidget 访问。

## 8. UI 层（Qt 6 Widgets）

### 8.1 组成

- `main.cpp`：`QApplication`、应用名/版本/组织名；Fusion 风格 + 深色 `QPalette`（深林绿底、浅色文字、
  琥珀强调）；`Microsoft YaHei UI`（缺失回退 `Segoe UI`）10 pt；加载 `:/styles.qss`；设置窗口 / 应用图标；
  初始化 `I18n` 后显示 `MainWindow`。无菜单栏、无状态栏，窗口标题随语言切换。
- `MainWindow`（`main_window.h/.cpp`）：默认 1040×720，最小 860×620；布局为
  - 顶栏：42×42 logo、标题、副标题、语言标签 + 语言下拉框；
  - 主卡片：种子行（`世界种子` 输入框 + 清除按钮 + `开始搜索` + `停止`）、固定范围/阈值说明、
    错误条（`QLabel`，默认隐藏）、进度条（0–1000）、状态行、结果区标题（`搜索结果`、`N 条`、
    `按估算 Y 从低到高`）、`QStackedWidget`（空状态页 / 结果表）、近似模式说明、页脚；
  - 结果表：5 列 `#`、`估算 Y`、`X`、`Z`、`/tp 命令`；行高 38，无网格线，交替行色，整行单选，
    只读、不可排序、表头不可点击；`/tp 命令` 列拉伸填满剩余宽度；`估算 Y` 为琥珀色粗体；
  - 文案全部经 `uiText(key)` → `I18n::t(key)`；`retranslateUi()` 统一重设所有文字与表头。

### 8.2 状态机

`UiState ∈ {Idle, Running, Cancelling, Completed, Cancelled, Failed}`：

| 事件 | 状态变化 / 行为 |
|---|---|
| 启动 | `Idle`；种子可编辑，开始可用，停止禁用 |
| 点开始 / Enter，种子非法 | 清空旧结果 / 进度 / 表格并回到 `Idle`；不启动搜索；`errorKey = error.invalidSeed`，错误条显示，输入框聚焦并全选；再次编辑种子时清除该错误 |
| 点开始，种子合法 | 清空旧结果 / 进度 / 表格 → `Running`；记录 `activeConfig_`；启动 `SearchJob`；启动 80 ms 轮询 |
| `job.start()` 返回 false | `Failed`，`error.startFailed` |
| 运行中轮询 | 更新进度条、状态行、命中计数、空状态；**不重建结果表**（表在结束后填充） |
| 点停止 | 仅 `Running` 可点：→ `Cancelling`；`job.requestCancel()`；按钮全禁用；状态行「正在停止，请稍候…」 |
| 任务结束 | `handleFinished()`：停表、`job.wait()`、`takeOutcome()`；按 `error` / `cancelled` / 完成映射到 `Failed` / `Cancelled` / `Completed`；重建结果表，刷新全部控件 |
| 关闭窗口 | 若 `Running`/`Cancelling`：`requestCancel()` + `wait()`；停表；然后关闭（析构亦会取消并 join） |

按钮可用性：`Running` 时种子与开始禁用、停止可用；`Cancelling` 时三者都禁用；其余状态种子与
开始可用、停止禁用。运行中界面仍响应（可缩放、切语言、点停止）；结果仅在结束后显示，运行中只更新
命中计数（所以会看到「1 条」而表格仍为空状态）。

错误来源：`error.invalidSeed`（本地校验）、`error.startFailed`（线程启动失败）、
`error.init` / `error.internal`（`outcome.error` 映射）、`error.translation`（`.qm` 加载失败）。
`error.init` 与 `error.internal` 目前实际都会由 `InternalError` 路径显示为后者；前者为预留映射。

### 8.3 结果与空状态

- `Completed` 且有命中：`搜索结果` + `N 条`，表格按排序顺序显示；`搜索完成：找到 N 个估算 Y ≤ -40 的候选。`
- `Completed` 且无命中：空状态「这个范围里没有估算 Y 达到低 Y 标准的候选。」；
  `搜索完成：没有找到估算 Y ≤ -40 的候选。`
- `Cancelled`：若已有命中则显示表格；否则「搜索已停止；目前没有命中结果。」；
  `已停止：已扫描 a / b 个区域，保留 n 条结果。`
- `Failed`：清空命中，空状态「搜索失败，暂无结果。」；错误条 + 对应状态文案。
- 运行 / 停止中：空状态「正在搜索… 结果会在搜索结束后显示在这里。」（即使计数药丸已有命中，
  也保持空状态直到结束）。

### 8.4 UI 边界与未实现项

UI 不直接调用世界生成或 `runSearch`；只通过 `SearchJob`。没有 `QSettings` / 注册表 / 日志 / 网络
访问；语言选择不持久化。v0.1 没有导出、复制、批量、验证、地图、暂停、关于对话框或帮助窗口——
底部的近似模式说明与页脚即声明。`/tp` 列为不可编辑展示，未绑定复制快捷键。

## 9. 外部 i18n

- **翻译源**：`i18n/zh_CN.ts`、`i18n/zh_TW.ts`、`i18n/en.ts`（Qt Linguist `.ts`；同一 `Lywh` context，
  `<source>` 即翻译 key，如 `app.title`、`status.searching`、`results.header.y`）。三份文件的 key 集合
  应与源码使用一致；QA 做覆盖检查，见 [qa-report.md](qa-report.md)。
- **构建**：CMake glob `i18n/*.ts` → `Qt6::lrelease` 生成 `build/i18n/<locale>.qm`（`lywh_i18n` 目标）→
  GUI 后置步骤复制到 `build/bin/Release/i18n/`。`.qm` **不进入** qrc / exe。
- **运行期**：`I18n` 单例用 `QTranslator` 从磁盘加载并安装到 `QApplication`；`t(key)` 调
`QCoreApplication::translate("Lywh", key)`。查找位置：`applicationDirPath()/i18n` 及向上最多 5 层
父目录的 `i18n`（共 6 个位置）、当前工作目录 `i18n`；按 `<locale>.qm` 文件名匹配，取第一个存在且
加载成功的文件。
- **选择**：`initialize()` 按 `QLocale::system().name()` 映射：`zh_TW`/`zh_HK`/`zh_MO` → `zh_TW`；
  其它 `zh*` → `zh_CN`；其余 → `en`；若首选加载失败且不是 `en`，回退加载 `en`。
- **切换**：下拉框改变 → `I18n::load(locale)` → 成功则 `retranslateUi()`（重设标题、标签、按钮、说明、
  表头、状态 / 空状态、页脚；保留当前结果与状态）；失败则显示 `error.translation`、不重译，并调用
  `populateLanguageCombo()` 把下拉框回滚到仍加载的当前语言（QA F5 修整）。
- **限制**：语言选择不持久化；无默认兜底文本嵌入——`.qm` 全缺时界面显示 key；新增 key 必须同步三份
  `.ts`，否则该语言下回退显示 key。

## 10. 构建、运行与打包

- 本地：`scripts/build.ps1`（`-NoGui`、`-SkipTests`、`-QtPrefix`、`-BuildDir`、`-Generator`）或手动
  CMake（见 README）。产物在 `build/bin/Release/`；`i18n/` 随构建复制到 exe 旁。
- 打包：`scripts/package.ps1`（Windows PowerShell 5.1 可运行）先调用 `build.ps1`（默认），再
  `windeployqt --release --no-translations --no-system-d3d-compiler --no-opengl-sw` 复制 Qt DLL 与插件；
  另外复制 `i18n/*.qm`、VC 运行库（能找到时）、`licenses/`、README、LICENSE、CHANGELOG、
  THIRD_PARTY_NOTICES 与 `docs/USAGE.md`，生成 `dist/LowYWitchHutFinder/` 及
  `dist/LowYWitchHutFinder-v0.1.0-win64.zip`。`dist/` 与 `build*/` 均被 `.gitignore` 忽略。
- 脚本兼容性：`build.ps1` 与 `package.ps1` 已在 **Windows PowerShell 5.1** 下验证（只用 5.1 兼容语法）；
  PowerShell 7 未实测；打包脚本在 Windows PowerShell 5.1 下可跑（QA 记录，见 [qa-report.md](qa-report.md)）。
- CI：`.github/workflows/ci.yml` 未推送（token 无 `workflow` scope）；示例保存在
  `scripts/github-actions-ci.yml.example`。CI 尚未启用，不参与当前验证结论。

## 11. 可复现性

- **固定输入**：版本 26.3、普通世界、区域 −512…511、阈值 −40、估算算法与排序均为源码常量；UI 不
  暴露可变项；无随机源（除用户输入种子）。
- **确定性**：全序排序 `(approxY, x, z)`；结果与线程数 / 调度无关；`elapsedSeconds` 不参与排序。
- **固定参考**：`cubiomes_port` 来源固定为 `xpple/cubiomes` commit
  `d7321b4892b59efb08a704c233a8e34c44207bc9`；`reference/cubiomes` 与该 commit 对应（不参与构建）。
- **工具链记录**：v0.1.0 验证环境为 Windows 11 x64、Visual Studio 18 2026（VS 18.10.1，cl 19.51.36257）、CMake 4.3.1、
  Qt 6.11.2 msvc2022_64；浮点设置 `/fp:precise`。换编译器 / 浮点选项不保证逐位一致。
- **未实现**：搜索配置快照 JSON、结构化日志、结果哈希、失败案例库；这些属于后续工程化里程碑。
  当前回归命令是 `ctest --test-dir build -C Release --output-on-failure` 与 `lywh_tests.exe`；
  QA 的可复现基准 / 确定性脚本为 `benchmarks/benchmark.ps1`（调用 `lywh_tests.exe --benchmark ...`，
  场景、参数与结果见 [qa-report.md](qa-report.md)）。

## 12. 性能设计要点

- 固定范围内共有 **1,048,576** 个候选区域。绝大多数区域在廉价的 `structurePosition` + 群系门
  阶段就被淘汰；只有通过群系门的候选才进入 `estimateFrameY`（最多 4 个 chunk 的 16×16 地形噪声列采样）。
- 每个 worker 只初始化一次世界生成状态（每个种子一次 `Generator` / `TerrainNoise` 初始化）；逐行
  动态领取，避免静态分块造成尾部不均衡；无跨线程共享的可变世界生成状态。
- 行数 1024、默认线程数 = 全部逻辑 CPU；线程数只影响速度；UI 侧节流轮询，避免频繁重绘/重建表格。
- 内存：结果向量 + 每线程一份世界生成状态；没有结果缓存或历史存储。
- **不在此处写具体耗时数字**：本机、线程数、负载与版本相关；QA 的实测环境、命令、耗时、重复性与
  线程数对照统一记录在 [qa-report.md](qa-report.md)。
- **QA 本机实测（仅参考；修整前 §4、修整后 §11）**：Ryzen 5 5600 / 12 线程下，修整后默认范围已知种子
  4.535 / 5.121 / 5.530 s（中位 5.121 s），无命中种子 4.545 / 4.113 / 4.417 s（中位 4.417 s）；
  区域 −200…199（160,000 区域）1/4/12 线程 4.961 / 1.249 / 0.708 s；1 个区域 0.002–0.003 s。
  修整前 QA 构建为 4.851 s / 4.372 s / 0.10–0.12 s（后者来自固定 100 ms tick，QA F2，已改为
  `condition_variable` 即时唤醒）。以上为 QA 实测，仅本机参考；最终以 [qa-report.md](qa-report.md)
  §4、§11 与重打包构建为准。

## 13. 验证与测试

- `tests/test_core.cpp` → `lywh_tests`（无 Qt），由 CTest `lywh_core_tests` 调用：种子解析边界、
  配置校验 / `regionCount`、结构位置与群系门、11 个公开参考点的近似 Y 误差、固定区域小范围搜索
  （`−200..200` 命中 `15008,-2784` 估算 −55）、线程数 1/4/12 一致性、取消与再次启动、`SearchJob` 状态。
  实测全部通过；QA 报告某次采样 **394 项断言**（取消用例中的少量条件断言随轮询次数浮动，checks 数
  不是固定不变量）；CTest `lywh_core_tests` 1/1 通过；修整后回归仍通过（QA §3、§11）。
- `--benchmark` 分支支持 `--radius` / `--threads` / `--seed` / `--threshold` / 自定义区域 / `--repeat` /
  `--dump` 等参数；QA 的 `benchmarks/benchmark.ps1` 封装默认配置 3 次重复、无命中种子、线程一致性、
  扩展性与微基准场景；修整后 `BENCHMARK PASSED (20 checks)`（QA §11），结果以 [qa-report.md](qa-report.md)
  为准。
- QA 的外部 i18n 检查由 `tests/test_i18n.ps1` 驱动 `tests/i18n_probe/`（独立 Qt6::Core 探针，链接产品
  的 `src/ui/i18n.cpp` 加载器）：校验三份 `.ts` 的 key 集合、源码 key 覆盖、占位符一致性、`lrelease`
  产物、外部 `.qm` 加载与不嵌入 exe。结果：3 个语言文件各 39 key、集合与源码使用一致、逐 key 加载
  0 差异、构建与 `dist` 的 `.qm` 字节一致、exe 未内嵌译文；修整后仍 `I18N TESTS PASSED`（QA §5、§11）。
- QA 报告 §6 的发现与发布前修整（QA §11）：**F1** 非法种子旧结果残留 → 已修（清空旧结果 / 进度并回
  Idle）；**F2** 固定 100 ms 协调 tick → 已修（`condition_variable` 即时唤醒，1 区域 0.002–0.003 s）；
  **F3** 线程创建 / 回调异常路径、**F4** `regionCount` 溢出与 `threads` 校验、**F5** 语言加载失败下拉
  回滚 → 已加固 / 修复；**F6** 阈值回退与不可达的 `error.init` 未改（低优先级加固项）；**F7** PS7 未
  实测已在文档注明。QA 未发现阻断性缺陷。
- 尚未验证：官方 26.3 oracle / 真实游戏生成对拍；默认全范围 1/4/12 线程扩展性（仅 12 线程 ×3 与
  160,000 区域对照）；其它种子 / 阈值；PS7；非 MSVC 工具链；i18n 译文的母语审校。
- 验证方法、11 点偏差表、已知限制与未验证项见 [verification.md](verification.md)。
- 测试与验证当前**不包含**官方 26.3 oracle、真实游戏生成对拍、carver / 含水层 / 结构生成验证。

## 14. 演进方向

- **准确性里程碑**：以官方 26.3 为真值来源建立 oracle，补齐真实结构生成与高度定义，替换
  `WorldGenAdapter` 实现；保留现有接口与 UI。
- **工作台**：可调范围 / 阈值 / 版本、地图、候选详情、农场可用性排序、批量种子、单点验证、导出。
- **工程化**：任务快照 / 命令终端、结构化日志、失败案例库、更多语言、CPU 线程池与可选 OpenCL
  统一后端（非核心依赖）。
- 设计决策见：[ADR 0001 cubiomes 独立移植](adr/0001-cubiomes-algorithm-port.md)、
  [ADR 0002 MSVC + Qt 6.11.2](adr/0002-msvc-qt6-build.md)、
  [ADR 0003 外部 i18n 与 UI 隔离](adr/0003-external-i18n-and-ui-isolation.md)。
