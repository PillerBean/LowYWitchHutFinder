import QtQuick
import QtQuick.Layouts
import WitchFinder

AppModal {
    id: root

    function pct(v) { return v >= 0 ? v + "%" : "—" }

    title: qsTranslate("WitchFinder", "GPU 与硬件加速")
    subtitle: qsTranslate("WitchFinder", "CPU 搜索已可用 · OpenCL / GPU 加速仍在评估中")
    iconName: "target"
    cardWidth: 640
    cardHeight: 620
    footerHint: qsTranslate("WitchFinder", "OpenCL / GPU 加速 · 评估中 · 搜索当前始终使用 CPU")

    Rectangle {
        Layout.fillWidth: true
        height: 74
        radius: 10
        color: Theme.surface2
        border.width: 1
        border.color: Theme.line

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 12

            ColumnLayout {
                spacing: 2
                Text {
                    text: qsTranslate("WitchFinder", "当前搜索后端")
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                }
                RowLayout {
                    spacing: 7
                    Text {
                        text: "CPU"
                        color: Theme.ink
                        font.family: Theme.monoFamily
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                    StatusPill { text: qsTranslate("WitchFinder", "使用中"); tone: "ok"; dot: true }
                }
            }
            Rectangle { width: 1; height: 38; color: Theme.line }
            ColumnLayout {
                spacing: 2
                Text {
                    text: qsTranslate("WitchFinder", "OpenCL / GPU 加速")
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                }
                RowLayout {
                    spacing: 7
                    Text {
                        text: backend.gpuAvailable ? qsTranslate("WitchFinder", "可用") : qsTranslate("WitchFinder", "未接入")
                        color: Theme.ink
                        font.family: Theme.monoFamily
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                    StatusPill { text: qsTranslate("WitchFinder", "评估中"); tone: "amber" }
                }
            }
            Item { Layout.fillWidth: true }
        }
    }

    SettingsRow {
        title: qsTranslate("WitchFinder", "GPU 预览开关")
        hint: qsTranslate("WitchFinder", "仅保存界面预览状态；搜索始终使用 CPU，不会改变结果或速度")
        AppSwitch {
            checked: backend.gpuEnabled
            enabled: !backend.running
            onToggled: backend.gpuEnabled = nextChecked
        }
    }

    Text {
        Layout.fillWidth: true
        text: qsTranslate("WitchFinder", "v0.3 的 Java 与 Bedrock 搜索都使用 CPU 多线程；OpenCL 后端尚未移植，GPU 开关不会启用任何 GPU 计算。待准确性里程碑完成后再评估 GPU 加速。")
        color: Theme.ink2
        font.family: Theme.fontFamily
        font.pixelSize: 10
        wrapMode: Text.Wrap
        lineHeight: 1.45
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 3
        columnSpacing: 8
        rowSpacing: 8

        Repeater {
            model: [
                { k: qsTranslate("WitchFinder", "逻辑核心"), v: String(backend.hardwareThreads) },
                { k: qsTranslate("WitchFinder", "搜索线程"), v: String(backend.threadCount) },
                { k: qsTranslate("WitchFinder", "CPU 占用"), v: root.pct(backend.cpuPercent) },
                { k: qsTranslate("WitchFinder", "GPU 占用"), v: root.pct(backend.gpuPercent) },
                { k: qsTranslate("WitchFinder", "内存占用"), v: root.pct(backend.ramPercent) },
                { k: qsTranslate("WitchFinder", "搜索状态"), v: backend.running ? qsTranslate("WitchFinder", "运行中") : qsTranslate("WitchFinder", "空闲") }
            ]
            delegate: Rectangle {
                Layout.fillWidth: true
                height: 56
                radius: 9
                color: Theme.surface2
                border.width: 1
                border.color: Theme.line

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 11
                    anchors.topMargin: 8
                    spacing: 1
                    Text {
                        text: modelData.k
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                    }
                    Text {
                        text: modelData.v
                        color: Theme.ink
                        font.family: Theme.monoFamily
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }
                }
            }
        }
    }

    InfoSection {
        heading: qsTranslate("WitchFinder", "规划路线")
        lines: [
            qsTranslate("WitchFinder", "OpenCL 设备探测与能力评估 → 搜索内核移植 → 与 CPU 结果逐位对拍 → 提供可切换的 GPU 后端。"),
            qsTranslate("WitchFinder", "在接入并验证之前，界面会一直标注「评估中 / 预览」；硬件面板与 GPU 状态页仅展示当前状态。")
        ]
    }
}
