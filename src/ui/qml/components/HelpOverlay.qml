import QtQuick
import QtQuick.Layouts
import WitchFinder

AppModal {
    id: root

    title: qsTranslate("WitchFinder", "帮助与快速开始")
    subtitle: qsTranslate("WitchFinder", "第一次使用 WitchFinder？三步找到女巫小屋候选或 Bedrock 覆盖方案")
    iconName: "help"
    cardWidth: 740
    cardHeight: 650
    footerHint: qsTranslate("WitchFinder", "Esc / 点击遮罩关闭")

    InfoSection {
        heading: qsTranslate("WitchFinder", "快速开始")
        lines: [
            qsTranslate("WitchFinder", "① 在「搜索设置」选择平台（Java / 基岩版）与游戏版本；平台切换后版本列表与默认版本会自动切换。"),
            qsTranslate("WitchFinder", "② 填写世界种子（例如 -143551518615525778），在「搜索范围」设置中心 X / Z 与半径 R；超出世界边界 ±29,999,984 的部分会自动裁剪。"),
            qsTranslate("WitchFinder", "③ 点击「开始搜索」：Java 按估算 Y 筛选低 Y 候选；Bedrock 在「Bedrock 覆盖搜索」中设置模拟距离，求解覆盖最多小屋的 AFK 中心。"),
            qsTranslate("WitchFinder", "④ 结果中点击任意一行可复制 /tp（Bedrock 的 Y 使用 ~）；选中行后地图会高亮命中 / 覆盖小屋，也可用「验证候选」查看验证入口（规划中）。")
        ]
    }

    InfoSection {
        heading: qsTranslate("WitchFinder", "当前版本（v0.3）提供什么")
        lines: [
            qsTranslate("WitchFinder", "Java：按群系算法变化分组的多个正式版本（完整列表与当前选择见「搜索设置」下拉，新→旧，默认取最新组）；仅保留估算 Y ≤ −40 的候选，按「估算 Y 升序 → X 升序 → Z 升序」排列。"),
            qsTranslate("WitchFinder", "Bedrock：按群系算法变化分组的多个正式版本（完整列表与当前选择见下拉；0.14–0.16 会标注「近似」）；按 24 格内径的刷怪球壳与模拟距离 D（4–12，默认取游戏默认值 4，可在「Bedrock 覆盖搜索」调整）求解覆盖数量最多的单方案。"),
            qsTranslate("WitchFinder", "搜索范围：中心 X / Z 可调，半径为正方形半边长；Java 上限 30,000,000 格，Bedrock 上限 2,097,152 格，并按世界边界裁剪。有效范围、区域数与区域边界会实时显示。"),
            qsTranslate("WitchFinder", "地图：按当前版本、种子与可视范围绘制真实群系颜色（y=63 采样），并显示有效搜索框、区域网格、命中点 / 覆盖球壳、覆盖小屋与群系图例；无种子或群系不可用时保留紫色底图。"),
            qsTranslate("WitchFinder", "种子列表（批量筛选）、农场规划、真实生成验证、OpenCL 加速与范围预设档位目前仍是预览 / 规划中，不会产生结果。")
        ]
    }

    InfoSection {
        heading: qsTranslate("WitchFinder", "结果可信度")
        lines: [
            qsTranslate("WitchFinder", "Java 估算 Y：按实际朝向的 7×9 或 9×7 footprint，在所选版本的 cubiomes 等效地形噪声下取地表高度并平均（整数截断）。它不是游戏内精确高度，也不含雕刻层、含水层与真实结构生成。误差参考（26.4 · 11 个参考点，26.3 旧参考一致）：8 个完全一致、10 个误差 ≤1 格、11 个误差 ≤10 格，最大偏差 −9 格；其他版本组的实际精度请以游戏内验证为准。"),
            qsTranslate("WitchFinder", "Bedrock 覆盖：按水平欧氏距离的球壳几何模型估算（内半径 24 格）。现代模型（1.16–1.17.41 起，1.16 早期为近似）：D = 4 时 24–44 格、D > 4 时 24–128 格并附加区块 taxicab ≤ D−1；旧版模型（0.14–1.14 组）：约 24–54 格并忽略模拟距离。不模拟真实刷怪，也未建模 1.20.50 之前的 96 格边界行为，不估算 Y。"),
            qsTranslate("WitchFinder", "0.14–0.16 版本组的群系上色与生成按上游 1.0 近似；Bedrock 的覆盖结果与 Java 的估算 Y 都只是筛选依据，建议进游戏验证。")
        ]
    }

    InfoSection {
        heading: qsTranslate("WitchFinder", "离线与隐私")
        lines: [
            qsTranslate("WitchFinder", "不收集遥测、不联网搜索。只有当你点击「检查更新」时才会访问 GitHub Releases。"),
            qsTranslate("WitchFinder", "更完整的公式与规则说明见「条件说明 / 规则说明」；快捷键：F11 全屏、Ctrl+` 活动栏、Esc 关闭弹层。")
        ]
    }
}
