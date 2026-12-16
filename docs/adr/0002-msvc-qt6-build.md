# ADR 0002: v0.1 使用 MSVC + Qt 6.11.2 msvc2022_64

- 日期：2026-12-16
- 状态：已接受（v0.1）

## 背景

最初计划因直接编译 cubiomes 而选用 MinGW/Clang。随后确认 v0.1 仅做 cubiomes 的
等效移植，且本机没有 Clang/GCC/MSYS2，Qt 仅有 msvc2022_64 套件；用户同意改用
现成 MSVC + Qt 6.11.2。

## 决定

- v0.1 构建链：Visual Studio 2026 + MSVC C++20 + CMake + Qt 6.11.2 msvc2022_64。
- C++ 源码保持标准可移植（无 MSVC 专属扩展）；cubiomes 移植模块的 MSVC 兼容改动
  单独记录在 `PORT_NOTES.md`。
- 后续若恢复 MinGW/Clang 要求，可替换工具链与构建脚本，不改动架构边界。

## 后果

- 优点：无需补装工具链，能立即开发；Qt 版本现成；调试方便。
- 风险：GitHub Actions `windows-latest` 的 VS 版本与本地不同；CI 需装 Qt 或仅跑核心。
