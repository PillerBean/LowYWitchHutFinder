import QtQuick
import QtQuick.Layouts
import WitchFinder

AppModal {
    id: root

    title: qsTranslate("WitchFinder", "低 Y 条件说明")
    subtitle: qsTranslate("WitchFinder", "v0.2 的全部筛选条件与「估算 Y」的含义")
    iconName: "sliders"
    cardWidth: 720
    cardHeight: 660
    footerHint: qsTranslate("WitchFinder", "估算结果仅供筛选参考，请进游戏确认")

    Rectangle {
        Layout.fillWidth: true
        height: 54
        radius: 10
        color: Theme.brand50
        border.width: 1
        border.color: Theme.lineStrong

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10

            Text {
                text: qsTranslate("WitchFinder", "当前门槛")
                color: Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: 10
            }
            Text {
                text: qsTranslate("WitchFinder", "估算 Y ≤ ") + backend.threshold
                color: Theme.brandText
                font.family: Theme.monoFamily
                font.pixelSize: 19
                font.weight: Font.DemiBold
            }
            Item { Layout.fillWidth: true }
            StatusPill {
                text: qsTranslate("WitchFinder", "固定条件")
                tone: "brand"
                dot: true
            }
        }
    }

    InfoSection {
        heading: qsTranslate("WitchFinder", "当前公式（近似）")
        lines: [
            qsTranslate("WitchFinder", "先用 cubiomes 26.3 等效算法求每个区域的女巫小屋候选原点，并检查群系是否为沼泽（群系门）。"),
            qsTranslate("WitchFinder", "按朝向取 footprint：南 / 北 → 7×9，东 / 西 → 9×7（X×Z，共 63 列）。"),
            qsTranslate("WitchFinder", "对 footprint 的 63 列取 cubiomes 等效 26.3 地形噪声的地表高度，求和后整数除以 63（向零取整），得到「估算 Y」。"),
            qsTranslate("WitchFinder", "只保留估算 Y ≤ −40 的候选，并按估算 Y 升序、再按 X 与 Z 升序输出。")
        ]
    }

    InfoSection {
        heading: qsTranslate("WitchFinder", "不包含什么")
        lines: [
            qsTranslate("WitchFinder", "不含雕刻层（carver）、含水层（aquifer）、真实结构 piece 生成与碰撞；因此它不是官方精确结构高度，也不是玩家站立脚底 Y。"),
            qsTranslate("WitchFinder", "不保证候选在游戏中一定生成，也不保证找到所有可能的小屋。请把它当作候选筛选工具，并进游戏确认。")
        ]
    }

    InfoSection {
        heading: qsTranslate("WitchFinder", "误差实测（11 个参考点）")
        lines: [
            qsTranslate("WitchFinder", "8/11 完全一致 · 10/11 误差 ≤1 格 · 11/11 误差 ≤10 格；平均绝对偏差 1.0 格，最大偏差为第 11 点的 −9 格。"),
            qsTranslate("WitchFinder", "已知种子 -143551518615525778 的 (15008, -2784)：估算 Y −55，公开参考约 −54（偏差 −1）。"),
            qsTranslate("WitchFinder", "11 个参考点分布在全图；当前固定范围约 ±262,144 格，只覆盖其中的第 2 点。")
        ]
    }

    InfoSection {
        heading: qsTranslate("WitchFinder", "规划中（当前不参与筛选）")
        lines: [
            qsTranslate("WitchFinder", "真实生成验证（官方 26.3 oracle）：规划中，结果表中的「验证」目前只标记为「估算」。"),
            qsTranslate("WitchFinder", "可建农场评分、覆盖率与 AFK 挂机点：规划中，结果表中的「农场」列目前显示为「—」。")
        ]
    }
}
