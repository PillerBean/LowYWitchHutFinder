# ADR 0001: 以 cubiomes 做独立等效移植，而非直接依赖

- 日期：2026-12-16（v0.1 决定）；2026-12-17 复核并延续至 v0.2 / v0.3
- 状态：已接受（v0.1 起；v0.2 延续）；**v0.3 修订 / 扩展见 ADR 0005（多版本 / 范围 / 地图与 Java 早退）、
  ADR 0006（Bedrock 独立端口与 DLL）、ADR 0007（C++ 为主与 Java 端口改 `.cpp`）**

## 背景

用户要求以 cubiomes 作为地形算法参考，同时强调“尽量独自开发，不基于现有同类查找器做二次开发”；
v0.1 以“参考现成 cubiomes 将就过渡（等效移植）”起步，准确性问题留待后续版本逆向官方游戏解决。
cubiomes 上游对 MSVC 支持有限，本机 Qt 6.11.2 仅提供 `msvc2022_64` 套件。v0.2 的主要变化是
界面（Qt Widgets → QML）、改名与占位功能；**搜索/估算核心不改**，因此本 ADR 继续有效。

## 决定

1. 不把 cubiomes 作为构建/运行时依赖；不在 CMake 中编译或链接 `reference/cubiomes`。
2. 在 `src/core/worldgen/cubiomes_port/` 保留一个自适应、可编译的 cubiomes 子集（C 源，MIT 许可并保留
   版权与出处），用于 26.3 的群系、结构位置与 1.18+ 地形噪声；通过 `CubiomesWorldGen` 封装为
   `WorldGenAdapter`。v0.2 仅将命名空间 `lywh` 改为 `witchfinder`，算法与常量不变。
3. 仅移植实际使用的模块；不编译 features/loot/quadbase 等无关模块。
4. 为 MSVC 做最小兼容改动（VLA 改堆/固定数组、`rng.h` 的 popcount 兼容），并在 `PORT_NOTES.md` 中逐条记录。
5. 固定参考版本：`xpple/cubiomes` commit `d7321b4892b59efb08a704c233a8e34c44207bc9`，作为只读 submodule
   放于 `reference/cubiomes`；clone 时不需要初始化即可构建。
6. 精度定位保持不变：`approxY` 是按朝向 footprint（7×9 / 9×7，63 列）的地形噪声平均地表高度，`sum / 63`
   向零取整；不含 carver/含水层/真实结构 piece；不保证真实生成；无精度或性能提升声明。

## 后果

- 优点：MSVC + 现有 Qt 可构建；无外部 cubiomes 运行时依赖；`WorldGenAdapter` 使后续准确性里程碑可替换
  实现而不改 UI / app / 搜索逻辑；v0.2 QML 重构无需触碰核心。
- 风险 / 限制：移植子集仍需维护；cubiomes 不是官方生成的精确复刻（v0.1/v0.2 已知）；11 个公开参考点中
  8 个一致、10 个在 ±1 格内、1 个偏差 −9 格；没有官方 26.3 oracle 或真实生成对拍。
- 许可：cubiomes MIT 允许；须保留版权/许可声明，见 `THIRD_PARTY_NOTICES.md` 与
  `reference/cubiomes/LICENSE`、`licenses/cubiomes-MIT.txt`。
- 验证：`tests/test_core.cpp`（`witchfinder_tests`）继续断言 11 点位置/群系/估算与 `(15008,-2784)` 端到端；
  v0.2 的 QA 结果见 `docs/qa-report.md` 第二部分（§12–§22；核心精度与 v0.1 一致）。

## v0.3 复核（2026-12-17）

- Java 端口继续独立移植（MIT），但源文件由 `.c` 改为 `.cpp` 按 C++20 编译（ADR 0007）；`reference/cubiomes` 仍只读、不构建。
- 版本表扩展为 7 个 Java 组（`26.4` 默认），见 ADR 0005；`estimateFrameY` 改为只采样 footprint 列并增加早退（结果逐位一致），
  精度声明不变（无官方 26.4 oracle；11 点 exact 8/11、#11 −9）。
- 新增 Bedrock 世界生成：另一份独立 MIT 端口 cubiomes-bedrock，隔离为 `WitchFinderBedrock.dll`，见 ADR 0006。

## v0.3.1 复核（2026-12-17 晚）

- Java 低 Y 分两条档：cubiomes 端口仍服务 **近似档**（26.4 默认 / 1.21.4 / 1.21–1.21.3）；**4 个版本组**（26.3 / 26.2 / 1.21.6–26.1.2 / 1.21.5）
  新增 MIT **LowYSwampHutFinderBase 2.0.3 精确档**（原样 vendored，ADR 0008）。独立移植 / 不链接外部运行时依赖的原则不变；两条来源均为 MIT 并保留署名。
- 精确档不是「cubiomes 被替换」；cubiomes 仍是近似档与 Bedrock 之外 Java 地图 / 群系的基础；`reference/cubiomes` 仍只读、不构建。
