import QtQuick
import QtQuick.Layouts
import WitchFinder

Rectangle {
    id: root

    property string text: ""
    property string tone: "muted" // brand | amber | ok | danger | muted | neutral
    property bool dot: false
    property int fontSize: 9

    readonly property color fg: tone === "brand" ? Theme.brandText
                                : (tone === "amber" ? Theme.amber
                                   : (tone === "ok" ? Theme.ok
                                      : (tone === "danger" ? Theme.danger
                                         : (tone === "neutral" ? Theme.ink2 : Theme.muted))))
    readonly property color bg: tone === "brand" ? Theme.brand50
                                : (tone === "amber" ? Theme.amberSoft
                                   : (tone === "ok" ? Theme.okSoft
                                      : (tone === "danger" ? Theme.dangerSoft
                                         : Theme.surface2)))
    readonly property color bd: tone === "brand" ? Theme.alpha(Theme.brand500, 0.35)
                                : (tone === "amber" ? Theme.alpha(Theme.amber, 0.35)
                                   : (tone === "ok" ? Theme.alpha(Theme.ok, 0.30)
                                      : (tone === "danger" ? Theme.alpha(Theme.danger, 0.32)
                                         : Theme.line)))

    implicitWidth: pillRow.implicitWidth + 15
    implicitHeight: 20
    radius: 10
    color: root.bg
    border.width: 1
    border.color: root.bd

    RowLayout {
        id: pillRow
        anchors.centerIn: parent
        spacing: 4

        Rectangle {
            visible: root.dot
            width: 5
            height: 5
            radius: 3
            color: root.fg
            Layout.alignment: Qt.AlignVCenter
        }
        Text {
            text: root.text
            color: root.fg
            font.family: Theme.fontFamily
            font.pixelSize: root.fontSize
            font.weight: Font.DemiBold
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
