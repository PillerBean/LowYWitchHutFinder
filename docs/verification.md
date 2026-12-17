# 验证记录（WitchFinder v0.2.0）

> 适用版本：**WitchFinder v0.2.0 预览版**（已合并 `main`，2026-12-17）。
> **v0.2 QA 已写入 `docs/qa-report.md` 第二部分（§12–§22）**；该报告同时保留 v0.1 历史 QA（2026-12-16，其中的
> 耗时 / 断言数 / i18n 39-key 只作历史参考，**不能当作 v0.2 的 UI / 性能结论**）。本文是验证口径与 QA 摘要，
> 精确数字、原始命令与 QA 的未覆盖项以报告第二部分为准；v0.2 仍是近似模式，无官方 26.3 oracle。

## 1. 结论摘要

| 验证项 | 当前状态 |
|---|---|
| 11 个公开参考点的候选位置（区域 → 坐标） | 11/11 与参考坐标一致；11/11 通过群系门（v0.1 QA 实测；v0.2 核心未改） |
| 11 个参考点的估算 Y 与参考 Y 对比 | 完全一致 **8/11**；±1 格内 **10/11**；±10 格内 **11/11**；最大偏差 **−9**（#11） |
| 种子 `-143551518615525778` 的端到端结果 | 固定范围命中 **1 条**：`(15008, -2784)`，估算 Y **−55**，`/tp 15008 -55 -2784`（参考约 −54）；v0.2 实机完成态已验证（见 §6） |
| 种子 `123456789` 的端到端结果 | 固定范围与阈值下 **0 命中**（无命中状态）；v0.1 QA 核心验证；v0.2 无命中状态截图（`screenshot-no-hits.png`） |
| 结果排序 | `(估算 Y, X, Z)` 升序；v0.1 QA 对 33 条小块命中逐条重算并验证 1/4/12 线程一致；v0.2 核心未改 |
| 核心自动化测试 | **v0.2 QA 通过**：`witchfinder_tests` 两次 1.13 s / 1.51 s、exit 0、**392–400 项断言**（随条件断言浮动）；CTest `witchfinder_core_tests` 1/1、1.09 s（QA §14）；v0.1 历史 394 项仅为历史 |
| v0.2 真实单种子 UI | 已验证：浅色初始、搜索中、完成态（种子 → 15008 / −55 / −2784；地图标记、复制 `/tp`、详情条、活动 pill）；QA 最终 **33 场景 / 235 checks 全 PASS**（§6.4） |
| v0.2 其余页面 / 弹层 / 主题 | CUA 不可用；env 钩子 + 截图 + QA **33 场景 UI smoke（235 checks 全 PASS）** + 静态 **45 checks**；修复前 28 场景中 1 次 `settings` 退出期 `0xC0000005`（WER 指 AMD 驱动；重跑 3/3 通过），Lead 加 AMD 规避后 **33/33 exit 0**（30 次混合运行 exit 0，§8）；9 张最终截图已写入 `docs/images/`（1280×860） |
| 外部 i18n | **QA 全量通过**（`I18N TESTS PASSED (25 checks)`，§7）：三语 `i18n/{zh_CN,zh_TW,en}.ts` 各 **468** 条（中文源为 key）；QML 532 处 + C++ 32 处 literal 全覆盖；`zh_CN`==源；占位符 / 10 处 `.arg()` 一致；`en` 无 CJK；probe 三语 468 keys 0 mismatch；`.qm` 与新鲜编译字节相同；exe 不内嵌；运行时整窗切换（en 初始/运行中、zh_TW）通过 |
| 性能（v0.2） | **QA 已实测（§15）**：默认范围 12 线程 4.750 / 4.834 / 4.855 s（中位 **4.834 s**）；无命中种子 4.016–4.468 s（中位 **4.355 s**）；1 区域 **0.002–0.003 s**；`−200…199` 1/4/12 线程 4.255 / 1.287 / 0.726 s；21 checks PASS。同机有并行构建/截图、未绑核，仅本机参考；**无性能提升声明**，v0.1 历史数字见 §9 |
| 检查更新（GitHub） | 仅用户触发时请求 GitHub Releases API；仅实测 **404 → `noRelease`**（「GitHub 上暂无 Release」）；`available` / `upToDate` / 网络失败 / 超时未在界面实测；**无显式超时**（QA §19 B3）；不自动下载/安装 |
| 打包（最终 zip，QA §18） | **通过**：最终 zip 独立解压复跑 6 场景 **45 checks 全 PASS**（含 settings / English / locale-switch / 最小窗英文）；`WitchFinder\qmldir`、3 个 `.qm`（与新鲜编译字节相同）、Qt QML 模块、VC 运行库、README/CHANGELOG/USAGE 与根一致（重打包后）；旧 `LowYWitchHutFinder*` 已删。**zip 的具体大小 / SHA-256 以 QA §18 与发布附件为准** |
| 官方 26.3 oracle / 真实游戏生成对拍 | **未做**（不属于 v0.2） |

> **v0.2 仍是近似模式，不是精确逆向后端。** 上述「通过」只表示符合近似口径与公开参考点，不表示与官方 26.3 的
> 实际结构生成逐例一致，也不保证候选在游戏里真实生成。v0.2 未改变估算算法，**没有精度或性能提升的声明**。

## 2. 验证口径

1. **核心准确度（沿用 v0.1）**：11 个公开参考点的位置 / 群系门 / 估算 Y 误差；固定范围端到端命中 / 无命中；
   排序与确定性。
2. **核心回归**：`witchfinder_tests`（无 Qt）+ CTest `witchfinder_core_tests`；v0.2 新增/保留的边界校验
   （`regionCount` 极端边界、`threads < 0`、取消 / 重启、非法配置等）。QA 两次通过、392–400 项条件断言（§14）。
3. **v0.2 UI**：CUA 不可用 → env 钩子 + 截图（QA 33 场景、235 checks 全 PASS）、UI 静态审阅（45 checks）、源码审阅；
   重点确认「真实可用功能」与「占位/预览」边界，占位不产生假数据；**未做真实鼠标键盘输入级回归**（QA §19 B6 / §20）。
4. **i18n**：源文案提取完整性、三语翻译完整性与占位符一致性、`.ts → .qm`、外部 `.qm` 加载、不内嵌 exe、运行时切换。
   v0.2 三语各 468 条已生成、`.qm` 已产出、运行时整窗切换已验证；QA 全量结构/加载回归通过（25 checks，§16）。
5. **性能**：v0.2 已由 QA 实测（§15）：默认范围 12 线程中位 4.834 s、无命中中位 4.355 s；同机并行负载、未绑核，
   仅本机参考。未测 UI 响应 / 资源采样耗时 / 长时稳定性；本文不将 v0.1 数字当作 v0.2 结论。

## 3. 11 个公开参考点与估算误差

参考点种子 `-143551518615525778`；参考 Y 来自公开项目 `M33Galaxy/LowYSwampHut` 的 README §4.2，仅作外部事实
测试向量；本项目不包含、不调用其代码。v0.2 的核心估算器与 v0.1 相同（仅命名空间 / 版本号变化）。

| # | X | Z | 朝向 (dir) | footprint | 参考 Y | 估算 Y | 偏差（估算−参考） |
|---|---|---|---|---|---|---|---|
| 1 | −18740992 | −18206128 | 东 (1) | 9×7 | −54 | −55 | −1 |
| 2 | 15008 | −2784 | 东 (1) | 9×7 | −54 | −55 | −1 |
| 3 | 7652592 | −26905808 | 西 (3) | 9×7 | −43 | −43 | 0 |
| 4 | −12547840 | 13669712 | 北 (0) | 7×9 | −43 | −43 | 0 |
| 5 | 8248000 | 17264960 | 南 (2) | 7×9 | −44 | −44 | 0 |
| 6 | 12008512 | −681920 | 东 (1) | 9×7 | −47 | −47 | 0 |
| 7 | −27133216 | 20324032 | 南 (2) | 7×9 | −46 | −46 | 0 |
| 8 | 29190240 | −12559360 | 南 (2) | 7×9 | −53 | −53 | 0 |
| 9 | 14535024 | −18059072 | 南 (2) | 7×9 | −47 | −47 | 0 |
| 10 | −13654720 | −21911344 | 西 (3) | 9×7 | −53 | −53 | 0 |
| 11 | −18756416 | 6244480 | 西 (3) | 9×7 | −43 | −52 | −9 |

- 朝向 `0=N, 1=E, 2=S, 3=W`；`0/2 → 7(X)×9(Z)`，`1/3 → 9(X)×7(Z)`；均为 63 列。
- 统计：**exact 8/11；|偏差| ≤ 1 为 10/11；|偏差| ≤ 10 为 11/11**；平均绝对偏差 **1.0 格**；最大偏差 **−9 格（#11）**。
- 位置与群系：按区域 `floorDiv(x,512), floorDiv(z,512)` 反查，`structurePosition` 全部还原参考坐标（11/11）；
  `isViableSwampHut` 全部通过（11/11）；非沼泽候选（区域 `(0,0)` 的 `(0,128)`）在阈值放宽到 320 时也 0 命中。
- 11 个点分布在全图，固定范围（约 ±262,144 格）只覆盖 **#2**；其余点由核心测试逐点验证，不会出现在默认界面结果里。
- 参考 Y 是公开项目的外部参考值，不是本项目用官方 26.3 oracle 得到的真值。

## 4. 端到端搜索结果

固定配置：Minecraft Java 26.3、普通世界、区域 X/Z −512…511（1,048,576 个区域）、估算 Y ≤ −40、按 `(估算 Y, X, Z)` 升序。

| 种子 | 结果 | 证据 |
|---|---|---|
| `-143551518615525778` | **1 条**：`(15008, -2784)`，估算 Y `-55`，`/tp 15008 -55 -2784` | v0.1 QA（核心）；v0.2 Lead 实机完成态（地图标记 / 复制 `/tp` / 详情条 / 活动 pill 正常）；截图 `screenshot-main.png` |
| `123456789` | **0 条** | v0.1 QA（核心）；v0.2 无命中状态截图 `screenshot-no-hits.png`（Lead 最终图） |

- 小范围 `−200..200`（160,801 个区域）v0.1 端到端同样命中 `(15008, -2784)`、估算 −55，`processed=total`、`completed=true`。
- 11 个参考点各自所在区域的单区域端到端：v0.1 QA 11/11 命中；相邻区域 `(28,-6)`、`(29,-7)`、`(30,-6)` 均 0 命中。
- 结果排序：`(估算 Y, X, Z)` 升序；v0.2 QA 复测 `[-20..19]²`、阈值 320：1/4/12 线程各 33 命中、集合与顺序逐条
  一致、33 条独立重算一致（QA §14）。
- 取消：保留已找到的命中；v0.1 QA 验证 `cancelled=true`、`completed=false`、二启不串数据；v0.2 通过 `QmlBridge::cancel`
  → `SearchJob::requestCancel` 走同一路径（源码审阅）；v0.2 QA 的取消/Job 核心测试通过；**env smoke 未实际点击「取消」**
  （QA §17.3 / §20），QML 交互层的取消按钮仅源码审阅。
- **v0.2 的耗时 / 吞吐**见 QA §15：默认范围 12 线程 4.750–4.855 s（中位 4.834 s）、无命中种子中位 4.355 s、1 区域
  0.002–0.003 s；同机有并行构建/截图、未绑核，仅本机参考。未测长时稳定性 / 内存 / 默认范围 1/4 线程 / 更多种子。

## 5. 自动化测试与回归

- `tests/test_core.cpp` → `witchfinder_tests`（无 Qt），CTest 名 `witchfinder_core_tests`。覆盖（沿用 v0.1 + v0.2 加固）：
  - 种子解析边界（空白、`+`、int64 上下界、溢出、非法字符）、`tpCommand`、`kAppVersion == "0.2.0"`；
  - 配置校验 / `regionCount`（默认 1,048,576、世界边界；v0.2 新增 `INT_MIN..INT_MAX` 极端边界不溢出、`threads < 0` 拒绝）；
  - 结构位置 / 群系门（`(29,-6) → (15008,-2784)`、11 点 11/11、非沼泽过滤）；
  - 11 点估算 Y 精确断言（8/11、10/11、11/11、#11 −9）；
  - 11 点单区域端到端、相邻区域无命中；
  - `−200..200` 小范围搜索与进度回调语义（不并发、单调、最终 completed）；
  - 线程数 1/4/12 下命中集与排序一致、独立重算、范围归属；
  - 取消（开始前 / 运行中）、`SearchJob` 状态机、重启、析构取消并 join、非法配置错误；
  - v0.2 核心继承 v0.1 的全部加固（快速唤醒、异常安全、int64 regionCount、threads 校验）。
- **v0.2 结果（QA §14）**：两次 `witchfinder_tests` 通过（1.13 s / 1.51 s、exit 0、**392–400 项断言**，随取消轮询的
  条件断言浮动）；CTest `witchfinder_core_tests` 1/1（1.09 s）；版本 0.2.0、11 点、线程、取消、`SearchJob`、非法配置
  全部通过；`threads<0` 拒绝、`regionCount(INT_MIN..INT_MAX)=4,294,967,296` 回归通过。
  （v0.1 历史：某次采样 394 项断言——非固定不变量。）
- `tests/test_i18n.ps1` + `tests/i18n_probe/`：v0.1 对 39 key × 3 语言做过 key 集合 / 占位符 / lrelease / 外部 `.qm` 加载 /
  exe 不内嵌译文检查；**v0.2 QA 全量通过（25 checks，§7）**：三语各 468 条、literal 覆盖、占位符 / `.arg()`、
  en 无 CJK、lrelease、外部 `.qm` probe 468 keys 0 mismatch、`.qm` 字节一致、exe 不内嵌、运行时整窗切换。
- `benchmarks/benchmark.ps1`：目标改为 `witchfinder_tests.exe`（默认 `build-qa`）；场景包括默认范围 ×3、无命中种子 ×3、
  线程一致性（小块，1/4/12）、扩展性（−200..199）、单区域。**v0.2 21 checks 全 PASS**（QA §15）；v0.1 历史 20 项
  检查通过属历史。
- `tests/test_ui_smoke.ps1`（33 场景、235 checks）、`tests/test_ui_static.ps1`（45 checks）：QA 的 env 钩子截图矩阵与
  QML↔ QmlBridge / 网络 / 占位 / copy `/tp` / 终端 / `Field` Enter-only / env hook 静态审阅；结果见 §6.4 与 QA §17。
- CI：`scripts/github-actions-ci.yml.example` 尚未启用（token 缺 `workflow` scope）；仅覆盖 core + tests（无 Qt/QML）。
- 当前自动化测试**不覆盖**：QML 真实鼠标键盘交互（点击复制、拖拽缩放、终端逐条键入、语言下拉点击、关闭按钮 /
  Esc、快捷键）、QSettings 真实用户改动的持久化（smoke 快照/恢复自身设置）、资源采样数值、更新检查非 404 路径、
  占位 UI 的真实输入；这些由 QA 静态审阅 / 截图 / 手测覆盖，**未做 CUA 输入级回归**（QA §19 B6 / §20）。

## 6. v0.2 UI 与功能边界验证

### 6.1 已确认的实机 / 截图验证（2026-12-17）

- CUA 对本应用不可用；改用 `main.cpp` 的环境变量钩子 + 截图验证各页面 / overlay / 状态（覆盖浅色 / 深色、简中 /
  繁體中文 / English、运行时语言切换、活动栏、各弹层等）。
- 浅色**初始**界面；**搜索中**（进度约 37%）；**完成态**：种子 `-143551518615525778` → 1 条，`15008 / −55 / −2784`；
  **地图标记、复制 `/tp`、详情条、活动 pill** 均正常。
- 英文 / 繁體中文界面与**运行时语言切换**已实机验证（`zh_CN → en` 整窗英文：`localeChanged → QQmlEngine::retranslate()`）。
- **检查更新**已实测：当前仓库无 Release → 显示「GitHub 上暂无 Release」；仅此 404 路径，无显式超时（§8）。
- 对应截图（9 张，1280×860，已写入 `docs/images/`）：`screenshot-main.png`（浅色结果）、`screenshot-progress.png`（搜索中）、
  `screenshot-no-hits.png`、`screenshot-invalid-seed.png`、`screenshot-seeds.png`、`screenshot-settings.png`、
  `screenshot-dark.png`（完成态）、`screenshot-english.png`（完成态整窗英文）、`screenshot-activity.png`（进度标签，完成态）。

### 6.2 v0.2 截图清单（`docs/images/`，由 Lead 写入）

`screenshot-main.png`（浅色结果）、`screenshot-progress.png`（搜索中）、`screenshot-no-hits.png`、`screenshot-invalid-seed.png`、
`screenshot-seeds.png`、`screenshot-settings.png`、`screenshot-dark.png`（完成态）、`screenshot-english.png`（完成态整窗英文）、
`screenshot-activity.png`（进度标签，完成态）。截图由 Lead 从最终构建拍摄并写入 `docs/images/`（v0.1 旧图已替换，
9 张均 1280×860）；**图片与最终实现的一致性由 Lead 核对**。

### 6.3 源码审阅确认的「真实 vs 占位」边界

| 项 | 源码事实 |
|---|---|
| 基岩版 | `QmlBridge::startBlockReason()=="bedrock"`；`canStart()==false`；`start()` 不会调用 `SearchJob`；`SearchPage.activeHits=[]` |
| 农场规划 | `startBlockReason()=="farmMode"`；`activeHits=[]`；不可开始；可返回低 Y 查找 |
| 更多版本/预设/精度/线程/范围/结果上限 | 无写 `SearchConfig` 的路径；`version()` 恒 `"26.3"`；`heading/range` 常量；更多选项只读；预设点击只 toast |
| 种子列表批量 | `SeedsPage.qml` 不引用 `backend`；计数为本地 JS；导入仅 toast；「开始筛选」「导出 CSV」`enabled:false`；无结果 |
| 验证 / 农场列 | 结果行固定「估算」/`—`；详情条写「真实生成：未验证（规划中）· 农场评分：未接入」；`ValidateCandidateOverlay` 的 `primaryEnabled:false` |
| 反馈 / 日志 | `feedbackLog_` / `logText_` 无写入路径（空）；标签显示占位说明；不写日志文件 |
| GPU / OpenCL | `gpuAvailable()`、`searchUsesGpu()`、`gpuProbing()` 恒 false；`gpuEnabled_` 只读写 QSettings + 驱动侧栏预览动画；无 OpenCL 调用 |
| 检查更新 | 真实 `QNetworkAccessManager` GET GitHub Releases API；仅 `checkForUpdates()` 触发；不下载/不安装；无后台轮询 |
| 命令终端 | `runCommand` 实现 `help/status/version/seed/start/cancel/clear/theme/language`；`completeCommand` 补全；其余终端文案为初始提示 |
| 主题 / 语言 | `setDark` / `setLocale` 写 QSettings；QML 绑定 `backend.dark` / `qsTranslate` 重译；不改结果 |
| 占位不联网 | 占位页面/弹层不调用网络；仅检查更新与「打开 GitHub/发布页」走网络/系统浏览器 |

> 上述为源码审阅 + 环境变量钩子/截图验证；**独立、系统性的 v0.2 UI / 占位回归见 QA 报告 §17（33 场景 / 235 checks、静态 45 checks）**。

### 6.4 QA v0.2 UI smoke（env 钩子 + 截图；细节以 QA 报告为准）

- 工具：`tests/test_ui_smoke.ps1`（无需 CUA）；用 `WITCHFINDER_*` 环境变量启动应用副本并截图，**33 场景**：初始、搜索中、
  已知种子完成（15008 / −55 / −2784）、无命中、非法种子、基岩版、农场规划、种子列表、设置、7 个弹层、深色、
  English、繁體中文、活动栏 4 个标签、检查更新、完成态深色、最小窗口 1000×650、运行时语言切换，以及英文最小窗 /
  设置英文最小窗 / About 英文 / 验证英文最小窗 / 繁中运行时切换（29–33）。
- **最终结果（QA §17.2；AMD 规避后 build 13:25:25，170.8 s）**：**33/33 场景 exit 0、235 checks 全 PASS**；
  33/33 截图有效且两两不同（29 张 1280×860 + 4 张 1000×650）；stderr / stdout 全空；`smoke-09-settings-page` exit 0。
- **历史对照（修复前）**：13:17:01 build 的 28 场景首轮（13:18–13:21，200 checks）为 **27/28 exit 0**，`smoke-09-settings-page`
  退出期 `0xC0000005`（截图已写出且有效、无 QML 报错）。WER 故障模块 `amdihk64.dll_unloaded`（AMD 驱动 store
  2.0.0.1788、offset 0x6e9c），发生在截图后、进程退出卸载阶段；同一模块同一异常也出现在 Lead 强制结束截图轮
  → **修复前共 3 次该模块 WER**（2 次强制结束截图轮 + 1 次 QA settings）。该场景单独连续重跑 **3/3 exit 0**。
  结论：**环境级 AMD 驱动退出期问题，不是 settings 页面逻辑**。
- **Lead 的 AMD 针对性规避**（`src/main.cpp`；非根因修复）：`app.exec()` 正常返回后（搜索已 shutdown、QSettings 已同步），
  若 `GetModuleHandleW(L"amdihk64.dll")` 非空 → `fflush(nullptr)` + `TerminateProcess(GetCurrentProcess(), rc)` 跳过
  第三方 AMD DLL 卸载；该模块加载时 **30 次混合页面 / 深色 / settings 运行全部 exit 0**；QA 在规避后 build 上
  **33/33 场景 exit 0、235 checks 全 PASS**，13:25:30 后无新 amdihk WER；非 AMD 环境正常 return rc。
  **不保证消除其它第三方钩子 / 驱动，不宣称所有机器 / 所有重复启动 100% 稳定**。QA 报告 §17.5 / §19 B1 已同时记录
  规避前 WER 证据与规避后复测。
- **最终 build 与 B8**：13:34:25 仅把 `Field.qml` 的 TextInput 由 `onEditingFinished`（失焦也触发）改为 `onAccepted`
  （仅 Enter / Return；B8，验收后已修）；最终 zip 独立解压复跑 6 场景（known done / settings / English done /
  locale-switch-en / min-size-en-done / settings-en-min）**45 checks 全 PASS**（43.1 s，stderr 空）。README「按 Enter 开始」现准确。
- 其它：`smoke-14-overlay-more` 正常；英文 / 繁中运行中切换整窗重译（smoke-27/28/33）；英文 1000×650 极小窗有
  若干省略号截断（`Low-Y se…` / `Farm plan…` / `Bedrock E…` / subtitle），无控件丢失；中文 / 繁中 / English /
  dark / min-size 无布局溢出。
- 静态：`tests/test_ui_static.ps1` **45 checks** 全 PASS（`backend.*` / Connections / handler、固定 GitHub URL、占位 117 处、
  copy `/tp`、`Field` Enter-only、9 条终端命令、17 env hooks）。细节见 QA §17.7。

## 7. 外部 i18n 验证

- **源文案**：从 QML 的 `qsTranslate("WitchFinder", "…")` 与 `qml_bridge.cpp` 的 `I18n::t("…")` 统一提取，最终
  **468 条**唯一源文案（QML / C++ 分解以 `scripts/i18n_extract.py` 为准）；历史清单曾显示 en / zh_TW 各缺 398，
  现已全部补齐：`i18n/zh_CN.ts`、`zh_TW.ts`、`en.ts` 各 **468 条**，`scripts/i18n/translations.json` 含全量
  en / zh_TW 对照，`i18n_extract.py` 可复现生成。
- **管线**：`scripts/i18n/translations.json` → `i18n_extract.py --build` → `i18n/{zh_CN,zh_TW,en}.ts` → CMake `lrelease`
  → 外部 `build/i18n/*.qm` → 复制 exe 旁 + 打包。`.qm` 不嵌入 exe；QML 文件本身编译进 exe（中文源为 key）。
- **运行期**：`I18n` 使用 `QTranslator` 从磁盘加载；`main.cpp` 把 `QmlBridge::localeChanged` 连接到
  `QQmlEngine::retranslate()`（Qt 6.11 需显式调用）重算整窗 `qsTranslate` 绑定；`QmlBridge::setLocale` 写 QSettings；
  切换失败保留当前语言并提示；缺 `.qm` 时回退中文源 key。
- **v0.2 QA 全量结果（`I18N TESTS PASSED (25 checks)`；QA §16）**：29 个 QML 文件 532 处 + C++ 32 处 literal
  全覆盖（无可变参数 / 无 `qsTr()` 旁路）；三 `.ts` 各 468 条、集合相同、context 单一 `WitchFinder`、与源码零差异
  （`zh_CN` == 源）；占位符与 10 处 `.arg()` 一致；`en` 无 CJK；`lrelease` 三语成功；`build\bin\Release\i18n\*.qm`
  与新鲜编译字节相同；probe 三语 468 keys 0 mismatch、切换正确、失败保留；exe 未内嵌 en / zh_TW 长译文；
  运行中切换整窗英文（smoke-27 idle、smoke-28 running）与整窗繁中（smoke-33）；修复前中英混合问题已由
  `QQmlEngine::retranslate` 连接解决。**v0.1 的 3 语言各 39 key、逐 key 0 差异**为历史记录（`docs/qa-report.md` §5）。

## 8. 尚未验证 / 已知限制

- **没有官方 26.3 oracle / 真实游戏生成对拍**；v0.2 估算精度与 v0.1 相同；11 点中 3 点偏差（2×−1、1×−9）；
  阈值附近的误差可能改变是否 ≤ −40 的判定。
- **v0.2 QA 的未覆盖项（QA §20）**：CUA 不可用 → **未做真实鼠标键盘输入级回归**（点击复制、拖拽缩放、终端逐条
  键入、语言下拉点击、关闭按钮、Esc、快捷键、tooltip）；更新检查仅实测 404，未实测 available / upToDate / error /
  超时；未测 4K / 高 DPI / 其它 Windows / 无 AMD 环境 / 干净 VM / 无 VC 运行库；未做 100 次启停压力 / 完整 dump；
  未测默认范围 1/4 线程、更多种子、长时稳定性 / 内存；未审校译文语义；未验证 `.qm` 损坏/缺失时的 QML 实际显示、
  系统语言自动选择（本机 zh_CN，显式覆盖已测）；未代码签名。
- **占位功能未实现**（不是「验证通过」）：基岩版、更多版本/世界类型/精度/线程、范围预设/自定义/耗时预测/结果上限、
  批量种子（含导入导出）、农场规划/评分/覆盖率/AFK、真实生成验证、日志/反馈、GPU/OpenCL、自动更新下载。
- **检查更新**依赖 GitHub 可达性与仓库 Release 状态；已实测当前无 Release → `noRelease`（「GitHub 上暂无 Release」）；
  不自动下载/安装；不做后台轮询；**无显式超时**（若 DNS/TLS 挂起可能停留在「正在检查更新…」；QA §19 B3）；
  `available` / `upToDate` / 网络失败路径未实测。
- **GPU**：仅系统级占用采样与预览开关；不参与搜索；不同显卡/驱动可能无 GPU Engine 计数器（显示 `—`）。
- **i18n**：译文质量（繁中/英文语义）未做母语审校；运行时整窗切换已验证（`QQmlEngine::retranslate()` + `backend.locale`
  回滚）；缺 `.qm` / `.qm` 损坏 / 缺 `WitchFinder\` 元数据时的 QML 实际显示未做 GUI 故障注入。
- **环境**：仅 Windows 10/11 x64、MSVC + Qt 6.11.2 msvc2022_64 验证；PowerShell 7 未实测；CI 尚未启用；
  未验证其它 Windows/DPI/多显示器/高对比度。
- **稳定性（AMD 驱动残余风险与规避）**：修复前共 3 次 `amdihk64.dll_unloaded` WER（强制结束截图轮 2 次 + QA 的
  `settings` 场景 1 次/28 场景；重跑 3/3 exit 0）；Lead 已加 AMD 针对性规避（`app.exec()` 后检测模块 →
  `fflush` + `TerminateProcess(rc)`；30 次混合运行 exit 0、无新 WER）；QA 在规避后 build 上 **33/33 场景 exit 0、
  235 checks 全 PASS**，13:25:30 后无新 WER；最终 zip 解压版复跑（含 settings）exit 0。**这是非根因修复，不保证
  消除其它第三方钩子 / 驱动，不宣称所有机器 / 重复启动 100% 稳定**。
- **其它 QA 残余观察**：English 1000×650 最小窗口若干省略号截断（`Low-Y se…` / `Farm plan…` / `Bedrock E…` /
  subtitle；控件不丢，1280×860 无截断）；终端 `seed` 在运行中提示「世界种子已设为…」略误导（不会改种子）；
  exe 无 Windows VERSIONINFO（文件属性版本为空）；见 QA §19 B2 / B4 / B5。**B8（种子失焦误触发开始）已在验收后
  修复**：`Field.qml` 改为 `onAccepted`（仅 Enter/Return；最终 build 13:34:25）。
- **无自动化 UI 输入测试**：CUA 不可用 → env 钩子 + 截图 + 静态审阅 + QA 的 33 场景；真实鼠标键盘交互未测
  （QA §19 B6 / §20）；v0.2 可能仍有 UI 小问题。
- **性能**：v0.2 QA 实测默认范围 12 线程中位 4.834 s、无命中中位 4.355 s、1 区域 0.002–0.003 s（QA §15）；同机
  有并行构建/截图、未绑核，仅本机参考；**无「比 v0.1 更快」的声明**；QML/采样带来额外开销；GPU 不加速。
- **构建**：`witchfinder_tests` 的断言总数随取消轮询次数浮动；不同编译器的浮点逐位一致性不保证。

## 9. v0.1 历史 QA 摘要（历史，不是 v0.2 结论）

> 以下来自 `docs/qa-report.md` §0–§11（v0.1.0，2026-12-16；Ryzen 5 5600 / 12 逻辑线程 / 未隔离负载）。v0.1 已合并
> `main`；v0.2 核心算法未变，但 UI / i18n / 测试计数 / 耗时需以 v0.2 QA 为准。

- 核心回归：某次采样 394 项断言通过（条件断言随取消时刻略有浮动）；CTest 1/1；同一会话两次重跑命中/排序/误差一致。
- 11 点误差：8/11 精确、10/11 ±1 内、11/11 ±10 内、#11 −9；位置/群系 11/11；单区域端到端 11/11。
- 默认范围 12 线程（修整后）：已知种子 4.535 / 5.121 / 5.530 s（中位 5.121 s）；无命中种子 4.545 / 4.113 / 4.417 s
  （中位 4.417 s）；1 区域 0.002–0.003 s；160,000 区域 1/4/12 线程 4.961 / 1.249 / 0.708 s。修整前 QA 构建为
  4.851 s / 4.372 s / 0.10–0.12 s（固定 100 ms 协调 tick）。
- 线程一致性：小块 `[-20..19]²`、阈值 320：1/4/12 线程各 33 命中、集合与顺序一致。
- i18n（v0.1，仅 39 条 UI/状态 key）：3 语言 key 集合一致、源码覆盖完整、lrelease、外部 `.qm` 逐 key 加载、exe 不内嵌；
  `I18N TESTS PASSED`。**v0.2 的468 条是新的 UI 文案，不能沿用此结论。**
- 发布前修整（v0.1）：F1 非法种子清结果、F2 协调器即时唤醒、F3 线程/回调异常安全、F4 int64 regionCount / threads<0、
  F5 语言加载失败回滚；F6（阈值回退、不可达 `error.init`）未改；F7 PS7 未实测。
- 完整证据与命令见 [qa-report.md](qa-report.md) §4、§5、§11（v0.1 历史）。

## 10. 复现命令

```powershell
# 构建 + 核心测试（Windows PowerShell 5.1 验证；pwsh 未实测）
powershell -ExecutionPolicy Bypass -File scripts\build.ps1

# 单独运行核心测试 / CTest（v0.2 目标名）
.\build\bin\Release\witchfinder_tests.exe
ctest --test-dir build -C Release --output-on-failure

# 可选基准（QA 脚本默认 build-qa；v0.2 数字见 QA 报告 §15）
powershell -ExecutionPolicy Bypass -File benchmarks\benchmark.ps1 -Quick
# 或直接对构建产物运行
.\build\bin\Release\witchfinder_tests.exe --benchmark --radius 512 --threads 12 --repeat 3

# i18n 源文案：查看缺失 / 生成 .ts（需要完整翻译）
python scripts\i18n_extract.py --inventory
python scripts\i18n_extract.py --build

# QA i18n 检查（v0.2 的 468 条全量回归已通过；见 QA 报告 §16）
powershell -ExecutionPolicy Bypass -File tests\test_i18n.ps1
```

可选：`WITCHFINDER_*` 环境变量可设置初始种子 / 页面 / 主题 / 语言 / 弹层 / 窗口尺寸并抓取截图后退出
（完整列表见 [architecture.md](architecture.md#81-启动流程srcmaincpp)）；用于复现截图与冒烟，不属于用户功能。

## 11. 后续准确性里程碑（待开工）

1. 从官方渠道获取并校验 26.3 的游戏数据 / server jar（研发期本地，不入库）。
2. 逆向 SwampHut 结构实际生成条件与结构高度定义，建立官方 oracle 对拍。
3. 将 carver、含水层、真实 piece / 朝向等纳入精确后端，替换 `WorldGenAdapter` 的近似实现；「验证」列接入真实结果。
4. 建立失败案例库（seed / version / config / expected / actual）与回归门禁；再评估「真实生成」的保证范围，
   并更新 README / USAGE / 本文件中的声明。

## 12. 参考数据来源与许可

- 11 个参考点：公开 MIT 项目 `M33Galaxy/LowYSwampHut` 的 README §4.2（外部事实测试向量；本项目不包含、不调用其代码，
  也不基于其二次开发）。
- 算法：cubiomes（MIT，Copyright (c) 2020 Cubitect）；v0.1/v0.2 使用 `xpple/cubiomes` 固定 commit
  `d7321b4892b59efb08a704c233a8e34c44207bc9` 的独立移植子集，详见 `src/core/worldgen/cubiomes_port/PORT_NOTES.md`、
  [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md)。
- 界面：QML 布局 / 组件 / 图标改编自同一作者的 SlimeFinder（PN 1.0.0），详见 [THIRD_PARTY_NOTICES.md](../THIRD_PARTY_NOTICES.md)。
- 本项目原创代码许可：PolyForm Noncommercial 1.0.0，见 [LICENSE](../LICENSE)。
