# ADR 0002: Windows 构建链 —— MSVC + CMake + Qt 6.11.2（v0.2 起含 Qt Quick/QML）

- 日期：2026-12-16（v0.1 决定）；2026-12-17 修订（v0.2 QML / v0.3 Bedrock DLL + C++ 端口）
- 状态：已接受（v0.1 起；v0.2 更新）；**v0.3 延续并新增 `WitchFinderBedrock.dll` 目标（ADR 0006）与
  Java 端口 C++20 编译（ADR 0007）**

## 背景

v0.1 因 cubiomes 等效移植与现成 Qt 套件，采用 MSVC + Qt 6.11.2 `msvc2022_64`（原计划因直接编译 cubiomes
考虑 MinGW/Clang，后放弃）。v0.2 将界面改为 Qt Quick / QML（照搬同作者 SlimeFinder 的 QML 布局），因此
构建链在原有 C++20 核心之外新增 Qt Quick、Quick Controls 2、Quick Layouts、Svg、Network 与 QML 模块
部署；v0.1/v0.2 的本机环境仍是 VS 18 2026 + Qt 6.11.2 `msvc2022_64`，继续沿用。

## 决定

1. 构建链：**Visual Studio 18 2026 / MSVC C++20（cl 19.51.36257）+ CMake ≥ 3.21（实测 4.3.1）+
   Qt 6.11.2 `msvc2022_64`**；Windows 10/11 x64。
2. v0.2 GUI 目标为 `WitchFinderApp`（输出 `WitchFinder.exe`），链接 Qt6 **Quick / QuickControls2 /
   QuickLayouts / Svg / Network / Gui**，需要 `Qt6::LinguistTools` 的 `lrelease`；核心/测试目标不链接 Qt。
3. QML 通过 `cmake/QmlUi.cmake` 的 `qt_add_qml_module(... URI WitchFinder VERSION 1.0 ...)` 编入 exe 资源；
   其 `qmldir`/`qmltypes` 元数据由后置步骤（及 `scripts/package.ps1`）复制到 exe 旁 `WitchFinder/`；
   图标资源以 `qt_add_resources` 编入；外部 `.qm` 复制到 exe 旁 `i18n/`。
4. 构建选项：`WITCHFINDER_BUILD_GUI`（默认 ON）、`WITCHFINDER_BUILD_TESTS`（默认 ON）。只构建核心/测试
   （`-DWITCHFINDER_BUILD_GUI=OFF`）不需要 Qt；CI 示例即采用此方式。
5. 脚本：`scripts/build.ps1`（探测 CMake / VS 生成器 2026/2022/2019 / Qt；`-NoGui`、`-SkipTests`、`-QtPrefix`）
   与 `scripts/package.ps1`（`windeployqt --qmldir src/ui/qml`、`WitchFinder/` 元数据、`.qm`、VC 运行库、许可/文档）；
   以 **Windows PowerShell 5.1** 编写与验证；**PowerShell 7 未实测**。
6. C++ 源码保持标准可移植（无 MSVC 专属扩展，除编译选项 `/utf-8`、`/fp:precise` 等）；cubiomes 移植模块的
   MSVC 兼容改动单独记录在 `PORT_NOTES.md`。浮点仍用 `/fp:precise`（非 MSVC 的 port 用 `-ffp-contract=off`），
   不启用 `/fp:fast`。
7. `reference/cubiomes` 仍不参与构建；`tests/i18n_probe` 是独立 Qt6::Core 小工程（不进入产品 target）。
8. 后续若恢复 MinGW/Clang 或需要 Windows ARM64，可替换工具链与脚本；QML 模块可用性需另验证。

## 后果

- 优点：复用现有工具链（VS + Qt 6.11.2 msvc2022_64），QML 界面直接构建/部署；核心测试仍无需 Qt；与
  SlimeFinder 的 QML 组件/图标适配无需额外依赖。
- 风险：GitHub Actions `windows-latest` 的 VS 版本与本地不同，且当前 CI 示例只跑 core + tests（不装 Qt → 不构建
  QML UI）；`WitchFinder/` 元数据、Qt QML 运行库与插件必须随包分发；QML 版本/模块缺失会导致 `QML root failed
  to load`；PowerShell 7 未实测。
- 许可：Qt 6.11.2 以 LGPLv3 / GPLv3 / 商业许可提供；动态分发 Qt 库/QML 模块/插件，许可文本见
  `licenses/Qt-LGPLv3.txt`（含 `licenses/GPLv3.txt` 引用），详见 `THIRD_PARTY_NOTICES.md`。
- CI：工作流示例保存在 `scripts/github-actions-ci.yml.example`；**因推送 token 缺 `workflow` scope 尚未启用**。

## v0.3 复核（2026-12-17）

- 工具链不变：Windows 11 x64、Visual Studio 18 2026（cl 19.51.36257）、CMake 4.3.1、Qt 6.11.2 `msvc2022_64`。
- 新增 `cmake/Bedrock.cmake`：`WitchFinderBedrock` 以 **C11** 编译为共享库（`WitchFinderBedrock.dll`，只导出 `wf_bedrock_*`），
  放在 `bin\Release` 并复制到 exe / 测试旁；`witchfinder_core` 链接该 DLL 的导入库。
- Java `cubiomes_port` 源改为 `.cpp`，由 `CXX` 以 C++20 编译；`witchfinder_core` / 新代码仍为 C++20；Bedrock 上游 C 保持 C11（vendored）。
  CTest 由 1 个变为 **2 个**（`witchfinder_core_tests`、`witchfinder_bedrock_coverage_probe`）；`package.ps1` 复制 `WitchFinderBedrock.dll`。
- 仍为 Windows / MSVC 构建；PowerShell 5.1 验证，PS7 未实测；CI 仍未启用（示例会构建 core + tests + 两个 CTest）。

## v0.3.1 复核（2026-12-17 晚）

- 工具链不变（VS 18 2026 / CMake 4.3.1 / Qt 6.11.2）；`project(WitchFinder VERSION 0.3.1)`。
- 新增 `cmake/LowYSwampHut.cmake`：**`WitchFinderLowYSwampHut`** 静态 C11 库（17 个 upstream `.c`；MSVC `/W0 /fp:precise /source-charset:utf-8`；
  非 MSVC `-O2 -w -ffp-contract=off`）；只链入 `witchfinder_core`。`witchfinder_core` 现链接 Java 端口 + LowYSwampHut 静态库 + Bedrock DLL 导入库。
- CTest 仍 2 个，但覆盖增大：core **2479 checks**、probe **134 checks**；最终耗时：core 4.24 s、probe 5.73 s（CTest 4.19 + 5.73 = 9.93 s；QA §39–§53）。打包脚本输出 `WitchFinder-v0.3.1-win64.zip` 并复制
  `lowyswamphut-MIT.txt` / docs/images 13 张；exe 因静态链接 LowYSwampHut 增至约 4.90 MB。CI 仍仅示例（构建 core / tests / 两库 / 2 个 CTest）。
