# 架构与目录约定（WitchFinder v0.2.0）

> 适用版本：**WitchFinder v0.2.0 预览版**（已合并 `main`，2026-12-17）。本文件描述当前实际实现，与
> [requirements.md](requirements.md)、[verification.md](verification.md) 配套；设计决策见 [docs/adr/](adr/)。
> v0.1（Qt Widgets 最小界面）已合并 `main`，其历史见 [CHANGELOG.md](../CHANGELOG.md) 与 [qa-report.md](qa-report.md)
> （QA 报告保留 v0.1 历史实测；v0.2 见第二部分 §12–§22）。

## 1. 产品边界

v0.2 是**预览版界面重构**：从 v0.1 的单个 Qt Widgets 窗口改为照搬同作者 SlimeFinder 当前 QML 布局的
**紫色女巫主题工作台**（深紫侧栏、浅色默认 + 深色切换、搜索工作台 / 种子列表 / 设置、地图、活动栏、
命令终端、多种弹层）。**唯一完整的真实功能仍是单种子 Java 26.3 低 Y 搜索**；基岩版、批量种子列表、
农场规划、真实生成验证、GPU/OpenCL、日志/反馈等保持界面入口但只作**诚实占位**（不接后端、不生成结果、
不显示假数据）。搜索算法与精度声明与 v0.1 相同：cubiomes 等效近似，不是精确逆向后端，不保证真实生成。

| 层 | 负责 | 是否 Qt |
|---|---|---|
| `src/ui/qml/**` + `src/ui/qml_bridge.*` + `resource_monitor.*` + `i18n.*` | 外观、交互、会话展示、设置、终端、更新、资源采样 | 是 |
| `src/app/search_job.*` | 后台搜索线程、进度快照、取消、结果移交 | 否 |
| `src/core/**` | 模型、校验、WorldGenAdapter / CubiomesWorldGen、搜索 / 排序 / 取消、cubiomes 移植 | 否 |
| `src/core/worldgen/cubiomes_port/**` | cubiomes 算法子集（C11，MIT，独立编译） | 否 |

## 2. 分层与依赖方向

```text
src/ui/qml/**        Qt Quick / QML：Main.qml、pages/、components/、Theme.qml、assets/icons*/
   │                 qsTranslate("WitchFinder", "…")；绑定 context property backend（QmlBridge）
   ▼
src/ui/qml_bridge.*  QML ↔ core 适配（Qt/C++）：会话、进度日志、终端、主题/语言、QSettings、更新、GPU 预览
src/ui/resource_monitor.*   Windows CPU/GPU/RAM 采样（Qt 无关的辅助类，由 QmlBridge 持有）
src/ui/i18n.*        外部 .qm 查找 / QTranslator 加载 / 按 key 翻译
   │                 拥有 SearchJob；唯一把 core 类型转成 QVariant/QML 属性的地方
   ▼
src/app/search_job.* 后台任务（无 Qt）：线程、取消、进度、结果
   ▼
src/core/**          模型 / 搜索执行 / WorldGenAdapter / CubiomesWorldGen（无 Qt）
   ▼
cubiomes_port/**     C11 cubiomes 子集（独立移植；reference/cubiomes 不参与构建）
```

强制规则：

- `src/core/**`、`src/app/**` 不 `#include <Q...>`、不使用 Qt 类型或宏；CMake 中这两个库不链接 Qt，
  测试目标 `witchfinder_tests` 也不依赖 Qt。
- QML **不直接**调用 `runSearch`、`WorldGenAdapter`、cubiomes 或 core 头文件；只通过 `backend`
  （`QmlBridge`）暴露的属性 / `Q_INVOKABLE` 方法 / 信号工作。
- `QmlBridge` 是 core 类型 ↔ QML 值（`QVariantList` / `QVariantMap` / 基本类型）的**唯一**转换点。
- 占位 / 预览的拦截在 `QmlBridge` 与 QML 层完成（例如 `platform == 1`、`mode == 1` 时 `startBlockReason`
  非空、`start()` 直接返回；不会调用 `runSearch`）。core 不知道「基岩版 / 农场规划」等概念。
- 用户可见文案全部走翻译源（中文源即 key）；`i18n/*.ts` 由脚本生成，`.qm` 在运行期从磁盘加载，不嵌入 exe。
- `reference/cubiomes/` 是固定 commit 的只读 submodule，**不参与构建**；实际编译的是 `cubiomes_port/`。

## 3. 文件树

```text
CMakeLists.txt                     # 核心/测试/GUI 目标；GUI 在 cmake/QmlUi.cmake
cmake/QmlUi.cmake                  # Qt Quick 目标、QML 模块、图标资源、外部 i18n 规则
scripts/
  build.ps1                        # 探测 CMake / VS / Qt；构建并运行 witchfinder_tests
  package.ps1                      # windeployqt + QML 模块 + i18n + VC 运行库 + 许可/文档 → dist/
  i18n_extract.py                  # 从 QML / qml_bridge.cpp 提取源文案 → translations.json → .ts
  i18n/translations.json           # 中文源 → en / zh_TW 对照（468 条）
  github-actions-ci.yml.example    # 已准备、尚未启用（token 缺 workflow scope）
i18n/                              # zh_CN.ts / zh_TW.ts / en.ts（由提取脚本生成；中文源为 key）
src/
  main.cpp                         # QGuiApplication、QQmlApplicationEngine、QmlBridge 上下文、QA 钩子
  ui/
    qml/
      Main.qml / Theme.qml         # 窗口骨架、侧栏、顶栏、页面 Loader、活动栏、弹层；主题单例
      pages/SearchPage.qml         # 搜索工作台（设置卡、低 Y 卡、范围卡、地图、结果、详情）
      pages/SeedsPage.qml          # 种子列表（纯预览：可编辑/计数；批量未接入）
      pages/SettingsPage.qml       # 设置（通用/搜索/后端与 GPU/日志/高级）
      components/                  # App* 基础控件、MapPanel、ActivityDock、HardwareActivityPanel、
                                   # Help/About/Update/Gpu/LowY/MoreOptions/Validate 弹层、ChatToast 等
      assets/icons*/               # SVG/PNG 图标（浅色 / white / muted 三套；改编自 SlimeFinder）
    qml_bridge.h/.cpp              # 会话、日志、终端、主题/语言、GPU 预览、更新、剪贴板、QSettings
    resource_monitor.h/.cpp        # Windows CPU / GPU(PDH) / RAM 采样
    i18n.h/.cpp                    # 外部 .qm 加载 / 当前 locale / t()
  app/search_job.h/.cpp            # SearchJob（无 Qt）
  core/
    model/types.h/.cpp             # 配置/命中/进度/结果/错误、种子解析、校验、regionCount、tpCommand
    search/search_engine.h/.cpp    # runSearch：线程、进度、取消、排序
    worldgen/world_gen_adapter.h   # 抽象接口
    worldgen/cubiomes_adapter.*    # CubiomesWorldGen：结构位置、群系门、朝向、估算 Y
    worldgen/cubiomes_port/**      # cubiomes 子集（C11）+ tables/ + PORT_NOTES.md + LICENSE
resources/                         # app.ico / app.png / app.rc（旧 QSS/qrc 已随 Widgets UI 移除）
tests/
  test_core.cpp                    # witchfinder_tests（无 Qt）：回归 + --benchmark
  test_i18n.ps1 / i18n_probe/      # QA：i18n 结构 / lrelease / 外部 .qm 探针（Qt6::Core）
  test_ui_smoke.ps1                # QA：env 钩子 + 截图的 UI 冒烟矩阵（无需 CUA）
benchmarks/benchmark.ps1           # QA：可复现基准 / 确定性（v0.2 目标名）
docs/                              # USAGE / requirements / architecture / verification / qa-report / adr / images
licenses/                          # cubiomes-MIT.txt / Qt-LGPLv3.txt / GPLv3.txt
reference/cubiomes/                # 只读 submodule：xpple/cubiomes @ d7321b4…，不构建
dist/                              # 本地打包输出（gitignore）
```

## 4. 构建目标与编译设置

| 目标 | 类型 | 说明 |
|---|---|---|
| `witchfinder_cubiomes_port` | 静态库（C11） | cubiomes 移植子集（biomes / biomenoise / generator / layers / noise / terrainnoise / sin / xrms）；`/W0 /fp:precise`（非 MSVC：`-O2 -ffp-contract=off -w`） |
| `witchfinder_core` | 静态库（C++20） | `types.cpp`、`cubiomes_adapter.cpp`、`search_engine.cpp`；链接 port 与 `Threads::Threads`；`/W4 /utf-8 /fp:precise` |
| `witchfinder_app` | 静态库（C++20） | `search_job.cpp`；链接 `witchfinder_core` |
| `witchfinder_tests` | 控制台 exe | `tests/test_core.cpp`；`add_test(NAME witchfinder_core_tests)`；不链接 Qt |
| `WitchFinderApp` → `WitchFinder.exe` | WIN32 GUI exe | `main.cpp`、`qml_bridge.*`、`i18n.*`、`resource_monitor.*`、`resources/app.rc`；链接 `witchfinder_app` + Qt Quick / QuickControls2 / QuickLayouts / Svg / Network / Gui；Windows 下链接 `pdh`；`/utf-8 /W3` |
| `witchfinder_i18n` | 自定义目标 | `lrelease` 把 `i18n/*.ts` 编成 `build/i18n/*.qm`；GUI 后置步骤复制到 exe 旁 `i18n/` |

- CMake ≥ 3.21；`CMAKE_C_STANDARD 11`、`CMAKE_CXX_STANDARD 20`、`CXX_EXTENSIONS OFF`；`project(WitchFinder VERSION 0.2.0 LANGUAGES C CXX)`。
- 选项：`WITCHFINDER_BUILD_GUI`（默认 ON）、`WITCHFINDER_BUILD_TESTS`（默认 ON）。`LYWH_*` 旧选项名不再使用。
- Qt：`find_package(Qt6 6.7 REQUIRED COMPONENTS Quick QuickControls2 QuickLayouts Svg Network LinguistTools)`；
  验证环境 Qt 6.11.2 `msvc2022_64`、Visual Studio 18 2026（VS 18.10.1，cl 19.51.36257）、CMake 4.3.1、Windows 11 x64。
- **QML 模块**（`cmake/QmlUi.cmake`）：`qt_add_qml_module(WitchFinderApp URI WitchFinder VERSION 1.0 NO_IMPORT_SCAN QML_FILES …)`；
  `Theme.qml` 设为 singleton；QML 文件编译进 exe 资源；`build/WitchFinder/`（qmldir、qmltypes 等元数据）由后置命令复制到
  exe 旁 `WitchFinder/`，`main.cpp` 用 `engine.loadFromModule("WitchFinder", "Main")` 加载。**分发包必须带该目录。**
- **图标资源**：`qt_add_resources` 把 `src/ui/qml/assets/icons*/` 以 `/icons`、`/icons-white`、`/icons-muted` 前缀编入 exe；
  `resources/app.ico` 经 `app.rc` 作为 exe / 窗口图标；`app.png` 为打包/兼容用途（v0.2 品牌图标在 `assets/icons/brand-mark.*`）。
- **i18n**：glob `i18n/*.ts` → `Qt6::lrelease` → `build/i18n/*.qm` → 复制到 exe 旁 `i18n/`；`.qm` 不进入 QML 模块或 exe。
- **脚本**：`scripts/build.ps1`（探测 CMake / VS 生成器 2026/2022/2019 / Qt；`-NoGui`、`-SkipTests`、`-QtPrefix`、`-BuildDir`、`-Generator`；默认运行 `witchfinder_tests.exe`）；`scripts/package.ps1`（先构建，再 `windeployqt --release --no-translations --qmldir src/ui/qml`，复制 `WitchFinder/`、`i18n/*.qm`、VC 运行库、许可与文档，生成 `dist/WitchFinder/` 与 `dist/WitchFinder-v0.2.0-win64.zip`）。已用 Windows PowerShell 5.1 验证；PS7 未实测。
- **CI 尚未启用**：`.github/workflows/ci.yml` 未推送（token 缺 `workflow` scope）；可用配置在
  `scripts/github-actions-ci.yml.example`（`windows-latest`、`-DWITCHFINDER_BUILD_GUI=OFF -DWITCHFINDER_BUILD_TESTS=ON`、CTest）。
  因此 CI 覆盖的是 core + tests，不含 QML UI；当前验证以本地构建 / 测试 / 截图为准。

## 5. 核心算法（v0.2 沿用 v0.1，未改行为）

> 命名空间已由 `lywh` 改为 `witchfinder`，`kAppVersion = "0.2.0"`；`search_engine.*`、`cubiomes_adapter.*`、
> `types.*`、`search_job.*` 的算法与接口语义不变。以下为当前实现（v0.2 亦相同）。

### 5.1 WorldGenAdapter

`src/core/worldgen/world_gen_adapter.h`（不暴露 cubiomes 类型）：

```cpp
struct StructurePosition { int x = 0; int z = 0; };

class WorldGenAdapter {
public:
    virtual ~WorldGenAdapter() = default;
    virtual StructurePosition structurePosition(int regionX, int regionZ) const = 0;
    virtual bool isViableSwampHut(int x, int z) const = 0;
    virtual int estimateFrameY(int x, int z) const = 0;
};

std::unique_ptr<WorldGenAdapter> makeCubiomesWorldGen(std::int64_t seed);
```

`CubiomesWorldGen` 构造时初始化 `Generator`（群系）与 `TerrainNoise`（地形）：`MC_26_3`、`DIM_OVERWORLD`、
flags = 0（普通世界）。**每个工作线程各自构造并独占一个 adapter**，不跨线程共享世界生成状态；
`WorldGenAdapter` 是后续准确性里程碑的替换边界。`reference/cubiomes` 不参与编译。

### 5.2 候选位置（结构区域 → 方块原点）

cubiomes 的 `Swamp_Hut` 配置（1.13+ 至 26.3）为 **salt 14357620、spacing 32、separation 24**；`cubiomes_adapter.cpp`
独立移植 `getFeatureChunkInRegion` / `getFeaturePos`：

```text
s = uint64(seed) + regX*341873128712 + regZ*132897987541 + 14357620
s = (s ^ 0x5deece66d); s = (s * 0x5deece66d + 0xb) & ((1<<48)-1)
offsetX = (s >> 17) % 24;  s = LCG(s);  offsetZ = (s >> 17) % 24
chunkX = regX*32 + offsetX;  chunkZ = regZ*32 + offsetZ
x = int32(chunkX << 4);      z = int32(chunkZ << 4)
```

区域 `(rx, rz)` 对应唯一一个候选原点；固定搜索范围 `rx, rz ∈ [−512, 511]`。

### 5.3 群系门

候选原点所在 chunk（`chunkX = floorDiv(x, 16)`、`chunkZ = floorDiv(z, 16)`）取中心 quart 坐标
`(chunkX*4+2, 79, chunkZ*4+2)`（`79 = 319 >> 2`），用 cubiomes 26.3 多噪声群系采样
`sampleBiomeNoise(&biome.bn, nullptr, quartX, quartY, quartZ, nullptr, 0)`，仅当结果 `== swamp` 时通过
（不接受 `mangrove_swamp`）。该门只采样 chunk 中心一点，不等价于完整结构生成判定。

### 5.4 朝向、footprint 与估算 Y

`CubiomesWorldGen::estimateFrameY(x, z)`：

1. **朝向**：`setLargeFeatureSeed(worldSeed, chunkX, chunkZ).nextInt(4)` 的等效公式
   （`setSeed(seed)` → `a = nextLong()`、`b = nextLong()` → `setSeed((a*chunkX) ^ (b*chunkZ) ^ seed)` → `nextInt(4)`）；
   `dir ∈ {0,1,2,3}` = 北 / 东 / 南 / 西。
2. **footprint**：`dir ∈ {0, 2}`（北 / 南）→ **7(X) × 9(Z)**；`dir ∈ {1, 3}`（东 / 西）→ **9(X) × 7(Z)**；
   均为 63 列。以候选原点 `(x, z)` 为最小 X/Z 角向 +X、+Z 延伸，最多跨 2×2 共 4 个 chunk。
3. **逐列地表高度**：每个覆盖的 chunk 调 `generateRegion(&terrain, chunkX, chunkZ, 1, 1, nullptr, 0, 48, ys, 1)`；
   `ys` 为列顶高度（最高实心方块上方的空气 Y）；每个所需 chunk 只生成一次，共 63 个值。
4. **取整**：`sum = Σ63 列`（`int64_t`）；`approxY = static_cast<int>(sum / 63)`，C++ 整数除法，**向零截断**（不是 floor）。
5. **不含**：雕刻层（carver）、含水层 / 灌水判定、真实结构 piece 的边界 / 生成 / 碰撞、其它版本分支。

### 5.5 筛选与排序

`runSearch` 对每个通过群系门的候选计算 `approxY`；`approxY <= config.lowYThreshold`（默认且界面固定 **−40**）进入结果；
最终按 **`(approxY, x, z)` 升序**（`x`、`z` 为方块坐标）。排序由结果值决定，与线程完成次序无关。

### 5.6 与正式目标的差距（必须如实告知）

- v0.2 仍是 cubiomes 的**独立近似移植**，不是官方 26.3 逆向复刻，没有官方 oracle / 真实生成对拍。
- 估算 Y 只是 footprint 的地形噪声平均地表高度，不是官方「结构框架最低 Y」；不含 carver / 含水层 / 实际生成。
- 11 个公开参考点中 8 个一致、10 个在 ±1 格内、1 个偏差 −9 格；v0.2 **未提高精度**，无性能提升声明。
- 群系门只采样 chunk 中心；不保证候选进游戏生成，也不保证找出全部低 Y 候选；结果仅供候选筛选，建议进游戏确认。
- 后续准确性里程碑建立官方 oracle 后替换/校准；`WorldGenAdapter` 即替换边界。

## 6. 搜索执行与并发

### 6.1 配置与校验

`SearchConfig`（`core/model/types.h`）：`seed`（int64）、`regionMinX/MaxX/MinZ/MaxZ`（默认 −512 / 511）、
`lowYThreshold`（默认 −40）、`threads`（0 = 自动 = 全部逻辑 CPU）。v0.2 UI 只填 `seed`；平台/模式/版本等不进入
`SearchConfig`——它们在 `QmlBridge` 层被拦截，`runSearch` 永远按固定 Java 26.3 普通世界配置运行。

`validateSearchConfig`：区域 min ≤ max；区域在世界边界 `[−58594, 58593]` 内；`lowYThreshold ∈ [−64, 320]`；
`threads ≥ 0`（0 表示自动，负数拒绝）。`regionCount` 先把边界转 `int64_t` 再相减（v0.2 加固：极端非法边界不溢出；
测试断言 `INT_MIN..INT_MAX` 单行 → `4294967296`）。默认 `regionCount = 1,048,576`。

### 6.2 线程模型

`runSearch(config, cancelRequested, onProgress)` 由 `SearchJob` 的工作线程调用，内部启动 `threadCount` 个工作线程：

- `threadCount = max(1, min(rows, config.threads > 0 ? min(hw, config.threads) : hw))`；`rows = maxZ − minZ + 1 = 1024`。
  默认 `threads = 0` → 全部逻辑 CPU；v0.2 UI 不暴露线程数设置（「更多选项」显示只读的自动线程数）。
- 原子 `nextRow` 动态领取**一整行 Z**：每个 worker 取一个 `rz`，内层按 `rx` 升序；扫描完再取下一行；
  每个 worker 开始时构造自己的 `CubiomesWorldGen`。
- 每个区域：`structurePosition` → `isViableSwampHut` →（通过时）`estimateFrameY` → 过滤。群系门不通过的候选
  只做廉价采样，不进入地形噪声。
- 命中收集：共享 `std::vector<SearchHit>` + `mutex`；`hitCount` 原子；`processed` 在每个区域完成后 +1
  （包括群系门淘汰的区域）。全部 worker join 后统一排序；`outcome.elapsedSeconds` 是 wall-clock 秒数（不参与结果）。

### 6.3 进度

- `processedRegions` / `totalRegions`（= 1,048,576）/ `hits` 原子快照。
- 协调循环（`runSearch` 所在线程）用 `std::condition_variable::wait_for` 等待：运行期间约每 **100 ms** 调用
  `onProgress`（`completed=false`）；**最后一个 worker 退出时 notify 并立即唤醒协调线程**，短任务不再固定等待
  一个 tick（v0.1 QA F2 修整）。最终快照中 `completed` 仅在无错误、未取消且 `processed ≥ total` 时为 true。
- 回调不并发重入；`SearchJob` 在回调里写入互斥保护的 `progress`；`QmlBridge` 用 **80 ms** `QTimer` 轮询
  `job_.progress()` 并更新属性 → QML 绑定重绘。进度日志（里程碑）在 `QmlBridge::pollJob` 中记录（25/50/75%）。
- `QmlBridge` 的 `progress_ = processed / total`（clamped）；最终完成且未取消/无错时为 1.0。

### 6.4 取消

- `cancelRequested` 原子布尔；worker 在每个区域开始前及行循环边界检查。取消后当前区域会跑完再退出（不会保留
  半处理区域）；`cancelled = cancelSeen && !failed`，`progress.completed = false`，`processedRegions` 为实际完成数。
- 已找到的命中保留，最终仍按 `(approxY, x, z)` 排序。
- `QmlBridge::cancel()`：仅在 `running_ && !cancelling_` 时生效；设 `cancelling_=true`、`phase_="cancelling"`、
  `job_.requestCancel()`、追加「正在停止搜索…」进度日志并 `stateChanged`。`pollJob` 在 `isFinished` 后取 outcome，
  `cancelled` → `phase_="cancelled"`，写入「搜索已停止 · 已扫描 a / b 个区域 · 保留 N 条结果 · 用时 x s」。
- 没有暂停功能。关闭窗口 / 退出应用会先取消并 join（见 §8.1、§8.12）。

### 6.5 错误与结果

- 工作线程异常：捕获后置 `workerFailed` / `cancelSeen` / `abortRequested`；`outcome.error = InternalError`，
  `cancelled = false`；`QmlBridge` → `phase_="failed"`、`errorKind_="internal"`，UI 显示失败提示。
- 异常安全（v0.1 QA F3 加固，v0.2 沿用）：线程创建用计数 + `try/catch`，失败时置标志并 join 已启动线程；
  进度回调异常在协调器内捕获并转为失败/停止，不会穿过仍可 join 的 `threads` 导致 `std::terminate`。
- 配置校验失败：`runSearch` 直接返回 `InternalError`（UI 配置固定，正常不触发）。
- `SearchError::InitializationFailed` 仍是预留枚举值：`runSearch` 当前不产生它，初始化异常同样走 `InternalError`。
- `outcome.hits` 为排序后的全部命中；取消 / 失败时是已找到的部分。`QmlBridge::pollJob` 将其转为 `hits_` 的
  `QVariantMap` 列表：`rank`、`approxY`、`x`、`z`、`tp`、`distance`（`hypot(x,z)` 四舍五入）。

### 6.6 结果确定性

- 最终排序 `(approxY, x, z)` 是全序，与线程调度 / 行领取顺序无关；同一构建、同一输入下结果集与顺序可复现。
  线程数只影响调度与耗时，不影响判定（v0.1 QA 以 1/4/12 线程在 1,600 区域小块复测：各 33 命中、逐条一致）。
- 浮点计算 `/fp:precise`（port 非 MSVC 为 `-ffp-contract=off`），不使用 fast-math；换编译器 / FP 选项 / 移植版本
  不保证逐位一致。v0.2 未改这些设置。
- v0.2 的 QML / QSettings / 更新检查 / 采样不影响搜索结果；更新检查仅由用户触发，状态不参与搜索。

## 7. app 层：SearchJob

`SearchJob` 是 UI 与 `runSearch` 之间唯一的后台任务封装（无 Qt）：

- `start(config)`：运行中返回 false；否则 join 上一个 worker、重置取消 / 进度 / 结果，启动 `std::thread` 执行
  `runSearch`（传入 `cancelRequested` 与进度回调）。
- `requestCancel()`：置原子取消标志；`progress()`：互斥锁保护返回最新 `SearchProgress`；`isRunning()` /
  `isFinished()`：原子标志；`takeOutcome()`：移动出 `SearchOutcome` 并重置内部 outcome；`wait()`：join worker；
  析构时先 `requestCancel()` 再 join。
- 回调不直接进入 UI：`QmlBridge` 不注册 QML 回调，仅 80 ms 轮询进度并在 finished 后 `wait()` + `takeOutcome()`，
  因此没有跨线程 QWidget/QML 对象访问。

## 8. Qt / QML 表现层

### 8.1 启动流程（`src/main.cpp`）

`QGuiApplication`（organization `PillerBean`、application `WitchFinder`、version `kAppVersion = 0.2.0`）→
`QQuickStyle::setStyle("Basic")` → `I18n::instance().initialize()` → 构造 `QmlBridge`（读取设置、启动 80 ms
轮询与 1 s 资源采样）→ `QQmlApplicationEngine`：**先把 `QmlBridge::localeChanged` 连接到
`QQmlEngine::retranslate`**（Qt 6.11 下 QML 不会自行重算 `qsTranslate()` 绑定；显式 retranslate 覆盖设置页 /
终端 `language` / 环境变量 / 恢复默认设置触发的语言切换），再把 `backend` 指向 bridge，并暴露启动上下文属性
`initialPage` / `initialActivity` / `initialActivityTab` / `initialOverlay` / `initialWidth` / `initialHeight` →
`engine.loadFromModule("WitchFinder", "Main")` → 设置窗口图标 `:/icons/brand-mark.png` → `app.exec()`。
若 root 加载失败：`qCritical() << "WitchFinder: QML root failed to load"` 并返回 1（通常意味着 `WitchFinder/`
元数据或 Qt QML 运行库缺失）。`aboutToQuit` → `bridge.shutdown()`（取消并 join 搜索）。

**退出规避（AMD 驱动）**：`app.exec()` 正常返回后，所有清理（搜索 cancel/wait、QSettings 同步、窗口关闭）已完成；
若 `GetModuleHandleW(L"amdihk64.dll") != nullptr`，则 `fflush(nullptr)` 后 `TerminateProcess(GetCurrentProcess(), rc)`
——跳过第三方 AMD Radeon Settings 钩子（`amdihk64.dll`）的 DLL 卸载，规避本机 QA 观察到的退出期
`0xC0000005`（WER `amdihk64.dll_unloaded`；修复前 28 场景中 1 次，另 2 次为强制结束截图轮 → 修复前共 3 次该模块
WER；截图已生成、stderr 空、重跑 3/3 正常）。加入后
该模块加载时 30 次混合页面 / 深色 / settings 运行全部 exit 0、无新 amdihk WER；QA 在规避后 build 上
**33/33 场景 exit 0、235 checks 全 PASS**、13:25:30 后无新 WER；非 AMD 环境正常 `return rc`。
**这是对本机 AMD 驱动的规避（非根因修复），不保证消除其它第三方钩子 / 驱动导致的退出异常。**

**可选 QA / 截图环境变量**（均非用户功能；用于可复现截图与冒烟）：

| 变量 | 作用 |
|---|---|
| `WITCHFINDER_DARK=0/1` | 初始主题（0 浅色 / 1 深色） |
| `WITCHFINDER_LOCALE=<locale>` | 启动后立即切换语言 |
| `WITCHFINDER_LOCALE_AFTER=<locale>` / `_MS=<ms>` | 延迟切换语言（测试运行时重译） |
| `WITCHFINDER_PLATFORM=0/1` | 初始平台（0 Java / 1 基岩版预览） |
| `WITCHFINDER_MODE=0/1` | 初始模式（0 低 Y / 1 农场预览） |
| `WITCHFINDER_SEED=<text>` | 初始种子 |
| `WITCHFINDER_PAGE=0/1/2` | 初始页面（搜索 / 种子列表 / 设置） |
| `WITCHFINDER_ACTIVITY=1`、`WITCHFINDER_ACTIVITY_TAB=0..3` | 打开活动栏并选标签 |
| `WITCHFINDER_OVERLAY=<help / about / update / gpu / more / lowY / validate>` | 打开弹层 |
| `WITCHFINDER_WIDTH` / `_HEIGHT` | 初始窗口尺寸 |
| `WITCHFINDER_AUTOSTART=1` | 900 ms 后自动开始 |
| `WITCHFINDER_CHECK_UPDATES=1` | 1200 ms 后自动检查更新（仅测试） |
| `WITCHFINDER_SHOT=<png>` / `WITCHFINDER_SHOT_DELAY=<ms>` | 延迟抓取窗口 PNG 后退出（截图用） |

### 8.2 QmlBridge：QML 与会话/设置/网络的中介

`QmlBridge`（`QObject`，`backend` 上下文属性）持有 `SearchJob`、`ResourceMonitor`、`QNetworkAccessManager`、两个
`QTimer`（80 ms 轮询 / 1000 ms 资源采样）以及全部 QML 可见状态。主要属性：

- 固定配置：`version`（`"26.3"`）、`threshold`（−40）、`regionMinX/MaxX/MinZ/MaxZ`、`regionCount`（1,048,576）、
  `blockExtent`（524,288）、`gridColumns`（1024）、`threadCount` / `hardwareThreads`（自动）。
- 输入：`seed`（读写；`setSeed` 运行中忽略；非空非法 → `errorKind="invalidSeed"`；合法清错；修改种子且与上次搜索
  不同 → `resetSession()`）、`platform`（0/1）、`mode`（0/1）（运行中忽略；变更 → `resetSession()`）。
- 外观：`dark`、`locale`、`locales`（`zh_CN`/`zh_TW`/`en`）。
- 会话：`running`、`cancelling`、`phase`（`idle`/`running`/`cancelling`/`completed`/`cancelled`/`failed`）、
  `canStart`、`startBlockReason`（`running`/`bedrock`/`farmMode`/`emptySeed`/`invalidSeed`）、`errorKind`
  （`invalidSeed`/`internal`/`translation`）、`progress`、`processed`、`total`、`liveHits`、`elapsedSeconds`、
  `resultCount`、`hits`（`QVariantList`）。
- 活动：`progressLog`、`feedbackLog`（恒空）、`logText`（恒空）、`terminalBuffer`。
- GPU / 资源：`gpuEnabled`、`gpuProbing`（恒 false）、`gpuAvailable`（恒 false）、`searchUsesGpu`（恒 false）、
  `resourceText`、`cpuPercent`、`gpuPercent`、`ramPercent`（−1 = `—`）。
- 更新：`updateState`（`idle`/`checking`/`upToDate`/`available`/`noRelease`/`error`）、`updateMessage`、
  `latestVersion`、`releaseUrl`。

主要方法：`start()`、`cancel()`、`clearResults()`、`clearError()`、`setLocale(locale)`、`toggleTheme()`、
`resetPreferences()`、`copyText(text)`、`openUrl(url)`、`checkForUpdates()`、`openReleasesPage()`、
`runCommand(line)`、`completeCommand(text, cursor)`、`shutdown()`。

会话流程：

- `start()`：`running_`/`cancelling_` 直接返回；`startBlockReason()` 非空 → 对 `emptySeed`/`invalidSeed` 设
  `errorKind="invalidSeed"` 并返回（**不调用 SearchJob**）；`parseSeed` 再次校验；`defaultSearchConfig().seed = parsed`；
  `resetSession()`；`lastSearchedSeed_ = seed.trimmed()`；`running_=true`、`phase_="running"`、清错、起表；
  追加进度日志「开始搜索：种子 … · Minecraft Java 26.3 · 普通世界 · 区域 −512…511 · 估算 Y ≤ −40」；
  `job_.start(config)` 失败 → `phase_="failed"`、`errorKind_="internal"`、日志失败；否则启动 80 ms 轮询。
- `pollJob()`：未结束时读 `job_.progress()` → 更新 `processed_/total_/liveHits_/progress_/elapsed_`，每达到 25/50/75%
  追加进度日志（`lastLogMilestone_` 去重），`progressChanged`；结束时停表、`job_.wait()`、`takeOutcome()`，
  映射 phase（failed/cancelled/completed）、更新 `hits_`（rank/approxY/x/z/tp/distance）、写结束日志、发信号。
- `setSeed`：若旧 phase ∈ completed/cancelled/failed 且新种子 ≠ `lastSearchedSeed_` → `resetSession()`（清空结果/进度/详情）。
- `clearResults()`（非运行）→ `resetSession()`；`clearError()` → 清 `errorKind_`。
- `shutdown()`：停表；运行中 `requestCancel()` + `wait()`，置 `phase_="cancelled"`；返回 true。

### 8.3 窗口、主题与组件

- `Main.qml`：`Window` 1280×860、最小 1000×650；`title: "WitchFinder v" + version`；`Theme.dark` 绑定 `backend.dark`；
  `currentPage` 0/1/2 + `Loader` 切换 `SearchPage` / `SeedsPage` / `SettingsPage`；`onClosing` 调 `backend.shutdown()`。
- 侧栏（232 px）：深紫渐变（`#241536 → Theme.brand950 → #150C20`）；logo/brand-mark；导航（搜索工作台 / 种子列表
  [`预览` 标签] / 设置）；`HardwareActivityPanel`；资源读数；帮助 / GPU 状态 / 关于 / 检查更新 / 主题切换；版本。
- 顶栏（56 px）：面包屑「工作台 / 搜索」「工作台 / 种子列表」「工作台 / 设置」；运行中呼吸点 + 百分比；终端图标（切换活动栏）、全屏图标；下方 2px
  细进度线（运行中按 progress 填充）。
- 页面下方：右下角活动 pill（未展开时）；`ActivityDock`（展开时，宽 min(560, …)，高 220–304）；全局 `Shortcut`：
  `Ctrl+\``（活动栏）、`F11`（全屏）、`F1`（帮助）；`Esc` 由 `AppModal` 处理。
- 主题（`Theme.qml`，singleton）：深紫侧栏（`brand950 #1A1027` 等）固定；浅色 `paper #FAF8FE` / `surface #FFFFFF` /
  `ink #281F36` / `brand700 #5D3A8E` / `amber #B27A27`；深色 `paper #171120` / `surface #1E162B` / `ink #F0E9F8` /
  `brand500 #AE8AD9` / `amber #E0B25E`；另有 `ok` / `danger` / `surface2` / `line` 等 token 与 `motionFast/Base/Slow`。
  地图画布在两种主题下均为深紫（`mapBg #211532` / 深色 `#160F22`）。
- 通用组件：`AppCard`（卡片/标题/标签/提示）、`AppButton`（主/次/ghost/danger/small/icon/busy）、`SegmentedControl`、
  `AppComboBox`、`AppSwitch`、`Field`（标签/placeholder/mono/clearable/invalid/editingFinished）、`StatusPill`、
  `AppModal`（遮罩 + 卡片 + Esc/点击遮罩关闭）、`ChatToast`、`InfoSection`、`InfoOverlay`、`SettingsRow`、`AppIcon`
  （按 tone 选 `/icons`、`/icons-white`、`/icons-muted`）、`AppScrollBar`。

### 8.4 三个页面

**SearchPage（搜索工作台）** — 真实功能集中地：

- 页头：标题「搜索工作台」+ 副题 + 「近似估算」徽标 +「建议进游戏确认」。
- 左栏（约 300–360 px，可滚动）：
  - **搜索设置卡**：平台 `Java / 基岩版` 分段（`backend.platform`；运行中禁用）、版本 combo（`26.3`）、种子标签
    +「填入示例」（`backend.seed = "-143551518615525778"`）+ `Field`（placeholder、mono、clearable、invalid；
    双向绑定 `backend.seed`；`onEditingFinished` 且 `canStart` → `backend.start()`）、模式 `低 Y 查找 / 农场规划`
    分段（`backend.mode`）、「更多选项」按钮、基岩版提示条。
  - **低 Y 筛选卡**（`mode==0`）：`估算 Y 门槛 ≤ -40`、`越低越稀有`、「沼泽群系门 / footprint 地形估算（已启用）」、
    「真实生成验证 / 可建农场评分（规划中）」；「条件说明」（打开 LowYConditionOverlay）、「清空结果」。
  - **农场规划预览卡**（`mode==1`）：预览说明 + 「返回低 Y 查找」。
  - **搜索范围卡**：区域范围与 1,048,576 区域 / ±262,144 方块；预设「附近/局部/全局/世界」（点击仅 toast）；
    中心 X/Z=0、最多找几个=全部；耗时预测展开说明；「v0.2 … 只读」。
  - 底部操作区：错误条（`backend.errorKind` → 图标 + 文案 + 关闭 ×）、运行中进度填充按钮（`runningLabel()`：
    `正在搜索 37.0% · 00:05 · 已扫描 a / b`；`cancelling` 时 `正在停止… xx.x%`）、「取消」（运行中；cancelling 时
    「正在取消…」禁用）、「开始搜索」（非运行；`enabled: backend.canStart`）、状态提示 `actionHint()` 与颜色。
  - 所有函数（`actionHint/emptyTitle/emptySub/mapEmptyHint/errorText/blockText` 等）从 `backend` 状态派生文案；
    空态 / 提示逻辑集中在 `SearchPage.qml` 顶部（约 L107–236）。
- 右栏：**地图卡**（标题、`Java · 26.3` / 基岩版预览 pill、图例、适配、`MapPanel`）；**结果卡**（标题「结果」+
  计数 pill + 「点击行复制 /tp 命令」/「还没有结果」/「农场规划 · 预览」；取消/失败提示条；表头：排名、小屋估算坐标
  (X / 估算 Y / Z)、距离、验证、农场、/tp；结果行 delegate；空态；选中详情条 + 「验证候选」）。
- 选择/复制逻辑：`selectedIndex`（默认首条；`syncSelection`）；`activateHit(index)` 选中 + `copyHit`；
  `copyHit` → `backend.copyText(tp)` + `ChatToast`「已复制 /tp」；`selectFromMap(index)` 仅选中并滚动到行；
  `MapPanel.onHitClicked → selectFromMap`；`handleSessionChange`（`onHitsChanged`/`onStateChanged`）：更新计数、
  新结果时 `focusHits()`、运行/无结果时 `resetView()`；`openValidate()` 把 seed/所选 hit 传给验证弹层。
- 结果行/紧凑布局：`compactCols = resultsCard.width < 480` 时隐藏「验证」「农场」、复制按钮变「复制」；`/tp` 列宽自适应。
- 地图/结果/详情条的联动与空态文案见 §8.7 与 [USAGE](USAGE.md)。

**SeedsPage（种子列表，纯预览）** — `seedsText` 本地字符串；`stats()` 统计总行数 / 有效（`^[+-]?\d{1,20}$`）/
忽略（`#` 与空行除外）；`copyStats()` 生成「已输入 N 行 · 有效种子 M 个 · 忽略 K 行（预览计数）」；「导入 TXT」→
toast 规划中；「粘贴示例」→ 填入两行种子 + 注释；「清空」；筛选条件只读；「开始筛选」`enabled:false`；
「导出 CSV」`enabled:false`；结果表为空态预览；`previewPlatform` 只影响卡片提示；无任何 `backend` 调用（不读写会话）。

**SettingsPage（设置）** — `category` 0..4（通用 / 搜索 / 后端与 GPU / 日志 / 高级）：通用中的主题分段 →
`backend.dark`；语言分段 → `backend.setLocale`；搜索只读；GPU 预览开关 → `backend.gpuEnabled`（运行中禁用）；
「恢复默认设置」→ `backend.resetPreferences()` + toast；其余为只读/占位。详见 [USAGE](USAGE.md#6-设置页)。

### 8.5 弹层（overlays）

| 弹层 | 文件 | 真实/占位 | 数据来源 / 行为 |
|---|---|---|---|
| 帮助与快速开始 | `HelpOverlay.qml` | 说明性 | 静态说明（三步、v0.2 能力、可信度、隐私、快捷键）；F1 / 侧栏打开 |
| 关于 WitchFinder | `AboutOverlay.qml` | 说明性 | 版本 / 许可 / 算法参考 / UI 来源 / 仓库；「打开 GitHub 仓库」→ `backend.openUrl(...)` |
| 检查更新 | `UpdateOverlay.qml` | **真实（仅 GitHub）** | `backend.updateState/updateMessage/latestVersion/releaseUrl`；「检查更新」→ `backend.checkForUpdates()`；「打开发布页」「查看新版本」→ 系统浏览器 |
| GPU 与硬件加速 | `GpuOverlay.qml` | 状态说明 + 预览开关 | `backend.gpuEnabled`（持久化预览）、`gpuAvailable`/`searchUsesGpu`=false、`hardwareThreads`/`threadCount`/`cpuPercent`/`gpuPercent`/`ramPercent`、搜索状态；规划路线说明 |
| 低 Y 条件说明 | `LowYConditionOverlay.qml` | 说明性 | 门槛、公式、不包含项、11 点误差、规划中项；纯静态 |
| 更多选项 | `MoreOptionsOverlay.qml` | 只读预览 | 版本 26.3 / 普通世界 / 地形估算 / `threadCount` 线程（自动）/ 区域 −512…511 / 全部 / Java；均带「规划中」徽标 |
| 验证候选 | `ValidateCandidateOverlay.qml` | 预览 | `setCandidate(seed, hit)` 带入表单；`primaryEnabled:false`；不调用任何后端 |

`AppModal` 统一遮罩 / 卡片 / `Esc` 关闭 / 点击遮罩关闭；`ChatToast` 用于「已复制 /tp」「已恢复默认设置」「范围预设规划中」「导入 TXT · 规划中」等短提示。

### 8.6 活动栏（`ActivityDock.qml`）

- 状态：`expanded`、`tab`（0 进度 / 1 反馈 / 2 日志 / 3 命令终端）、`transcript`、`history`、`historyIndex`、
  `progressFollow`；高度动画 220 ms；`z:80`。
- 进度（真实）：运行中显示实时条（`正在搜索 xx.x% · 已扫描 a / b · mm:ss`，`cancelling` → `正在停止…`）；
  `backend.progressLog` 按行倒序显示（`refreshProgress`）；空时提示「搜索开始后，这里会显示累积进度。」。
- 反馈 / 日志：占位文本（`feedbackLog` / `logText` 当前恒为空）。
- 命令终端（真实基础命令）：初始 `transcript = backend.terminalBuffer`（「WitchFinder 命令终端（预览）…」）。
  `runLine()`：去空白、加入历史、`backend.runCommand(line)`、`appendOutput`（`__CLEAR__` 清屏）、清空输入。
  `Keys.onPressed`：`Tab` → `backend.completeCommand(text, cursor)` 并替换首个候选项；`↑/↓` 历史；`Enter`（`onAccepted`）执行。
- 命令实现在 `QmlBridge::runCommand`（见 §8.2 / [USAGE](USAGE.md#84-命令终端预览标签但基础命令真实可用)）：
  `help`、`status`、`version`、`seed <值>`、`start`、`cancel`、`clear`、`theme <light|dark>`、`language <locale>`；
  未知命令有提示。`completeCommand` 对命令名、`theme` 参数（light/dark）、`language` 参数（locales）补全。
  `clear` 在运行中拒绝；`start` 复用 `startBlockReason` 并返回对应原因；`seed` 调 `setSeed`。

### 8.7 地图（`MapPanel.qml`）

- 自绘 `Canvas`（Qt Quick Canvas，非 OpenGL 专用），深紫画布、搜索范围方框、网格、坐标刻度、中心/原点标记、命中点、
  选中高亮、运行中扫描进度；固定范围边长 524,288 方块，`zoom ∈ [1,16]`，`centerX/Z` 平移并 clamp。
- 交互：滚轮缩放（1.2× 步进）；放大后拖动平移（`panByPixels`）；点击命中点 → `hitClicked(index)` → 父页
  `selectFromMap(index)`（仅选中；不复制）；`resetView()`（适配）、`focusHits()`（按命中分布自动取景，最小 spread
  9000、zoom clamp）；`hitIndexAt` 的命中半径 15 px；`+`/`−`/「聚焦命中」按钮在组件内。
- 父页在首次出现结果时自动 `focusHits()`，运行开始时 `resetView()`；无结果时 `resetView()`。
- 空态文案由 `emptyHintText`（父页 `mapEmptyHint()`）与内部 `emptyHint()`（运行中扫描百分比 / 停止 / 模式）合成。
- 地图点击只选中，不复制；复制仅在结果行或「复制 /tp」按钮。

### 8.8 侧栏硬件面板与 `ResourceMonitor`

- `HardwareActivityPanel.qml`：CPU 风扇/热浪动画（`Canvas` + 16 ms 定时器）、CPU / GPU 开关（点击切
  `backend.gpuEnabled`；运行中禁用）、状态文案：运行中「CPU 计算中 / 搜索使用 CPU · GPU 尚未接入 / 搜索中 · 模式已锁定为 CPU」；
  空闲且 GPU 预览开「GPU 预览 · 评估中 / OpenCL 尚未接入 · 仅界面预览」；否则「CPU 模式 / 使用 CPU 搜索 · 空闲」。
- `ResourceMonitor`（Windows，`GetSystemTimes` 计算 CPU 整机占用；`GlobalMemoryStatusEx` 内存；PDH
  `\GPU Engine(*)\Utilization Percentage` 聚合 GPU 引擎占用，失败则 `-1`）：`sample()` 由 `QmlBridge` 的 1000 ms
  定时器调用；`QmlBridge` 计算 `cpuPercent/gpuPercent/ramPercent`（不可用 → `—`）与 `resourceText`
  （`CPU x% · GPU y% · RAM z%`，初始化 `CPU — · GPU — · RAM —`）。
- **GPU 读数只是系统级采样**，与搜索无关；`gpuAvailable`/`searchUsesGpu` 恒 false，搜索永远 CPU。
- 非 Windows 平台 `ResourceMonitor` 返回不可用值（v0.2 仅 Windows 交付）。

### 8.9 检查更新（`QmlBridge::checkForUpdates` / `applyUpdateReply`）

- 触发：设置/侧栏「检查更新」弹层主按钮（或 QA 环境变量）；`updateInFlight_` 防重入。
- `QNetworkAccessManager::get(https://api.github.com/repos/PillerBean/WitchFinder/releases/latest)`；
  请求头 `User-Agent: WitchFinder/0.2.0`、`Accept: application/vnd.github+json`。
- 结果：HTTP 200 → 读 `tag_name`、`html_url`；`versionGreater(tag, kAppVersion)` → `available`，否则 `upToDate`；
  缺 `tag_name` → `error`；HTTP 404 → `noRelease`（`releaseUrl` 设为 releases 页）；其它 / 网络错误 → `error` +
  `updateMessage`（`errorString`，空则 `HTTP n`），`releaseUrl` 设为 releases 页。
- 不自动下载、不自动安装、不后台轮询；「查看新版本 / 打开发布页」经 `openUrl`（仅允许 `http`/`https` 且有 host）
  → `QDesktopServices::openUrl` 打开系统浏览器。
- 这是除外部链接外**唯一**的网络访问；不使用其它更新源、不发送个人信息。
- **已实测**：当前仓库尚无 Release → API 返回 404 → `updateState="noRelease"`，界面显示「GitHub 上暂无 Release」并给出「打开发布页」；发布 Release 后按 `tag_name` 显示 `upToDate` / `available`。

### 8.10 持久化、隐私与关闭行为

- `QSettings("PillerBean", "WitchFinder")`：`ui/theme`（`"light"`/`"dark"`，默认 light）、`ui/language`（locale；启动时若
  已保存且不同于系统语言则加载）、`preview/gpuEnabled`（bool，默认 false）。不保存种子、结果、历史、窗口几何、日志。
- 重置：`resetPreferences()` = `setDark(false)` + `setGpuEnabled(false)` + 加载系统语言（并保存）→ 不触碰 `hits_`/
  `running_`/`job_`。
- 无遥测、无账号、无云、无日志文件；搜索离线；偏好只通过 `QSettings` 写入当前用户级设置（Windows 下为注册表；
  应用不直接操作注册表，也不写日志或缓存文件）。
- 关闭窗口：`Main.qml onClosing → backend.shutdown()`（运行中 `requestCancel()` + `wait()`，phase→cancelled）；
  应用退出 `aboutToQuit` 再调 `shutdown()`；`QmlBridge` 析构也停止定时器并取消/join；`SearchJob` 析构同样取消/join。
  因此不会残留后台搜索线程。
- Windows 退出规避见 §8.1（`app.exec()` 正常返回且检测到 `amdihk64.dll` 时 `fflush` + `TerminateProcess(rc)`；
  不影响 QSettings / 搜索收尾）。

### 8.11 诚实占位：真实 / 预览的边界

| 边界 | 实现 |
|---|---|
| 基岩版 | `platform_==1` → `startBlockReason()=="bedrock"`；`canStart()==false`；`start()` 只设错误/返回，不调用 `SearchJob`；`SearchPage` 隐藏/替换结果（`activeHits=[]`）；地图/空态显示基岩版预览文案；种子列表平台仅页面局部状态 |
| 农场规划 | `mode_==1` → `startBlockReason()=="farmMode"`；`activeHits=[]`；地图不显示命中；结果空态「农场规划尚未接入」；可「返回低 Y 查找」 |
| 更多版本/世界类型/精度/线程/范围/结果数 | 无 `SearchConfig` 写入路径；`version()` 恒 `"26.3"`；`threshold()`/边界常量；「更多选项」只读；预设点击仅 toast |
| 种子列表批量 | `SeedsPage` 不引用 `backend`；计数仅本地 JS；导入仅 toast；开始/导出禁用；无结果 |
| 验证 / 农场列 | 结果行 `验证` 固定「估算」、`农场` 固定 `—`；详情条写明「真实生成：未验证（规划中）· 农场评分：未接入」；验证弹层 `primaryEnabled:false` |
| 反馈 / 日志 | `feedbackLog_` / `logText_` 不写入；标签展示占位文本；设置 → 日志只读 |
| GPU / OpenCL | `gpuAvailable()`/`searchUsesGpu()`/`gpuProbing()` 恒 false；`gpuEnabled_` 仅 QSettings 预览状态并驱动侧栏动画；无 OpenCL 调用 |
| 检查更新 | 真实网络（用户触发）；只读状态；不下载/不安装；无后台轮询 |
| 反馈/命令终端 | 终端仅基础命令；不是任务脚本/队列引擎；输出不持久化 |

原则：占位入口不产生虚构的命中、评分、日志、验证或更新状态；所有预览都有文字徽标/说明，并且不触发
`runSearch`、不修改结果、不联网（除检查更新/外部链接）。

## 9. 外部 i18n 与源文案管线

- **源文案设计**：中文源文本直接作为 key。QML 用 `qsTranslate("WitchFinder", "…")`，C++ `QmlBridge` 用
  `I18n::t("…")`；Qt context 固定为 `WitchFinder`。kAppVersion 等非翻译文本保持英文/代码常量。
- **规模**：从 QML 的 `qsTranslate("WitchFinder", …)` 与 `qml_bridge.cpp` 的 `I18n::t(…)` 统一提取，最终 **468 条**
  唯一源文案（以 `i18n/*.ts` 与 `scripts/i18n_extract.py` 的输出为准；不按文件硬拆数字）。
- **管线**（`scripts/i18n_extract.py`）：
  1. 扫描 `src/ui/qml/**/*.qml` 的 `qsTranslate("WitchFinder", …)`（含转义/unquote）与 `qml_bridge.cpp` 的 `I18n::t("…")`；
  2. 读 `scripts/i18n/translations.json`（`{源: {en, zh_TW}}`）；对缺失项尝试用同作者 SlimeFinder 的 QML 词典精确匹配
     （占位符一致时）预填；
  3. `--inventory`：写回 authoring 文件并输出当前 `sources` 数与缺失清单（历史清单曾显示 en / zh_TW 各缺 398；翻译现已全部补齐；UI 冻结后语言名改为字面不翻译，最终 468 条）；
  4. `--build`：要求 en / zh_TW 无缺失且 `%1..%n` 占位符一致，生成 `i18n/zh_CN.ts`（译文=源）、`zh_TW.ts`、`en.ts`；
     `zh_CN` 与源语言相同（sourcelanguage="zh_CN"）。
- **构建**：`cmake/QmlUi.cmake` glob `i18n/*.ts` → `Qt6::lrelease` → `build/i18n/<locale>.qm`（`witchfinder_i18n`）→
  GUI 后置复制到 exe 旁 `i18n/`。`.qm` **不进入** exe 或 QML 模块；QML 文件本身编译进 exe（源文案为 key）。
- **运行期**：`I18n::initialize()` 按 `QLocale::system().name()` 映射（`zh_TW`/`zh_HK`/`zh_MO`→`zh_TW`；其它 `zh*`→`zh_CN`；
  其余→`en`），首选失败回退 `en`；`QmlBridge` 构造时若 `ui/language` 已保存且不同于当前 locale 则 `I18n::load(saved)`。
  查找路径：`applicationDirPath()/i18n` 及向上最多 5 层父目录（共 6 个位置）+ 当前工作目录 `i18n`；取第一个存在且
  加载成功的 `.qm`。`QTranslator` 装入 `QGuiApplication`；Qt 6.11 下需由 `main.cpp` 连接
  `QmlBridge::localeChanged → QQmlEngine::retranslate()` 来重算整窗 `qsTranslate` 绑定（已实测 zh_CN → en 整窗重译）。
- **切换**：`QmlBridge::setLocale(locale)`：locale 不在 `availableLocales()` 或 `I18n::load` 失败 →
  `errorKind="translation"`、发 `localeChanged`（QML 回读 `backend.locale` 并回滚分段）、返回 false；成功 →
  写 `ui/language`、清 translation 错误、发 `localeChanged`/`stateChanged`。主题/结果/搜索状态不变。
- **缺失/故障**：启动时一个 `.qm` 都找不到 → `QTranslator` 为空，`qsTranslate` 返回中文源 key（界面显示中文源文本而非
  空白）；设置页语言分段据 `backend.locale` 显示。加载失败提示「界面语言加载失败：已保留当前语言。」。
- **完成状态**：`i18n/{zh_CN,zh_TW,en}.ts` 各 **468 条**（UI 冻结后语言名称改为字面不翻译，最终 468；英文 / 繁中仍全量）；
  `translations.json` 全量 en / zh_TW；`.qm` 已生成并外部加载；英文 / 繁體中文界面与运行时切换（`QQmlEngine::retranslate`）
  已实机验证。`tests/test_i18n.ps1` + `tests/i18n_probe/`（独立 Qt6::Core 探针，
  链接产品 `src/ui/i18n.cpp`）用于 key 覆盖 / 占位符 / lrelease / 外部 .qm 加载 / exe 不内嵌译文等检查；v0.2 的
  全量校验由 QA 完成（`I18N TESTS PASSED (25 checks)`；QML 532 处 + C++ 32 处 literal；三语 468 keys probe 0 mismatch；
  见 QA 报告 §16）。v0.1 的 39-key 记录属于历史。

## 10. 构建、运行、打包

- 本地：`powershell -ExecutionPolicy Bypass -File scripts\build.ps1`（或手动 CMake，见 README）；产物在
  `build\bin\Release\`：`WitchFinder.exe`、`witchfinder_tests.exe`、`i18n\*.qm`、`WitchFinder\`（QML 元数据）、Qt 运行库。
- 打包：`scripts\package.ps1`：复制 exe → 复制 `build\WitchFinder`（QML 模块元数据）→ `windeployqt --release
  --no-translations --qmldir src/ui/qml`（Qt DLL、QML 模块、插件）→ 复制 `i18n\*.qm` → 复制 VC 运行库（能找到时）→
  复制 README/LICENSE/CHANGELOG/THIRD_PARTY_NOTICES/docs/USAGE.md/licenses → `dist\WitchFinder\` +
  `dist\WitchFinder-v0.2.0-win64.zip`。`dist/`、`build*/` 被 `.gitignore` 忽略。
- CI：未启用（见 §4）；示例仅核心构建 + CTest，不含 Qt/QML。
- QA 脚本：`tests/test_i18n.ps1`、`benchmarks/benchmark.ps1`（默认使用 `build-qa` 下的 `witchfinder_tests.exe`；可传 `-Exe`）。
  v0.2 的实测/回归以更新后的 [qa-report.md](qa-report.md) 为准；v0.1 历史数据见 §12。

## 11. 可复现性

- **核心固定输入**：26.3、普通世界、区域 −512…511、阈值 −40、估算算法/排序为源码常量；UI 不暴露可变搜索项；
  无随机源（除用户输入种子）。
- **核心确定性**：全序排序 `(approxY, x, z)`；与线程数/调度无关；`elapsedSeconds` 不参与排序；`SearchConfig`
  不含 platform/mode（仅 QmlBridge 拦截）。
- **UI 状态**：主题/语言/GPU 预览开关由 QSettings 持久化；结果不持久化；不同机器初始状态可能不同（系统语言、
  已保存设置）；可用 §8.1 的 QA 环境变量复现截图状态。
- **网络**：仅检查更新与外部链接；结果依赖 GitHub 当时状态（实测当前无 Release → `noRelease`），不参与搜索。
- **工具链**：v0.1/v0.2 验证环境 Windows 11 x64、VS 18 2026（cl 19.51.36257）、CMake 4.3.1、Qt 6.11.2 msvc2022_64；
  `/fp:precise`；换编译器/浮点选项不保证逐位一致。QML 渲染/DPI/显卡驱动可能影响截图观感，不影响搜索数据。
- **未实现**：搜索快照 JSON、结构化日志、结果哈希、失败案例库；QA 基准脚本 `benchmarks/benchmark.ps1` 存在，
  v0.2 数值见 QA 报告 §15。

## 12. 性能与 QA 状态

- v0.2 的核心搜索路径、线程模型与估算算法未变；没有理由声称 v0.2 比 v0.1 更快或更准。GUI 新增开销：QML 渲染、
  80 ms 轮询、1 s 资源采样（CPU/RAM/PDH GPU）；这些不参与搜索判定，但会占用少量 CPU。
- **v0.2 的回归 / i18n / 打包 / 性能见 [qa-report.md](qa-report.md) 第二部分（§12–§22）**；本文件仅做摘要。
- **v0.2 QA 摘要（细节以 QA 报告为准）**：核心回归两次通过（392–400 项断言，随条件断言浮动；CTest 1/1，1.09 s）；
  默认范围 12 线程 4.750–4.855 s（中位 4.834 s）、无命中种子中位 4.355 s、1 区域 0.002–0.003 s（§15）；三语 468 条
  i18n 全量通过（§16）；**UI 33 场景 / 235 checks 全 PASS**（AMD 规避后 build 13:25:25），最终 build 13:34:25
  （仅 `Field.qml` Enter-only / B8 修复）的最终 zip 独立解压复跑 6 场景 **45 checks 全 PASS**；静态审阅 45 checks；
  修复前 1 次 `settings` 退出期 `0xC0000005`（WER 指 AMD 驱动 `amdihk64.dll_unloaded`；截图完成、stderr 空）
  已由 §8.1 规避；不保证其它第三方钩子 / 驱动，不宣称所有机器 / 重复启动 100% 稳定。最终 zip 独立解压复跑 6 场景
  45 checks 全 PASS；zip 附件 / 校验值与文档一致性以 QA §18 为准。QA 结论：覆盖范围内无应用
  逻辑级阻断缺陷，**建议可按 v0.2.0 发布**。
- **v0.1 QA 历史（仅作参考，不是 v0.2 结论）**：修整后本机（Ryzen 5 5600 / 12 线程）默认范围 12 线程中位约
  5.12 s、无命中种子约 4.42 s、1 区域约 0.002–0.003 s；核心测试某次采样 394 项断言；11 点误差 8/10/11；i18n v0.1
  3×39 key。v0.1 修整包含：F1 非法种子清结果、F2 协调器即时唤醒、F3 异常安全、F4 int64/threads 校验、F5 语言
  回滚；详见 QA 报告 §4、§11。v0.2 继承这些核心/逻辑加固；QML 界面已由 v0.2 QA 验证（上述 §12–§22）。
- **v0.2 已确认的实机 / 截图验证（2026-12-17）**：CUA 不可用，改用 §8.1 的环境变量钩子 + 截图 + QA UI smoke；
  浅色初始、搜索中、完成态（种子 `-143551518615525778` → `15008 / −55 / −2784`；地图标记、复制 `/tp`、详情条、
  活动 pill）、英文 / 繁體中文界面与运行时整窗切换（`retranslate`）、检查更新（当前无 Release →「GitHub 上暂无 Release」）
  均已验证；最终 9 张截图由 Lead 从最终构建写入 `docs/images/`（1280×860）。

## 13. 验证与测试

- `tests/test_core.cpp` → `witchfinder_tests`（无 Qt），CTest `witchfinder_core_tests`：种子解析边界、配置校验 /
  `regionCount`（含极端边界）、结构位置与群系门、11 点近似误差、11 点单区域端到端、相邻区域无命中、小范围搜索、
  进度回调语义、1/4/12 线程一致性与排序、取消 / `SearchJob` 状态机 / 二次启动 / 析构取消、非法配置、v0.2
  `threads<0` 校验等。测试断言数随取消轮询次数略有浮动，不写死为固定值；v0.2 两次运行 392–400 项通过、CTest 1/1
  （1.09 s；见 QA 报告 §14）。
- `benchmarks/benchmark.ps1`：默认配置 3 次重复、无命中种子、线程一致性、扩展性、单区域等场景（v0.2 已更名目标）；
  v0.2 21 checks 全 PASS（§15）。
- `tests/test_ui_smoke.ps1`：QA 的 env 钩子 + 截图 UI 冒烟矩阵（无需 CUA）；**33 场景**（初始 / 运行 / 完成 / 无命中 /
  非法种子 / 基岩版 / 农场 / 种子列表 / 设置 / 7 个弹层 / 深色 / English / 繁中 / 活动栏 / 最小窗 / 运行时切换 /
  额外英文窄屏与 zh_TW 切换）；AMD 规避后 build 上 **33/33 exit 0、235 checks 全 PASS**；最终 zip 独立解压复跑
  6 场景 45 checks 全 PASS；结果与 AMD 驱动残余风险 / 规避见 QA 报告 §17–§19 与
  [verification.md](verification.md) §6.4。`tests/test_ui_static.ps1` 静态审阅 **45 checks** 全 PASS（§17.7）；
  QA 发现并在验收后修复 **B8**：`Field.qml` 由 TextInput `onEditingFinished`（失焦也触发）改为 `onAccepted`
  （仅 Enter/Return），种子失焦不再自动开始搜索（最终 build 13:34:25）。
- i18n：三语各 468 条已生成、`.qm` 外部加载、英文 / 繁中与运行时切换已实机验证；`tests/test_i18n.ps1` /
  `tests/i18n_probe/` 的 v0.2 全量回归通过（468×3、占位符 / probe / 不内嵌 / 外部 `.qm`；见 QA 报告与 §9）。
- 无官方 oracle / 真实生成对拍；无 GPU/OpenCL 验证；无批量/农场/验证实现可测；v0.2 回归见 QA 报告 v0.2 章节。
- 方法、11 点表、未验证项见 [verification.md](verification.md)。

## 14. 演进方向

- **准确性里程碑**：官方 26.3 真值源 → 逆向结构实际生成与结构高度 → 官方 oracle / 对拍 / 失败案例库；替换
  `WorldGenAdapter` 实现，保留现有接口与 UI。
- **接入占位**：基岩版、更多版本/世界类型/精度/线程/范围、批量种子与导入导出、农场评分/覆盖率/AFK、真实生成验证、
  结构化日志/反馈、更多语言。
- **性能/后端**：OpenCL 设备探测 → 内核移植 → 与 CPU 逐位对拍 → 可切换 GPU 后端；CPU 线程池优化。
- **工程化**：任务 JSON / 命令终端扩展、搜索快照、CI 启用（workflow scope）、自动更新评估。
- ADR：[0001 cubiomes 独立移植](adr/0001-cubiomes-algorithm-port.md)、[0002 MSVC + Qt 6 构建](adr/0002-msvc-qt6-build.md)、
  [0003 外部 i18n 与 UI 隔离](adr/0003-external-i18n-and-ui-isolation.md)、
  [0004 QML 紫色界面与诚实占位](adr/0004-qml-purple-ui-and-placeholders.md)。
