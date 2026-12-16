# ADR 0001: 以 cubiomes 做独立等效移植，而非直接依赖

- 日期：2026-12-16
- 状态：已接受（v0.1）

## 背景

用户最终要求以 cubiomes 作为地形算法参考，同时强调“尽量独自开发，不基于现有同类
查找器做二次开发”，后确认 v0.1 可以“参考现成 cubiomes 将就过渡（等效移植）”，
准确性问题留待后续版本逆向官方游戏解决。cubiomes 上游对 MSVC 支持有限，而本机
Qt 6.11.2 仅提供 msvc2022_64 套件。

## 决定

1. 不把 cubiomes 作为构建/运行时依赖；不在 CMake 中编译或链接 `reference/cubiomes`。
2. 在 `src/core/worldgen/cubiomes_port/` 保留一个自适应、可编译的 cubiomes 子集（C 源，
   MIT 许可并保留版权），用于 26.3 的群系、结构位置与 1.18+ 地形噪声；通过
   `CubiomesWorldGen` 封装为 `WorldGenAdapter`。
3. 仅移植实际使用的模块；不编译 features/loot/quadbase 等无关模块。
4. 为 MSVC 做最小兼容改动（VLA 改堆/固定数组、`rng.h` 的 popcount 兼容），并在
   `PORT_NOTES.md` 中逐条记录。
5. 固定参考版本：`xpple/cubiomes` commit `d7321b4892b59efb08a704c233a8e34c44207bc9`，
   作为只读 submodule 放于 `reference/cubiomes`。

## 后果

- 优点：MSVC + 现有 Qt 可构建；无外部 arag 依赖；后续可替换适配器。
- 风险：移植子集仍需维护；cubiomes 并非官方生成的精确复刻（v0.1 已知）。
- 许可：cubiomes MIT 允许；须保留版权/许可声明，见 `THIRD_PARTY_NOTICES.md` 与
  `reference/cubiomes/LICENSE`、`licenses/cubiomes-MIT.txt`。
