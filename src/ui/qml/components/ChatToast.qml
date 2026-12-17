import QtQuick
import QtQuick.Layouts
import WitchFinder

// Small transient toast used for copy feedback and placeholder hints.
Item {
    id: root

    property string message: ""
    property string detail: ""
    property string kind: "info" // info | success | error
    property bool shown: false

    width: 340
    height: bubble.implicitHeight
    visible: opacity > 0.001
    opacity: shown ? 1 : 0
    z: 150
    transform: Translate {
        y: root.shown ? 0 : 10
        Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    }
    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    function show(msg, det, k) {
        root.message = msg
        root.detail = det || ""
        root.kind = k || "info"
        root.shown = true
        hideTimer.restart()
    }

    function hide() {
        root.shown = false
    }

    Timer {
        id: hideTimer
        interval: 2000
        onTriggered: root.shown = false
    }

    Rectangle {
        id: bubble
        anchors.fill: parent
        implicitHeight: content.implicitHeight + 18
        radius: 11
        color: Theme.paper
        border.width: 1
        border.color: root.kind === "error" ? Theme.alpha(Theme.danger, 0.55)
                     : (root.kind === "success" ? Theme.alpha(Theme.ok, 0.45) : Theme.lineStrong)

        RowLayout {
            id: content
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            anchors.topMargin: 9
            anchors.bottomMargin: 9
            spacing: 8

            AppIcon {
                name: root.kind === "success" ? "check" : (root.kind === "error" ? "warning" : "info")
                iconSize: 15
                tone: "auto"
                Layout.alignment: Qt.AlignVCenter
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    text: root.message
                    color: Theme.ink
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
                Text {
                    visible: root.detail.length > 0
                    text: root.detail
                    color: Theme.muted
                    font.family: Theme.monoFamily
                    font.pixelSize: 10
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
            AppButton {
                iconName: "close"
                small: true
                ghost: true
                onClicked: root.hide()
            }
        }
    }
}
