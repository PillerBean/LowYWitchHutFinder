# 架构与目录约定

## 分层与依赖方向

```text
src/ui   (Qt 6 Widgets; 只负责显示与用户输入)
   ↓ 只依赖 app 的公共接口
src/app  (无 Qt 的用例/后台任务层: 启动、进度、取消、结果; 不包含世界生成数学)
   ↓
src/core (纯 C++20: 世界生成适配、搜索、低 Y 估算、排序、模型)
```

强制规则：

- `src/core/**`、`src/app/**` 不得 `#include <Q...>` 或依赖 Qt 宏/类型。
- `src/ui/**` 不得包含 `core/worldgen/**` 或 `core/search/**` 的内部头文件，只通过
  `app/search_job.h` 的公开接口/值类型使用功能。
- 错误以错误码/枚举穿过 app，由 UI 映射到外部翻译文件中的文案；核心不返回中文界面句子。
- 语言资源是外部文件：`i18n/<locale>.ts` 编译为运行期加载的 `i18n/<locale>.qm`，
  不把 `.qm` 嵌入可执行文件；所有用户可见 UI 文案使用翻译 key。

## 文件树

```text
CMakeLists.txt
README.md / LICENSE / THIRD_PARTY_NOTICES.md / CHANGELOG.md
docs/
  requirements.md
  architecture.md
  verification.md
  adr/
  images/
i18n/
  zh_CN.ts / zh_TW.ts / en.ts
src/
  main.cpp
  ui/
    main_window.h/.cpp       # 唯一窗口：种子、开始/停止、进度、结果表、语言切换
    i18n.h/.cpp              # 外部 .qm 加载/切换/按 key 翻译
  app/
    search_job.h/.cpp        # 后台搜索任务 + 线程安全进度/结果
  core/
    model/types.h            # SearchConfig / SearchHit / SearchProgress / SearchResult
    worldgen/
      world_gen_adapter.h    # 抽象接口
      cubiomes_adapter.h/.cpp
      cubiomes_port/         # 移植的 cubiomes 子集 (MIT, 有出处标注, 不供 UI 直接引用)
    search/
      search_engine.h/.cpp   # 范围枚举、多线程、进度、取消、低 Y 过滤/排序
    text/seed_parser.h/.cpp  # 种子字符串解析（可选）
reference/cubiomes/          # 固定 commit 的只读 submodule；不参与构建
tests/
  test_core.cpp              # 无 Qt；CMake target lywh_tests
scripts/
  build.ps1                  # 本地构建（含 i18n 编译/拷贝）
.github/workflows/ci.yml
```

## WorldGenAdapter

接口（`src/core/worldgen/world_gen_adapter.h`）只暴露与玩法相关的结果，不暴露 cubiomes 类型：

```cpp
struct StructurePosition { int x; int z; };

class WorldGenAdapter {
public:
    virtual ~WorldGenAdapter() = default;
    // 一个结构区域 (rx,rz) 内的候选小屋原点（方块坐标）
    virtual StructurePosition structurePosition(int regionX, int regionZ) const = 0;
    // 群系门：该候选是否位于沼泽（26.3 普通世界，chunk 中心采样）
    virtual bool isViableSwampHut(int x, int z) const = 0;
    // v0.1 近似低 Y：9×9 footprint 平均地表高度（向下取整）
    virtual int estimateFrameY(int x, int z) const = 0;
};
```

`CubiomesWorldGen` 在构造时以 seed 初始化。方法为 `const` 且不修改共享状态；搜索时每个
工作线程可以各自持有实例，避免任何跨线程可变状态假设。

### v0.1 算法

1. **候选位置**：使用 cubiomes 的 `Swamp_Hut` 结构配置（salt 14357620、spacing 32、
   separation 8）及 `getFeaturePos` 等效公式；区域 `(rx,rz)` → chunk → 方块原点。
2. **群系门**：对候选 chunk 中心（quart 坐标 `chunkX*4+2`, Y quart 79, `chunkZ*4+2`）
   采样 26.3 普通世界多噪声群系；仅保留 `swamp`（非红树林沼泽）。与 cubiomes
   `isViableStructurePos(Swamp_Hut, ...)` 的 26.3 行为等价。
3. **近似 Y**：使用 cubiomes 1.18+ 地形噪声（`TerrainNoise`）对覆盖 9×9 footprint 的
   区块生成高度（`generateRegion`，`flag=1` 取最高实心方块上方空气的 Y）；取 81 列平均并
   向零截断，作为“估算框架 Y”。不做 carver 后处理（v0.1 有意简化；已知低 Y 回归点
   在该简化下仍能命中，见 docs/verification.md）。
4. **筛选/排序**：估算 Y ≤ −40；按 (估算 Y, X, Z) 升序；同一输入完全可复现。
5. **搜索范围**：固定区域坐标 −1024…1023（2,097,152 个候选区域格）。

### 与目标版本的差距（必须如实告知）

v0.1 不是“绝对准确”的实现：

- 使用 cubiomes 的近似群系/结构逻辑，不检查实际生成时的全部地形/碰撞/淹没条件；
- 不做 carver、含水层、真实结构 piece 边界与朝向；
- 9×9 平均高度不是正式的“结构框架最低 Y”定义；
- 尚未用官方游戏 oracle 对拍。

这些均在后续“准确性里程碑”中用官方 26.3 逆向替换/校准；`WorldGenAdapter` 保证替换边界清晰。

## 搜索执行

- 区域枚举：外层 Z、内层 X；线程池按行分块（每线程领取若干行）。
- 每个区域：候选位置 → 群系门（廉价）→ 估算 Y（较贵，只对通过群系门的候选）→ 低 Y 过滤。
- 线程数：`min(hardware_concurrency, 任务上限)`；v0.1 默认使用全部逻辑 CPU。
- 进度：`processedRegions / totalRegions` 原子计数；已找到命中数原子计数。
- 取消：原子标志，工作线程在行/区域边界检查；搜索结果保留已完成部分。
- 结果：各线程局部向量合并后按 (Y, X, Z) 排序；保证与线程调度无关。
- 范围 `[-1024, 1023]` 共 4,198,401 个区域；已完成部分范围在取消时按实际 processed 处理。

## UI 交互（v0.1）

一个约 980×680 的深色窗口：

- 种子输入框（支持 −2^63 … 2^63−1）、`开始`、`停止`。
- 固定搜索配置说明（26.3、普通世界、区域 −1024…1023、估算 Y ≤ −40）。
- 进度条、百分比、已扫描区域数、命中数、运行状态。
- 结果表：序号、估算 Y、X、Z、`/tp` 命令；按估算 Y 升序。
- 语言切换（外部 `.qm`）；关于/说明用简短底部声明替代完整工作台。
- 启动时清空结果；再次搜索替换之前结果；运行中禁止修改种子；关闭窗口时取消并等待工作线程结束。

## 可复现性

- v0.1：固定版本/预设/范围/阈值；结果确定性排序；依赖 pinned cubiomes commit；CMake/编译器版本在 README 记录。
- 后续：搜索条件快照 JSON、结构化日志、失败案例库、结果哈希。
