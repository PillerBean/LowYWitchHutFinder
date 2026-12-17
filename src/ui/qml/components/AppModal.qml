import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import WitchFinder

// Shared modal shell: translucent backdrop, rounded card, header, scrollable
// content column, footer with optional primary action + close. Esc closes.
Item {
    id: root

    property bool opened: false
    property string title: ""
    property string subtitle: ""
    property string iconName: "info"
    property int cardWidth: 620
    property int cardHeight: 520
    property string footerHint: ""
    property string primaryText: ""
    property string primaryIcon: ""
    property bool primaryEnabled: true
    property bool primaryBusy: false
    default property alias content: bodyColumn.data
    signal primaryClicked()

    visible: opened || opacity > 0.001
    enabled: opened
    opacity: opened ? 1 : 0
    scale: opened ? 1 : 0.985
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    z: 200

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        MouseArea {
            anchors.fill: parent
            onClicked: root.opened = false
        }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(root.cardWidth, parent.width - 40)
        height: Math.min(root.cardHeight, parent.height - 40)
        radius: 16
        color: Theme.paper
        border.width: 1
        border.color: Theme.lineStrong

        MouseArea {
            anchors.fill: parent
            z: -1
            onClicked: {}
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 20
                Layout.rightMargin: 14
                Layout.topMargin: 14
                Layout.bottomMargin: 12
                spacing: 10

                Rectangle {
                    width: 34
                    height: 34
                    radius: 9
                    color: Theme.brand50
                    border.width: 1
                    border.color: Theme.lineStrong
                    AppIcon {
                        anchors.centerIn: parent
                        name: root.iconName
                        iconSize: 17
                        tone: "auto"
                    }
                }
                ColumnLayout {
                    spacing: 1
                    Text {
                        text: root.title
                        color: Theme.ink
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                    }
                    Text {
                        visible: root.subtitle.length > 0
                        text: root.subtitle
                        color: Theme.muted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                    }
                }
                Item { Layout.fillWidth: true }
                AppButton {
                    iconName: "close"
                    small: true
                    ghost: true
                    hoverEffects: true
                    onClicked: root.opened = false
                    ToolTip.visible: hovered
                    ToolTip.text: qsTranslate("WitchFinder", "关闭（Esc）")
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.line
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                Flickable {
                    id: flick
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 12
                    anchors.topMargin: 12
                    anchors.bottomMargin: 8
                    clip: true
                    contentWidth: width
                    contentHeight: bodyColumn.implicitHeight + 2
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height

                    function scrollBy(dy) {
                        const maxY = Math.max(0, contentHeight - height)
                        contentY = Math.max(0, Math.min(maxY, contentY - dy))
                    }

                    WheelHandler {
                        onWheel: (event) => {
                            flick.scrollBy(event.angleDelta.y * 0.6)
                            event.accepted = true
                        }
                    }

                    ScrollBar.vertical: AppScrollBar {
                        policy: ScrollBar.AsNeeded
                    }

                    ColumnLayout {
                        id: bodyColumn
                        width: flick.width - 8
                        spacing: 10
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Theme.line
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 20
                Layout.rightMargin: 14
                Layout.topMargin: 10
                Layout.bottomMargin: 12
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    visible: root.footerHint.length > 0
                    text: root.footerHint
                    color: Theme.faint
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                    elide: Text.ElideRight
                }
                AppButton {
                    visible: root.primaryText.length > 0
                    text: root.primaryText
                    iconName: root.primaryIcon
                    primary: true
                    busy: root.primaryBusy
                    enabled: root.primaryEnabled && !root.primaryBusy
                    onClicked: root.primaryClicked()
                }
                AppButton {
                    text: qsTranslate("WitchFinder", "关闭")
                    onClicked: root.opened = false
                }
            }
        }
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.opened
        onActivated: root.opened = false
    }
}
