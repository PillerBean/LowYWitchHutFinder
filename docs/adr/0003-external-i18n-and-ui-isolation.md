# ADR 0003: 外部翻译文件与 UI / 功能隔离（v0.1 起，v0.2 QML 更新）

- 日期：2026-12-16（v0.1 决定）；2026-12-17 修订（v0.2 QML / 468 条；v0.3 597 条）
- 状态：已接受（v0.1 起；v0.2 更新；**v0.3 延续**：源文案 597 条；隔离边界、外部 `.qm`、`retranslate` 机制不变）

## 背景

用户明确要求：“UI 与功能完全隔离；语言文件与程序完全隔离；趁早规划文件树”。
v0.1 以 Qt Widgets 最小界面 + 外部 `.ts`/`.qm` 落地。v0.2 将界面改为 QML（照搬同作者 SlimeFinder 布局），
文案量从 39 条增至 468 条（v0.3 为 597 条）；必须继续保持「UI 不碰世界生成、翻译不进 exe、语言可独立维护/切换」的边界。

## 决定

1. **依赖方向**：`QML UI（src/ui/qml/**）→ QmlBridge（src/ui/qml_bridge.*）→ SearchJob（src/app）→ core`。
   `src/core/**`、`src/app/**` 不包含 Qt、不链接 Qt；QML **不直接** include/调用 `runSearch`、
   `WorldGenAdapter`、cubiomes 或 core 头文件；只通过 `backend`（`QmlBridge`）的属性 / `Q_INVOKABLE` /
   信号交互。`QmlBridge` 是 core 类型 ↔ QML 值的**唯一**转换点；占位拦截也在 QmlBridge/QML 层。
2. **外部翻译资源**：所有用户可见文案走翻译源。**中文源文本直接作为 key**：QML 用
   `qsTranslate("WitchFinder", "……")`，C++ `QmlBridge` 用 `I18n::t("……")`；Qt context 为 `WitchFinder`。
   `i18n/zh_CN.ts`、`zh_TW.ts`、`en.ts` 由 `scripts/i18n_extract.py` 基于 `scripts/i18n/translations.json`
   生成；构建时 `Qt6::lrelease` 编译为 `build/i18n/*.qm`，后置步骤复制到 exe 旁 `i18n/`。
   **`.qm` 不嵌入 exe、不进入 QML 模块**；QML 源文件本身编译进 exe（其中的中文源文案是 key，不是译文）。
3. **运行期加载**：`I18n` 用 `QTranslator` 从 `applicationDirPath()/i18n` 及向上最多 5 层父目录（共 6 个位置）
   与当前工作目录 `i18n` 查找 `<locale>.qm`，第一个加载成功者生效；启动时按系统语言决定首选，失败回退 `en`；
   `QSettings` 的 `ui/language` 保存用户选择。
4. **运行时切换**：`QmlBridge::setLocale(locale)` → `I18n::load` → `QTranslator` 安装/替换 →
   `main.cpp` 把 `QmlBridge::localeChanged` 连接到 `QQmlEngine::retranslate()`（Qt 6.11 需要显式调用才会重算
   整窗 `qsTranslate` 绑定；已实测 zh_CN → en 整窗英文）→ 不重启、不重建窗口、不清空当前搜索/结果。加载失败 →
   `errorKind="translation"`、提示「界面语言加载失败：已保留当前语言。」、QML 回读 `backend.locale` 回滚；
   `ui/language` 只在成功后写入。运行中允许切换语言（搜索不中断）。
5. **语言资源独立维护**：新增/修改文案的流程为：源码中加 `qsTranslate` / `I18n::t` → `i18n_extract.py
   --inventory` 列出缺失 → 在 `translations.json` 填 en / zh_TW（保持 `%1..%n` 占位符）→ `--build` 生成
   `.ts` → 重新构建。无需改 C++ 逻辑；`.qm` 可单独替换（保持文件名/位置）。
6. **QSettings / 隐私**：只用本机 `QSettings` 存 UI 偏好（`ui/theme`、`ui/language`、`preview/gpuEnabled`）；
   不保存搜索结果/历史/日志，不收集遥测；翻译不联网。
7. **测试边界**：`tests/test_i18n.ps1` + `tests/i18n_probe/` 作为独立 Qt6::Core 探针，链接产品
   `src/ui/i18n.cpp` 检查 key 覆盖 / 占位符 / lrelease / 外部 `.qm` 加载 / exe 不内嵌译文；v0.2 的三语各 468 条、
   `.qm` 与运行时切换已实机验证；全量结构/加载回归由 QA 通过（`I18N TESTS PASSED (25 checks)`，QA 报告 §16）。

## 后果

- 优点：新增/修改语言不改 C++/QML 逻辑；`.qm` 可外部替换；UI 与核心解耦，后续替换 QML 或核心后端互不影响；
  占位/真实边界在 Qt 层显式可控；QML 文件与图标编入 exe 便于单目录分发。
- 约束：新增可见文案必须同步 `translations.json` + 三份 `.ts`，否则缺失翻译会触发 `--build` 失败或显示中文源 key；
  `.qm` 缺失时界面显示中文源文本（可读，但非所选语言）；`WitchFinder/` 元数据目录或 Qt QML 运行库缺失时界面
  加载失败（非翻译问题）。
- 风险：v0.2 源文案 468 条（以 `scripts/i18n_extract.py` 提取为准）三语已补齐、英文 / 繁中与运行时切换已实机验证，
  全量 key 覆盖 / 占位符 / 不内嵌的自动化回归已由 QA 通过（QA 报告 §16）；v0.1 的 3×39 key 结论不适用于 v0.2；QML
  QML 重译依赖 `QQmlEngine::retranslate()`（`main.cpp` 已连接 `localeChanged`），后续文案/布局变更仍需用运行时
  切换用例确认（英文标签换行等布局问题由 UI 修复后复测）。
- 许可：翻译文本为本项目原创；SlimeFinder 仅作界面布局/视觉与通用组件/图标适配（见 ADR 0004 与
  `THIRD_PARTY_NOTICES.md`）。

## v0.3 复核（2026-12-17）

- 隔离边界不变：`QML UI → QmlBridge → SearchJob → core`；`core` / `app` 无 Qt；QML 不直接调用世界生成 / 搜索 / 覆盖求解；
  `QmlBridge` 是唯一 core↔QML 转换点（v0.3 新增版本 / 范围 / `biomeGrid` / `coverage`）。
- 源文案 468→**597 条**（三语各 597；中文源 key）；`scripts/i18n_extract.py` + `translations.json` → `.ts` → `lrelease` → 外部 `.qm` 不变；
  `QQmlEngine::retranslate()` 机制不变。2026-12-17 最终 597 条与翻译 / QA 结果见 `docs/qa-report.md` §31。
- **QML 中文源 key 继续编入 exe**（预期）；Bedrock 上游 C 追加 `linguist-vendored`（ADR 0007），不改变翻译策略；
  `biome_palette.cpp` 的群系英文名（canonical）与颜色不是用户 UI 文案，不走翻译。

## v0.3.1 复核（2026-12-17 晚）

- 源文案 597 → **642 条**（三语各 642；净 +45：精确档 / 96 提示 / D 行 / 地图修复 / MapPanel `精确 Y` 等）；`zh_CN` == 源，`en` / `zh_TW` 非空无 unfinished。
  `scripts/i18n_extract.py` + `translations.json` → `.ts` → `lrelease` → 外部 `.qm` 机制不变；exe 仍不内嵌 `.qm`；`.qm` 20:55:25。
- 隔离边界不变：`javaExact` / `javaPrecisionHint` / `versionOptions[].exact` 仍由 `QmlBridge` 把 core 状态转成 QML；QML 不调用 LowYSwampHut / 覆盖求解。
  新增 `LowYSwampHut` 上游 C 不动翻译；最终 i18n **25/25**（重打包后；QA §39–§53；v0.3.0 基线 597 条 / 25 checks）。v0.3.0 的 597 条描述为历史。
