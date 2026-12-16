# cubiomes_port — v0.1 本地移植说明

这是 `WorldGenAdapter` 在 v0.1 使用的 cubiomes 算法子集，**独立编译进本项目**，
不链接 `reference/cubiomes` submodule。它只覆盖本阶段需要的能力：

- 26.3 Java 普通世界的多噪声群系生成（`biomes` / `biomenoise` / `generator` /
  `layers` / `noise` / `tables` / `sin` / `xrms` / `rng`）；
- 1.18+ 地形噪声与列高度采样（`terrainnoise`）。

v0.1 **不包含**：carver 后处理、结构 piece/朝向、含水层、feature/loot、quadbase、
强出生点、其它结构、其它版本/世界预设。

## 来源

- 仓库：<https://github.com/xpple/cubiomes>
- 固定 commit：`d7321b4892b59efb08a704c233a8e34c44207bc9` (2026-12-03)
- 许可证：MIT（见同目录 `LICENSE`，Copyright (c) 2020 Cubitect；fork 维护者保留 MIT）
- 只读完整源码保存在 submodule `reference/cubiomes`，不参与构建。

## 相对于上游的本地修改（仅 MSVC/裁剪所需，不含算法改动）

1. `rng.h`：把 `__builtin_popcountll` 替换为可移植的 `slime_popcountll` helper
   （沿用 SlimeFinder 3.14.1 对该头的 MSVC 补丁思路）；新增 `<stddef.h>`。
2. `terrainnoise.c`：`generateRegion()` 中的可变长数组 / 运行期长度二维数组改为
   线性分配的堆缓冲（`blocks2` 指针 + `ncol` 行跨度），以便 MSVC C11 编译；数值计算不变。
3. 未复制 `carver.c`、`finders.c`、`util.c`、features/loot/quadbase 等无关模块。
4. 结构位置与群系门在 `src/core/worldgen/cubiomes_adapter.cpp` 中按上游内联算法
   （`getFeatureChunkInRegion` / `getFeaturePos` 与 26.3 `Swamp_Hut` 的群系检查）
   做 C++ 等价实现，避免编译庞大的 `finders.c`。

## 编译

作为 C11 编译（`/fp:precise /source-charset:utf-8`，禁用多线程编译时的 FP 重结合）。
不启用 `/fp:fast`。

## 后续

准确性里程碑会把该目录替换为基于官方 26.3 逆向的精确实现（或扩展/替换
`WorldGenAdapter` 后端），不需要 UI 改动。若继续使用 cubiomes 代码，请保持此处的
版权/许可声明和固定 commit 记录。
