# Changelog

All notable changes to this project are documented in this file.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added

- **v0.1.0 最小闭环（未发布，2026-12-16）**
  - 最小 Qt 6 Widgets 界面：世界种子输入、开始搜索 / 停止、进度条、状态行、结果表（`#`、估算 Y、X、Z、`/tp 命令`）、无命中 / 停止 / 失败空状态、非法种子内联错误；窗口约 1040×720（最小 860×620）。
  - 固定 v0.1 配置：Minecraft Java 26.3、普通世界、区域 X/Z −512…511（1,048,576 个区域，约 ±262,144 格）、估算 Y ≤ −40；按 `(估算 Y, X, Z)` 升序输出；无配置界面。
  - 估算 Y（近似）：按实际朝向的 footprint（7×9 或 9×7，63 列）在 cubiomes 等效 26.3 地形噪声下的平均地表高度，`sum / 63` 向零取整；候选位置、朝向与群系门（chunk 中心 `swamp`）由 `WorldGenAdapter` / `CubiomesWorldGen` 提供。
  - 分层架构：`ui → app → core`（`core`、`app` 无 Qt）；`WorldGenAdapter` 边界；`SearchJob` 后台任务；`runSearch` 多线程、节流进度、取消与确定性排序。
  - cubiomes 算法子集移植：`src/core/worldgen/cubiomes_port/`（C11，MIT，保留版权与 `PORT_NOTES.md`）；`reference/cubiomes` 为固定 commit 的只读 submodule（`xpple/cubiomes` @ `d7321b4892b59efb08a704c233a8e34c44207bc9`），**不参与构建**。
  - 三语外部翻译：`i18n/zh_CN.ts`、`zh_TW.ts`、`en.ts`；构建时由 `lrelease` 生成 `.qm` 并复制到 exe 旁，运行期从磁盘加载；右上角即时切换；不嵌入可执行文件；首选语言缺失回退 English。
  - 构建 / 打包：`scripts/build.ps1`（探测 CMake / Visual Studio / Qt，默认运行测试）；`scripts/package.ps1`（`windeployqt`、外部 `.qm`、VC 运行库、许可与文档 → `dist/LowYWitchHutFinder/` 与 `dist/LowYWitchHutFinder-v0.1.0-win64.zip`）。
  - 测试：`tests/test_core.cpp` → `lywh_tests`（CTest `lywh_core_tests`），覆盖种子解析、配置校验、结构位置 / 群系门、11 个参考点近似误差、小范围搜索、线程一致性、取消与再次启动。
  - QA 扩展：`tests/test_i18n.ps1` + `tests/i18n_probe/`（外部 i18n 检查）、`benchmarks/benchmark.ps1`（可复现基准 / 确定性）、`docs/qa-report.md`（QA 实测报告）。
  - 文档与截图：README、`docs/USAGE.md`、`docs/requirements.md`、`docs/architecture.md`、`docs/verification.md`、`docs/qa-report.md`、ADR 0001–0003、`docs/images/screenshot-*.png`（5 张）。
  - 许可与第三方声明：PolyForm Noncommercial License 1.0.0（Required Notice）；cubiomes MIT；Qt LGPLv3 与 GPLv3 文本；`THIRD_PARTY_NOTICES.md`、`licenses/`。
- **QA 实测（详见 `docs/qa-report.md` §4、§11）**：`lywh_tests` 全部通过（某次采样 394 项断言；条件断言数随取消时刻略有浮动）、CTest 1/1；外部 i18n 3 个语言文件各 39 key 通过；`benchmarks/benchmark.ps1` 20 项检查通过。修整后构建默认范围 12 线程下，已知种子中位 **5.121 s**（4.535 / 5.121 / 5.530 s）、无命中种子中位 **4.417 s**；1 个区域 0.002–0.003 s。修整前 QA 构建对应为 4.851 s / 4.372 s / 0.10–0.12 s（仅本机参考，非性能承诺）。
- Repository bootstrap: requirements, architecture, ADRs, third-party notices and license.
- Pinned read-only reference submodule `reference/cubiomes` (not built).

### Changed

- `docs/requirements.md`、`docs/architecture.md`、`docs/verification.md` 按 v0.1.0 最终实现更新：按朝向的 7×9 / 9×7 footprint、固定区域 −512…511、估算 Y ≤ −40、估算 Y −55（参考约 −54）、11 点近似统计 8/11 精确、10/11 在 ±1 格内、11/11 在 ±10 格内（#11 偏差 −9），并引用 QA 实测数据。
- 构建链按实际实现记录为 MSVC C++20 + CMake + Qt 6.11.2 msvc2022_64（VS 18 2026 / cl 19.51.36257）；cubiomes 仅作算法参考与独立移植，`reference/cubiomes` 不参与构建。

### Fixed

- 发布前修整 QA 发现（QA 报告 §6、§11）：**F1** 非法种子校验失败时清空上一轮结果 / 进度 / 表格并回到就绪；**F2** 协调循环改用 `condition_variable::wait_for`，最后一个 worker 退出时立即唤醒（去掉极小任务的固定 100 ms 延迟，保留 100 ms 进度节流）；**F3** 线程创建与进度回调异常的异常安全保护；**F4** `regionCount` 先转 `int64_t` 再计算并拒绝 `threads < 0`；**F5** 语言文件加载失败时回滚语言下拉框。
- 更正初始变更记录中固定参考 submodule 的路径笔误（`eference/cubiomes` → `reference/cubiomes`）。

### Notes / known limitations

- 近似模式：不是精确逆向后端，没有官方 26.3 oracle 对拍；不含雕刻层、含水层与真实结构生成；不保证小屋在游戏中生成，结果建议进游戏确认（详见 `docs/verification.md` 与 `docs/qa-report.md`）。
- 仅 26.3 普通世界；范围 / 阈值固定；无批量、验证、地图、导出、一键复制、暂停、历史记录或设置持久化。
- CI 工作流示例已准备为 `scripts/github-actions-ci.yml.example`；因推送 token 缺少 `workflow` scope，尚未推送到 `.github/workflows/`，**CI 尚未启用**，当前以本地构建与测试验证。
- **F6**（阈值 0 的回退显示、不可达的 `error.init` 文案）未改，属低优先级加固项；**F7**（PowerShell 7 未实测）已在 README / verification 注明。QA 报告 §4 为修整前 QA 构建的基准，§11 为修整后的回归与基准；耗时仅本机参考。
