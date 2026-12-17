import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import WitchFinder

// Placeholder page: batch seed screening is visible but not wired in v0.3.
Item {
    id: page

    readonly property int leftWidth: Math.max(300, Math.min(360, width * 0.35))
    property string seedsText: ""
    property int previewPlatform: 0

    function lines() {
        return page.seedsText.length > 0 ? page.seedsText.split("\n") : []
    }
    function stats() {
        const ls = page.lines()
        let valid = 0
        let ignored = 0
        for (let i = 0; i < ls.length; ++i) {
            const t = ls[i].trim()
            if (t.length === 0 || t.charAt(0) === "#") continue
            if (/^[+-]?\d{1,20}$/.test(t)) valid += 1
            else ignored += 1
        }
        return { total: ls.length, valid: valid, ignored: ignored }
    }
    function copyStats() {
        const _localeTag = backend.locale
        const s = page.stats()
        let text = qsTranslate("WitchFinder", "已输入 ") + s.total + qsTranslate("WitchFinder", " 行")
        text += "  ·  " + qsTranslate("WitchFinder", "有效种子 ") + s.valid + qsTranslate("WitchFinder", " 个")
        if (s.ignored > 0) text += "  ·  " + qsTranslate("WitchFinder", "忽略 ") + s.ignored + qsTranslate("WitchFinder", " 行")
        text += qsTranslate("WitchFinder", "（预览计数）")
        return text
    }

    function notify(title, detail) {
        toast.show(title, detail, "info")
    }

    function loadSample() {
        page.seedsText = "-143551518615525778\n123456789\n# " + qsTranslate("WitchFinder", "每行一个种子；# 开头为注释")
        toast.show(qsTranslate("WitchFinder", "已填入示例种子"), qsTranslate("WitchFinder", "预览：不会启动批量筛选"), "success")
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 12
        anchors.bottomMargin: 8
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 1
                Text {
                    text: qsTranslate("WitchFinder", "种子列表")
                    color: Theme.ink
                    font.family: Theme.fontFamily
                    font.pixelSize: 21
                    font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: qsTranslate("WitchFinder", "一次批量筛选多个种子，汇总各版本的低 Y 命中与覆盖结果（批量筛选规划中）。")
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                }
            }
            StatusPill { text: qsTranslate("WitchFinder", "预览"); tone: "amber"; dot: true }
            Text {
                text: qsTranslate("WitchFinder", "不会生成结果")
                color: Theme.faint
                font.family: Theme.fontFamily
                font.pixelSize: 10
            }
        }

        // preview banner
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: bannerCol.implicitHeight + 20
            radius: 11
            color: Theme.amberSoft
            border.width: 1
            border.color: Theme.alpha(Theme.amber, 0.32)

            RowLayout {
                id: bannerCol
                anchors.fill: parent
                anchors.leftMargin: 13
                anchors.rightMargin: 13
                anchors.topMargin: 10
                anchors.bottomMargin: 10
                spacing: 9

                AppIcon { name: "warning"; iconSize: 17; tone: "auto"; Layout.alignment: Qt.AlignTop; Layout.topMargin: 1 }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    RowLayout {
                        spacing: 7
                        Text {
                            text: qsTranslate("WitchFinder", "预览 · 批量筛选尚未接入")
                            color: Theme.ink
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                        StatusPill { text: qsTranslate("WitchFinder", "规划中"); tone: "amber" }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTranslate("WitchFinder", "以下为界面预览：可以编辑或粘贴种子列表，但不会启动批量搜索，也不会生成任何结果。当前可用的真实功能是「搜索工作台」的单种子搜索（Java 多版本低 Y、Bedrock 球壳覆盖与可调范围）。")
                        color: Theme.ink2
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        wrapMode: Text.Wrap
                        lineHeight: 1.4
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            // ---------------- left column ----------------
            ColumnLayout {
                Layout.preferredWidth: page.leftWidth
                Layout.minimumWidth: page.leftWidth
                Layout.maximumWidth: page.leftWidth
                Layout.fillHeight: true
                spacing: 7

                Flickable {
                    id: leftFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: width
                    contentHeight: leftCol.implicitHeight + 2
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height

                    WheelHandler {
                        onWheel: (event) => {
                            const maxY = Math.max(0, leftFlick.contentHeight - leftFlick.height)
                            leftFlick.contentY = Math.max(0, Math.min(maxY, leftFlick.contentY - event.angleDelta.y * 0.6))
                            event.accepted = true
                        }
                    }
                    ScrollBar.vertical: AppScrollBar { policy: ScrollBar.AsNeeded }

                    ColumnLayout {
                        id: leftCol
                        width: leftFlick.width - 9
                        spacing: 9

                        AppCard {
                            Layout.fillWidth: true
                            title: qsTranslate("WitchFinder", "种子列表")
                            tag: qsTranslate("WitchFinder", "预览")
                            hint: qsTranslate("WitchFinder", "每行一个种子")

                            Rectangle {
                                Layout.fillWidth: true
                                height: 128
                                radius: 9
                                color: Theme.surface2
                                border.width: 1
                                border.color: seedArea.activeFocus ? Theme.brand500 : Theme.line

                                ScrollView {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    clip: true
                                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                                    ScrollBar.vertical: AppScrollBar { policy: ScrollBar.AsNeeded }

                                    TextArea {
                                        id: seedArea
                                        width: parent.width
                                        height: Math.max(implicitHeight, 110)
                                        text: page.seedsText
                                        placeholderText: qsTranslate("WitchFinder", "每行一个世界种子，例如：\n-143551518615525778\n123456789\n# 以 # 开头的行视为注释")
                                        color: Theme.ink
                                        placeholderTextColor: Theme.faint
                                        selectionColor: Theme.brand600
                                        selectedTextColor: "#FFFFFF"
                                        wrapMode: TextEdit.NoWrap
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 11
                                        background: null
                                        onTextChanged: if (text !== page.seedsText) page.seedsText = text
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: page.copyStats()
                                color: page.stats().ignored > 0 ? Theme.amber : (page.stats().valid > 0 ? Theme.brandText : Theme.muted)
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 5

                                AppButton {
                                    text: qsTranslate("WitchFinder", "导入 TXT")
                                    iconName: "upload"
                                    small: true
                                    onClicked: page.notify(qsTranslate("WitchFinder", "导入 TXT · 规划中"),
                                                          qsTranslate("WitchFinder", "批量筛选接入后可读取 .txt；现在可直接在上方粘贴种子。"))
                                }
                                AppButton {
                                    text: qsTranslate("WitchFinder", "粘贴示例")
                                    iconName: "download"
                                    small: true
                                    ghost: true
                                    onClicked: page.loadSample()
                                }
                                AppButton {
                                    text: qsTranslate("WitchFinder", "清空")
                                    iconName: "trash"
                                    small: true
                                    ghost: true
                                    enabled: page.seedsText.length > 0
                                    onClicked: page.seedsText = ""
                                }
                                Item { Layout.fillWidth: true }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: qsTranslate("WitchFinder", "支持空行与 # 注释；每行一个 64 位有符号整数种子。以上计数仅为本地预览。")
                                color: Theme.faint
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                wrapMode: Text.Wrap
                                lineHeight: 1.35
                            }
                        }

                        AppCard {
                            Layout.fillWidth: true
                            title: qsTranslate("WitchFinder", "筛选条件")
                            tag: qsTranslate("WitchFinder", "跟随工作台")
                            hint: qsTranslate("WitchFinder", "与单种子一致")

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                SegmentedControl {
                                    Layout.fillWidth: true
                                    options: ["Java", qsTranslate("WitchFinder", "基岩版")]
                                    currentIndex: page.previewPlatform
                                    onActivated: function(index) { page.previewPlatform = index }
                                }
                                AppComboBox {
                                    Layout.preferredWidth: 92
                                    model: [qsTranslate("WitchFinder", "跟随当前平台")]
                                    currentIndex: 0
                                    enabled: false
                                }
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                visible: page.previewPlatform === 1
                                height: 30
                                radius: 8
                                color: Theme.amberSoft
                                border.width: 1
                                border.color: Theme.alpha(Theme.amber, 0.32)
                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 9
                                    verticalAlignment: Text.AlignVCenter
                                    text: qsTranslate("WitchFinder", "Bedrock 批量筛选尚未接入（界面预览）；单种子 Bedrock 覆盖搜索已可用")
                                    color: Theme.ink2
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    elide: Text.ElideRight
                                }
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: 2
                                columnSpacing: 12
                                rowSpacing: 6

                                Repeater {
                                    model: {
                                        const _l = backend.locale
                                        if (page.previewPlatform === 1) {
                                            return [
                                                { k: qsTranslate("WitchFinder", "世界类型"), v: qsTranslate("WitchFinder", "普通世界") },
                                                { k: qsTranslate("WitchFinder", "版本"), v: qsTranslate("WitchFinder", "跟随工作台（按平台分组）") },
                                                { k: qsTranslate("WitchFinder", "搜索范围"), v: qsTranslate("WitchFinder", "跟随工作台（自定义中心 / 半径）") },
                                                { k: qsTranslate("WitchFinder", "覆盖模型"), v: qsTranslate("WitchFinder", "球壳 24 格内径 · 模拟距离跟随工作台") },
                                                { k: qsTranslate("WitchFinder", "排序"), v: qsTranslate("WitchFinder", "覆盖数量优先（单方案）") },
                                                { k: qsTranslate("WitchFinder", "线程"), v: backend.threadCount + qsTranslate("WitchFinder", " 线程（自动）") }
                                            ]
                                        }
                                        return [
                                            { k: qsTranslate("WitchFinder", "世界类型"), v: qsTranslate("WitchFinder", "普通世界") },
                                            { k: qsTranslate("WitchFinder", "版本"), v: qsTranslate("WitchFinder", "跟随工作台（按平台分组）") },
                                            { k: qsTranslate("WitchFinder", "搜索范围"), v: qsTranslate("WitchFinder", "跟随工作台（自定义中心 / 半径）") },
                                            { k: qsTranslate("WitchFinder", "Y 门槛"), v: qsTranslate("WitchFinder", "估算 Y ≤ −40") },
                                            { k: qsTranslate("WitchFinder", "排序"), v: qsTranslate("WitchFinder", "估算 Y 升序") },
                                            { k: qsTranslate("WitchFinder", "线程"), v: backend.threadCount + qsTranslate("WitchFinder", " 线程（自动）") }
                                        ]
                                    }
                                    delegate: RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 7
                                        Text {
                                            Layout.preferredWidth: 52
                                            text: modelData.k
                                            color: Theme.muted
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 9
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.v
                                            color: Theme.ink2
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            elide: Text.ElideRight
                                        }
                                    }
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: qsTranslate("WitchFinder", "批量筛选将复用与单种子搜索相同的平台 / 版本 / 范围与估算或覆盖规则；每个种子独立输出。")
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                wrapMode: Text.Wrap
                                lineHeight: 1.4
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    AppButton {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        text: qsTranslate("WitchFinder", "开始筛选")
                        iconName: "play"
                        primary: true
                        enabled: false
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTranslate("WitchFinder", "批量筛选尚未接入 · 当前不会启动搜索；请使用「搜索工作台」进行单种子搜索。")
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        wrapMode: Text.Wrap
                        lineHeight: 1.3
                    }
                }
            }

            // ---------------- right column ----------------
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumHeight: 180
                color: Theme.surface
                radius: Theme.radius
                border.width: 1
                border.color: Theme.line

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 14
                        Layout.rightMargin: 10
                        Layout.topMargin: 9
                        Layout.bottomMargin: 7
                        spacing: 7

                        Text {
                            text: qsTranslate("WitchFinder", "筛选结果")
                            color: Theme.ink
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                        }
                        StatusPill { text: qsTranslate("WitchFinder", "预览"); tone: "amber" }
                        Item { Layout.fillWidth: true }
                        AppButton {
                            text: qsTranslate("WitchFinder", "导出 CSV")
                            iconName: "download"
                            small: true
                            enabled: false
                            ToolTip.visible: hovered
                            ToolTip.text: qsTranslate("WitchFinder", "批量筛选接入后可导出 CSV（规划中）")
                        }
                    }

                    Rectangle { Layout.fillWidth: true; Layout.leftMargin: 10; Layout.rightMargin: 10; height: 1; color: Theme.line }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 16
                        Layout.rightMargin: 14
                        Layout.topMargin: 8
                        Layout.bottomMargin: 6
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: qsTranslate("WitchFinder", "种子")
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                        }
                        Text {
                            Layout.preferredWidth: 74
                            text: qsTranslate("WitchFinder", "状态")
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            horizontalAlignment: Text.AlignHCenter
                        }
                        Text {
                            Layout.preferredWidth: 56
                            text: qsTranslate("WitchFinder", "命中")
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            horizontalAlignment: Text.AlignHCenter
                        }
                        Text {
                            Layout.preferredWidth: 86
                            text: qsTranslate("WitchFinder", "最低估算 Y")
                            color: Theme.muted
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            horizontalAlignment: Text.AlignRight
                        }
                    }

                    Rectangle { Layout.fillWidth: true; Layout.leftMargin: 10; Layout.rightMargin: 10; height: 1; color: Theme.line; opacity: 0.8 }

                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        Column {
                            anchors.centerIn: parent
                            width: Math.min(parent.width - 44, 400)
                            spacing: 8

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 54
                                height: 54
                                radius: 17
                                color: Theme.alpha(Theme.amber, 0.10)
                                border.width: 1
                                border.color: Theme.alpha(Theme.amber, 0.28)
                                AppIcon { anchors.centerIn: parent; name: "grid"; iconSize: 23; tone: "auto"; opacity: 0.85 }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: qsTranslate("WitchFinder", "批量筛选尚未接入")
                                color: Theme.ink2
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                        text: qsTranslate("WitchFinder", "接入后，这里会显示每个种子的状态与命中 / 覆盖摘要。")
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                wrapMode: Text.Wrap
                                lineHeight: 1.4
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: qsTranslate("WitchFinder", "当前页面仅用于展示布局与交互预览，不会生成结果。")
                                color: Theme.faint
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                wrapMode: Text.Wrap
                                lineHeight: 1.4
                            }
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                height: 24
                                width: planChip.implicitWidth + 20
                                radius: 12
                                color: Theme.surface2
                                border.width: 1
                                border.color: Theme.line
                                Text {
                                    id: planChip
                                    anchors.centerIn: parent
                                    text: qsTranslate("WitchFinder", "规划流程：导入种子 → 并行筛选 → 导出命中种子 / CSV")
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                }
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        Layout.rightMargin: 12
                        Layout.bottomMargin: 10
                        height: 1
                        color: Theme.line
                        opacity: 0.7
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 14
                        Layout.rightMargin: 14
                        Layout.bottomMargin: 10
                        text: qsTranslate("WitchFinder", "导出命中种子（每行一个至少命中一次的种子）与结果 CSV 均为规划中；当前版本暂不提供批量导出。")
                        color: Theme.faint
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        wrapMode: Text.Wrap
                        lineHeight: 1.35
                    }
                }
            }
        }
    }

    ChatToast {
        id: toast
        parent: Overlay.overlay
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 56
        width: 360
    }
}
