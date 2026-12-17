import QtQuick
import QtQuick.Layouts
import WitchFinder

AppModal {
    id: root

    title: qsTranslate("WitchFinder", "帮助与快速开始")
    subtitle: qsTranslate("WitchFinder", "第一次使用 WitchFinder？三步找到低 Y 女巫小屋候选")
    iconName: "help"
    cardWidth: 720
    cardHeight: 650
    footerHint: qsTranslate("WitchFinder", "Esc / 点击遮罩关闭")

    InfoSection {
        heading: qsTranslate("WitchFinder", "快速开始")
        lines: [
            qsTranslate("WitchFinder", "① 在「搜索工作台」填写世界种子（例如 -143551518615525778），然后点击「开始搜索」。"),
            qsTranslate("WitchFinder", "② 等待进度到 100%；运行中可以点击「取消」，已经找到的结果会保留。"),
            qsTranslate("WitchFinder", "③ 在「结果」中点击任意一行即可复制 /tp 命令；选中行后，地图会高亮对应的命中点。")
        ]
    }

    InfoSection {
        heading: qsTranslate("WitchFinder", "当前版本（v0.2）提供什么")
        lines: [
            qsTranslate("WitchFinder", "Minecraft Java 26.3 · 普通世界；搜索范围固定为区域 −512…511（1,048,576 个区域，约 ±262,144 方块）。"),
            qsTranslate("WitchFinder", "仅保留估算 Y ≤ −40 的候选，并按「估算 Y 升序 → X 升序 → Z 升序」排列。"),
            qsTranslate("WitchFinder", "基岩版、种子列表、农场规划、真实生成验证与 OpenCL 加速目前都是预览/规划中，不会产生结果。")
        ]
    }

    InfoSection {
        heading: qsTranslate("WitchFinder", "结果可信度")
        lines: [
            qsTranslate("WitchFinder", "估算 Y 是按实际朝向的 7×9 或 9×7 footprint，在 cubiomes 等效 26.3 地形噪声下取地表高度并平均（整数截断）。它不是游戏内精确高度，也不含雕刻层、含水层与真实结构生成。"),
            qsTranslate("WitchFinder", "11 个参考点中 8 个完全一致、10 个误差 ≤1 格、11 个误差 ≤10 格；第 11 点偏差 −9 格。已知种子 -143551518615525778 的估算 Y 为 −55，公开参考约 −54。"),
            qsTranslate("WitchFinder", "结果仅用于筛选候选，不保证进游戏一定生成；建议进游戏确认。")
        ]
    }

    InfoSection {
        heading: qsTranslate("WitchFinder", "离线与隐私")
        lines: [
            qsTranslate("WitchFinder", "不收集遥测、不联网搜索。只有当你点击「检查更新」时才会访问 GitHub Releases。"),
            qsTranslate("WitchFinder", "更完整的公式与误差说明见「低 Y 筛选 → 条件说明」；快捷键：F11 全屏、Ctrl+` 活动栏、Esc 关闭弹层。")
        ]
    }
}
