import QtQuick
import QtQuick.Layouts
import WitchFinder

// Heading + bulleted lines used in help / condition overlays.
ColumnLayout {
    id: root

    property string heading: ""
    property var lines: []

    Layout.fillWidth: true
    spacing: 6

    Text {
        visible: root.heading.length > 0
        text: root.heading
        color: Theme.brandText
        font.family: Theme.fontFamily
        font.pixelSize: 12
        font.weight: Font.DemiBold
        Layout.topMargin: 4
    }

    Repeater {
        model: root.lines
        delegate: RowLayout {
            Layout.fillWidth: true
            spacing: 7

            Rectangle {
                width: 4
                height: 4
                radius: 2
                color: Theme.brand500
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 6
            }
            Text {
                text: modelData
                color: Theme.ink2
                font.family: Theme.fontFamily
                font.pixelSize: 11
                wrapMode: Text.Wrap
                lineHeight: 1.45
                Layout.fillWidth: true
            }
        }
    }
}
