import QtQuick
import QtQuick.Layouts
import WitchFinder

AppModal {
    id: root

    title: qsTranslate("WitchFinder", "更多选项")
    subtitle: qsTranslate("WitchFinder", "更多版本、世界类型与精度设置（规划中）")
    iconName: "sliders"
    cardWidth: 640
    cardHeight: 610
    footerHint: qsTranslate("WitchFinder", "当前实际搜索：Java 26.3 · 普通世界 · 区域 −512…511 · 估算 Y ≤ −40")

    Rectangle {
        Layout.fillWidth: true
        height: 44
        radius: 10
        color: Theme.amberSoft
        border.width: 1
        border.color: Theme.alpha(Theme.amber, 0.32)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 8

            AppIcon { name: "info"; iconSize: 15; tone: "auto"; Layout.alignment: Qt.AlignVCenter }
            Text {
                Layout.fillWidth: true
                text: qsTranslate("WitchFinder", "以下选项在当前版本固定或尚未接入，修改它们不会改变实际搜索行为。")
                color: Theme.ink2
                font.family: Theme.fontFamily
                font.pixelSize: 10
                wrapMode: Text.Wrap
            }
        }
    }

    Repeater {
        model: [
            { title: qsTranslate("WitchFinder", "游戏版本"), value: "26.3", hint: qsTranslate("WitchFinder", "仅支持 Java 26.3；1.18.x / 1.19.x–26.2 等更多版本规划中") },
            { title: qsTranslate("WitchFinder", "世界类型"), value: qsTranslate("WitchFinder", "普通世界"), hint: qsTranslate("WitchFinder", "巨型生物群系、单一沼泽群系规划中") },
            { title: qsTranslate("WitchFinder", "精度模式"), value: qsTranslate("WitchFinder", "地形估算"), hint: qsTranslate("WitchFinder", "真实生成精确验证规划中；当前全部结果为估算") },
            { title: qsTranslate("WitchFinder", "线程数"), value: backend.threadCount + qsTranslate("WitchFinder", " 线程（自动）"), hint: qsTranslate("WitchFinder", "逻辑核心 ") + backend.hardwareThreads + qsTranslate("WitchFinder", "；自定义线程数规划中") },
            { title: qsTranslate("WitchFinder", "范围预设"), value: qsTranslate("WitchFinder", "区域 −512…511"), hint: qsTranslate("WitchFinder", "附近 / 局部 / 全局 / 世界预设规划中；v0.2 固定为当前范围") },
            { title: qsTranslate("WitchFinder", "最大结果数"), value: qsTranslate("WitchFinder", "全部"), hint: qsTranslate("WitchFinder", "限制返回数量规划中") },
            { title: qsTranslate("WitchFinder", "平台"), value: "Java", hint: qsTranslate("WitchFinder", "基岩版搜索将在后续版本接入（界面预览）") }
        ]
        delegate: Rectangle {
            Layout.fillWidth: true
            height: 52
            radius: 9
            color: Theme.surface2
            border.width: 1
            border.color: Theme.line

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 10

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        text: modelData.title
                        color: Theme.ink2
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.hint
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                }
                Text {
                    text: modelData.value
                    color: Theme.ink
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                }
                StatusPill {
                    text: qsTranslate("WitchFinder", "规划中")
                    tone: "amber"
                }
            }
        }
    }
}
