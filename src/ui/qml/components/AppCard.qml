import QtQuick
import QtQuick.Layouts
import WitchFinder

Rectangle {
    id: root

    property string title: ""
    property string hint: ""
    property string tag: ""
    default property alias content: contentColumn.data

    color: Theme.surface
    radius: Theme.radius
    border.width: 1
    border.color: Theme.line
    implicitWidth: 240
    implicitHeight: Math.max(96, headerRow.implicitHeight + contentColumn.implicitHeight + 7 + 24)

    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: root.forceActiveFocus()
        // Let the surrounding Flickable handle the wheel; this layer only clears focus.
        onWheel: wheel.accepted = false
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 7

        RowLayout {
            id: headerRow
            Layout.fillWidth: true
            spacing: 7

            Text {
                // Explicit preferredWidth lets RowLayout re-flow the title after a
                // runtime language switch (implicitWidth changes with the text).
                Layout.preferredWidth: implicitWidth
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                text: root.title
                color: Theme.ink
                font.family: Theme.fontFamily
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Rectangle {
                visible: root.tag.length > 0
                implicitWidth: tagLabel.implicitWidth + 14
                implicitHeight: 18
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: 18
                Layout.alignment: Qt.AlignVCenter
                radius: 9
                color: Theme.brand50
                border.width: 1
                border.color: Theme.lineStrong
                Text {
                    id: tagLabel
                    anchors.centerIn: parent
                    text: root.tag
                    color: Theme.brandText
                    font.family: Theme.fontFamily
                    font.pixelSize: 9
                }
            }
            Text {
                visible: root.hint.length > 0
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.alignment: Qt.AlignVCenter
                horizontalAlignment: Text.AlignRight
                text: root.hint
                color: Theme.muted
                font.family: Theme.fontFamily
                font.pixelSize: 10
                elide: Text.ElideRight
            }
        }

        ColumnLayout {
            id: contentColumn
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignTop
            spacing: 7
        }
    }
}
