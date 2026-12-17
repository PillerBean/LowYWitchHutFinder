# ADR 0007: C++20 主语言、Java 端口改 `.cpp` 与语言统计（v0.3）

- 日期：2026-12-17
- 状态：已接受（v0.3.0 预览版）
- 相关：[ADR 0001](0001-cubiomes-algorithm-port.md)、[ADR 0002](0002-msvc-qt6-build.md)、
  [ADR 0006](0006-bedrock-coverage-and-dll-isolation.md)

## 背景

v0.1/v0.2 的 Java cubiomes 移植是 C 源（`.c`，C11 编译），新代码则是 C++20；这使仓库语言构成混合、也容易让「C 为主语言」的
印象延续到 v0.3。v0.3 要求以 **C++ 为主**：Java 端口已改 `.cpp` 按 C++20 编译；所有新增代码为 C++20（版本表、适配器、群系地图 /
调色板、Bedrock 模型 / 覆盖、工厂等）。唯一的 C 是 Bedrock 上游 cubiomes-bedrock（必须原样 vendored）和一层很薄的 C ABI 包装
（`cubiomes_bedrock_api.c`，供隔离 DLL 使用）。同时要避免把上游 vendored C 计入项目语言统计 / 许可归属混淆。

## 决定

1. **Java cubiomes 端口（`src/core/worldgen/cubiomes_port/`）**：8 个 `.c` 改为 `.cpp`（biomes、biomenoise、generator、layers、noise、
   terrainnoise、sin、xrms），由 `witchfinder_cubiomes_port` 以 **C++20** 编译（`CMAKE_CXX_STANDARD 20`）。保留原 C 风格算法 / 常量 / 数据表，
   在 `cubiomes_adapter.cpp` 中通过 `extern "C"` 包含上游头文件（避免 C++ name mangling 失配）；无行为变化（v0.3 的 footprint 列 + early-stop
   优化结果逐位一致，见 ADR 0005）。`reference/cubiomes` 仍只读、不构建。
2. **新增核心代码全部 C++20**：`version_registry.*`、`bedrock_adapter.*`、`biome_map.*`、`biome_palette.*`、`world_gen_factory.cpp`、
   `bedrock_mechanics.*`、`bedrock_coverage.*`、`search_engine.cpp` 新逻辑、`QmlBridge` 等。只有 `cubiomes_bedrock_api.c`（稳定 C ABI 包装，
   `cubiomes_bedrock_api.h` 为纯 C 头）是项目内新 C 源；它很小、隔离在 DLL 边界。
3. **Bedrock 上游 C 保持 C11**：`WitchFinderBedrock` 以 C11 编译 38 个 vendored 文件（`cmake/Bedrock.cmake`，`C_STANDARD 11`）；
   不把上游 C 改成 C++（保持字节级原样、可核对 `VENDORED.md`；C 全局符号本来就要与 Java 端口隔离，DLL 是天然边界，见 ADR 0006）。
4. **语言统计 / 归属**：`.gitattributes` 标记
   - `reference/** linguist-vendored`（cubiomes 参考 submodule；不构建），
   - `src/core/worldgen/cubiomes_bedrock_port/** linguist-vendored`（上游 cubiomes-bedrock C，38 文件原样），
   使 GitHub 语言统计主要反映本项目 C++（Java 端口 `.cpp` + 新 C++ 代码）；`cubiomes_bedrock_api.c` 与 `cmake` 不是 vendored。
   **发布后需在 GitHub 仓库语言条确认已转为 C++ 为主**（工具统计可能受 .gitattributes 缓存影响；如仍不是，再检查
   `linguist-vendored` 规则 / 生成的 `.gitattributes` 生效情况；不要仅凭本地假设宣称已生效）。
   LICENSE / THIRD_PARTY_NOTICES：两份 cubiomes 端口均为 MIT；上游 C 仍受 MIT 约束，vendored 排除只影响统计，不影响许可义务。
5. **构建链**：保持 MSVC / CMake / Qt 6.11.2 `msvc2022_64`（ADR 0002）；Java 端口目标 C++20、Bedrock DLL C11、core/app C++20；
   不引入新工具链；cubiomes 移植的 MSVC 兼容改动见 `PORT_NOTES.md`；`/fp:precise`（非 MSVC `-ffp-contract=off`）继续保证浮点可复现口径。
6. **文档 / 许可**：README 标注「主语言 C++20」；`THIRD_PARTY_NOTICES.md` 说明 Java 端口 `.cpp` 与 Bedrock vendored C / DLL 的归属；
   `licenses/cubiomes-bedrock-MIT.txt` 入库；`licenses/README.md` 索引；`.gitattributes` 注释说明 vendored 规则；研究文档记录证据；
   不改变原创代码的 PN 1.0.0 许可。

## 备选方案与取舍

- **保留 Java 端口 C11**：会继续显得 C 为主、且与「新增全部 C++」目标不一致；转换成本低、测试可验证等价 → 改为 `.cpp`。
- **把 Bedrock 上游也转 C++**：会失去「上游原样 vendored / 字节校验」的可核对性，并可能引入翻译错误；保留 C + DLL。
- **用 `extern "C"` 静态链接两个 cubiomes 端口**：两者同名全局符号仍会冲突（`setupGenerator` 等），不能在同一链接单元；保持 DLL。
- **不标 `linguist-vendored`，仅靠改名提升 C++ 占比**：会把上游 C 算成项目代码，语言统计与归属失真；使用官方 vendored 规则。
- **只写「C++ 为主」不核对 GitHub**：不可验证；文档写「预计 / 发布后核对」，发布后检查仓库语言条再确认。

## 后果

- 优点：项目自身代码统一为 C++20（Java 端口 + 新逻辑）；Bedrock 上游保持可溯源的原样 C；DLL 边界清晰；GitHub 语言统计预计
  C++ 为主（发布后核对）；MSVC / Qt 工具链不变；许可与归属说明更准确。
- 代价 / 风险：Java 端口以 C++ 编译需保持 C 头 `extern "C"`，不能随手把上游头当 C++ 头；上游 C 仍须保留 MIT 声明（vendored 不是「无许可」）；
  GitHub linguist 统计可能受缓存 / 规则影响，需发布后确认；Bedrock 上游 C 的编译警告不进入本项目 `/W4`（/W0）——依赖上游正确性测试。
- 后续：发布后在 GitHub 仓库确认语言占比（C++ 为主）；如需可补充 `.gitattributes`（但不应把项目自有 C++ 误标 vendored）；
  继续保持新代码 C++20、上游 vendored 文件不变；`VENDORED.md` / `PORT_NOTES.md` 随上游更新而更新。

## v0.3.1 修订（2026-12-17 晚，新增 LowYSwampHut vendored C）

- v0.3.1 为 Java 精确档新增第二份 vendored C：**LowYSwampHutFinderBase 2.0.3**（MIT；`third_party/lowyswamphut/`，44 文件，
  17 `.c` + 24 `.h`/表 + README/LICENSE/VENDORED；原样、未改）。以 C11 静态库 `WitchFinderLowYSwampHut` 只链入 `witchfinder_core`
  （不链入 Bedrock DLL、不导出）；`cmake/LowYSwampHut.cmake`；MSVC `/W0 /fp:precise /source-charset:utf-8`，非 MSVC `-O2 -w -ffp-contract=off`。
- `.gitattributes`：`third_party/lowyswamphut/** -text linguist-vendored`（保留字节 / CRLF，排除语言统计）；`VENDORED.md` 记录来源
  commit `89df28b5…` 与许可；`licenses/lowyswamphut-MIT.txt` + THIRD_PARTY_NOTICES 署名（Copyright (c) 2026 M33Galaxy, SunnySlopes）。
- **项目自有代码仍 C++20 为主**；新增 C 仅为原样 vendored 上游（cubiomes-bedrock 38 文件 + LowYSwampHut 41 源文件）与薄包装
  `cubiomes_bedrock_api.c`；这些 vendored C 不计语言统计。发布后仍需核对 GitHub 语言占比（预期 C++ 为主）。
- 许可 / 归属：LowYSwampHut 的 MIT 义务不因 `linguist-vendored` 而消失；其算法依据 / 验证 / 限制见 research 与上游 README；
  精确档仍不是官方 oracle，不改变「不写 100% 精确」的声明。
