# LowYWitchHutFinder · 低 Y 女巫小屋查找器

面向 Minecraft Java Edition 的低 Y 女巫小屋查找器。当前是 **v0.1 开发中**版本：
先交付“填写种子 → 开始搜索 → 得到按估算低 Y 排序的结果”的最小闭环。

> **v0.1 的准确度声明**
> 第一版按“准确性追求靠后”的约定，只做 cubiomes 算法的独立等效移植，用来快速过渡；
> 结果里的 Y 是 **9×9 footprint 的估算地形高度**，不是正式版追求的游戏实际结构框架最低 Y，
> 也不保证每个候选都能在游戏里成功生成。正式准确度里程碑会以官方 26.3 为真值进行逆向与对拍。

## v0.1 范围

- Minecraft Java **26.3**，**普通世界**。
- 输入种子 → 开始 → 完成；输出范围内估算 Y 足够低的女巫小屋候选，按估算 Y 升序。
- 最小 Qt 桌面界面（不追求完整工作台功能）。
- 不做：批量、条件反推、其它版本/世界预设、农场评分、命令终端、失败案例 UI、OpenCL。
- 架构已按后续目标预留：UI 与功能隔离、外部语言文件、`WorldGenAdapter`、搜索/排序/排序模型分层。

## 目录结构

```text
src/core/worldgen/     WorldGenAdapter 接口 + cubiomes 等效移植适配器
src/core/search/       范围枚举、线程、进度/取消、低 Y 过滤与排序
src/core/model/        纯 C++ 数据模型
src/app/               用例/后台任务层（无 Qt 类型）
src/ui/                Qt 6 Widgets 界面
i18n/                  外部 Qt 翻译源文件（.ts）与运行期 .qm
reference/cubiomes/    只读算法参考 submodule（固定 commit，不参与构建）
tests/                 核心单测与集成测试
docs/                  需求、架构、ADR、验证
```

依赖方向：`ui → app → core`。`core`、`app` 不包含 Qt 头文件；UI 不直接调用世界生成代码。
所有用户可见文字走外部翻译文件，不硬编码在 UI 中。

## 构建（Windows + MSVC + Qt 6）

环境：Windows 10/11 x64、Visual Studio（MSVC C++20）、CMake ≥ 3.21、Qt 6.11.2
`msvc2022_64`。

```powershell
$cmake = 'C:\Program Files\CMake\bin\cmake.exe'
& $cmake -S . -B build -G "Visual Studio 18 2026" -A x64
& $cmake --build build --config Release --parallel
```

- 可执行文件：`build\bin\Release\LowYWitchHutFinder.exe`
- 核心测试：`build\bin\Release\lywh_tests.exe`
- 运行时请保证 `i18n\` 目录与可执行文件相邻（或位于仓库根目录），以便加载外部 `.qm`。

详细构建与打包说明见 `docs/USAGE.md`（完成后补充）。

## 准确度与验证路线

- v0.1：cubiomes 算法等效移植；已知公开低 Y 测试点作为近似正确性的回归参考，详见 `docs/verification.md`。
- 后续：逆向官方 26.3 世界生成，建立官方游戏 oracle；验证“真实生成 + 实际结构框架最低 Y”；若精确全图耗时过长，再提供平衡档。

## 许可

本项目原创代码采用 **PolyForm Noncommercial License 1.0.0**，见 [LICENSE](LICENSE)。
第三方组件见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。算法移植来源：MIT 许可的
[xpple/cubiomes](https://github.com/xpple/cubiomes)，固定 commit
`d7321b4892b59efb08a704c233a8e34c44207bc9`。

## 当前状态

开发中。v0.1 交付后此 README 会补充截图、实际性能与验证数据。
