import QtQuick
import QtQuick.Layouts
import WitchFinder

AppModal {
    id: root

    title: backend.isBedrock ? qsTranslate("WitchFinder", "Bedrock 覆盖规则") : qsTranslate("WitchFinder", "低 Y 条件说明")
    subtitle: backend.isBedrock
              ? qsTranslate("WitchFinder", "刷怪球壳覆盖模型、模拟距离与版本差异")
              : qsTranslate("WitchFinder", "Java 低 Y 筛选条件与「估算 Y」的含义")
    iconName: "sliders"
    cardWidth: 740
    cardHeight: 670
    footerHint: backend.isBedrock
                ? qsTranslate("WitchFinder", "覆盖结果基于几何模型，请进游戏验证")
                : qsTranslate("WitchFinder", "估算结果仅供筛选参考，请进游戏确认")

    // ---- current condition callout ----
    Rectangle {
        Layout.fillWidth: true
        height: 58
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
                text: backend.isBedrock ? qsTranslate("WitchFinder", "当前球壳") : qsTranslate("WitchFinder", "当前门槛")
                color: Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: 10
            }
            Text {
                Layout.fillWidth: true
                text: {
                    // bedrockSpawnHint also depends on the version group; read
                    // these so the binding refreshes on version / locale changes.
                    const _l = backend.locale
                    const _v = backend.versionId
                    const _d = backend.bedrockSimDistance
                    return backend.isBedrock
                           ? backend.bedrockSpawnHint
                           : qsTranslate("WitchFinder", "估算 Y ≤ ") + backend.threshold
                }
                color: Theme.brandText
                font.family: Theme.monoFamily
                font.pixelSize: backend.isBedrock ? 12 : 19
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
                elide: backend.isBedrock ? Text.ElideNone : Text.ElideRight
            }
            StatusPill {
                text: (backend.isBedrock ? "Bedrock · " : "Java · ") + backend.versionLabel
                tone: "brand"
                dot: true
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: scopeInfo.implicitHeight + 16
        radius: 8
        color: Theme.surface2
        border.width: 1
        border.color: Theme.line

        Text {
            id: scopeInfo
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 11
            anchors.rightMargin: 10
            anchors.topMargin: 8
            text: qsTranslate("WitchFinder", "当前有效范围：") + backend.scopeSummary
                  + qsTranslate("WitchFinder", "（单位：格；超出世界边界 ±29,999,984 的部分会裁剪）")
            color: Theme.muted
            font.family: Theme.fontFamily
            font.pixelSize: 9
            wrapMode: Text.Wrap
            lineHeight: 1.35
        }
    }

    // ======================= Java =======================
    InfoSection {
        visible: !backend.isBedrock
        heading: qsTranslate("WitchFinder", "当前公式（近似）")
        lines: [
            qsTranslate("WitchFinder", "先用所选版本的 cubiomes 等效算法求每个区域的女巫小屋候选原点，并检查群系是否为沼泽（群系门）。不同版本组对应各自的群系 / 群系算法。"),
            qsTranslate("WitchFinder", "按朝向取 footprint：南 / 北 → 7×9，东 / 西 → 9×7（X×Z，共 63 列）。"),
            qsTranslate("WitchFinder", "对 footprint 的 63 列取所选版本 cubiomes 等效地形噪声的地表高度，求和后整数除以 63（向零取整），得到「估算 Y」。"),
            qsTranslate("WitchFinder", "只保留估算 Y ≤ −40 的候选，并按估算 Y 升序、再按 X 与 Z 升序输出；「距中心」为小屋到搜索中心 (中心X, 中心Z) 的水平距离。")
        ]
    }

    InfoSection {
        visible: !backend.isBedrock
        heading: qsTranslate("WitchFinder", "不包含什么")
        lines: [
            qsTranslate("WitchFinder", "不含雕刻层（carver）、含水层（aquifer）、真实结构 piece 生成与碰撞；因此它不是官方精确结构高度，也不是玩家站立脚底 Y。"),
            qsTranslate("WitchFinder", "不保证候选在游戏中一定生成，也不保证找到所有可能的小屋。请把它当作候选筛选工具，并进游戏确认。")
        ]
    }

    InfoSection {
        visible: !backend.isBedrock
        heading: qsTranslate("WitchFinder", "误差参考（26.4 · 11 个参考点）")
        lines: [
            qsTranslate("WitchFinder", "26.4 复测：8/11 完全一致 · 10/11 误差 ≤1 格 · 11/11 误差 ≤10 格；平均绝对偏差 1.0 格，最大偏差为第 11 点的 −9 格（与 26.3 旧参考结果一致）。"),
            qsTranslate("WitchFinder", "已知种子 -143551518615525778 的 (15008, -2784)：估算 Y −55，公开参考约 −54（偏差 −1）。"),
            qsTranslate("WitchFinder", "参考点分布在全图；搜索范围已可调，默认中心 (0, 0)、半径 262,144 格，只覆盖其中的第 2 点。其他版本组沿用同一套 footprint 估算方法，精度可能不同，请进游戏确认。")
        ]
    }

    InfoSection {
        visible: !backend.isBedrock
        heading: qsTranslate("WitchFinder", "规划中（当前不参与筛选）")
        lines: [
            qsTranslate("WitchFinder", "真实生成验证（官方 oracle）：规划中，结果表中的「验证」目前只标记为「估算」。"),
            qsTranslate("WitchFinder", "可建农场评分、覆盖率与 AFK 挂机点：规划中，结果表中的「农场」列目前显示为「—」。")
        ]
    }

    // ======================= Bedrock =======================
    InfoSection {
        visible: backend.isBedrock
        heading: qsTranslate("WitchFinder", "覆盖模型（几何近似）")
        lines: [
            qsTranslate("WitchFinder", "以建议 AFK 中心为原点，统计水平欧氏距离 d 满足「内半径 24 格 < d ≤ 外半径」且通过区块限制的沼泽小屋结构原点数量；只输出覆盖数量最多的一个 AFK 中心方案。"),
            qsTranslate("WitchFinder", "现代模型（1.16–1.17.41 起，1.16 早期按近似处理）：模拟距离 D = 4 时外半径为 44 格、无额外区块限制；D > 4 时外半径为 128 格，并要求玩家与小屋所在区块的 taxicab 距离 ≤ D−1。"),
            qsTranslate("WitchFinder", "旧版模型（0.14–1.14 等早期版本组）：球壳约 24–54 格、忽略模拟距离；1.16–1.17.41 组起已随模拟距离变化（1.16.100 起），1.16 早期为近似。"),
            qsTranslate("WitchFinder", "结果给出覆盖数、建议 AFK 中心、覆盖小屋列表（按距离升序）、扫到的沼泽小屋总数与球壳参数；不估算 Y，/tp 命令的 Y 使用 ~ 以保持当前高度。")
        ]
    }

    InfoSection {
        visible: backend.isBedrock
        heading: qsTranslate("WitchFinder", "版本与近似")
        lines: [
            qsTranslate("WitchFinder", "版本按群系算法变化分组；模拟距离 D 的取值范围为 4–12（默认取游戏默认值 4），修改 D 或版本会清空当前结果。"),
            qsTranslate("WitchFinder", "0.14–0.16 版本组的群系上色与生成按上游 1.0 近似（界面会标注「近似」）；旧版球壳（0.14–1.14 等早期组）仅以 24–54 格近似，忽略模拟距离。")
        ]
    }

    InfoSection {
        visible: backend.isBedrock
        heading: qsTranslate("WitchFinder", "不包含什么 / 规划中")
        lines: [
            qsTranslate("WitchFinder", "不模拟真实刷怪、生物上限、洞穴层、基岩层或玩家可达性，也未建模 1.20.50 之前的 96 格边界行为与结构碰撞；不是官方精确结果。"),
            qsTranslate("WitchFinder", "真实生成验证、可建农场评分与覆盖率（含平台 / 挂机安全点）仍为规划中；覆盖方案仅用于筛选 AFK 中心候选，建议进游戏验证。")
        ]
    }
}
