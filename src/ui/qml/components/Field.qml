import QtQuick
import QtQuick.Layouts
import WitchFinder

ColumnLayout {
    id: root

    property string label: ""
    property alias text: input.text
    property string placeholder: ""
    property string unit: ""
    property int inputHeight: Theme.controlHeight
    property bool mono: false
    property bool clearable: false
    property bool invalid: false
    signal editingFinished()

    spacing: 5
    Layout.fillWidth: true

    Text {
        visible: root.label.length > 0
        text: root.label
        color: Theme.muted
        font.family: Theme.fontFamily
        font.pixelSize: 11
    }

    Rectangle {
        Layout.fillWidth: true
        height: root.inputHeight
        radius: Theme.radiusSmall
        color: Theme.surface
        border.width: 1
        border.color: input.activeFocus ? Theme.brand500 : (root.invalid ? Theme.danger : Theme.line)

        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

        HoverHandler { cursorShape: Qt.IBeamCursor }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 9
            anchors.right: parent.right
            anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            text: root.placeholder
            visible: input.text.length === 0
            color: Theme.faint
            font.family: root.mono ? Theme.monoFamily : Theme.fontFamily
            font.pixelSize: 11
            elide: Text.ElideRight
        }

        TextInput {
            id: input
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 9
            anchors.rightMargin: (root.clearable && input.text.length > 0) ? 28
                                 : (root.unit.length > 0 ? unitLabel.width + 16 : 7)
            verticalAlignment: TextInput.AlignVCenter
            color: root.invalid ? Theme.danger : Theme.ink
            selectionColor: Theme.brand600
            selectedTextColor: "#FFFFFF"
            font.family: root.mono ? Theme.monoFamily : Theme.fontFamily
            font.pixelSize: root.mono ? 12 : 12
            font.weight: root.mono ? Font.Medium : Font.Normal
            selectByMouse: true
            clip: true
            enabled: root.enabled
            // Enter/Return only. TextInput.editingFinished also fires on focus
            // loss, which would start a search when the user merely clicks
            // another control after typing a valid seed.
            onAccepted: root.editingFinished()
        }

        Text {
            id: unitLabel
            visible: root.unit.length > 0
            anchors.right: parent.right
            anchors.rightMargin: 9
            anchors.verticalCenter: parent.verticalCenter
            text: root.unit
            color: Theme.faint
            font.family: Theme.fontFamily
            font.pixelSize: 10
        }

        Rectangle {
            id: clearButton
            visible: root.clearable && input.text.length > 0 && root.enabled
            anchors.right: parent.right
            anchors.rightMargin: 5
            anchors.verticalCenter: parent.verticalCenter
            width: 22
            height: 22
            radius: 6
            color: clearMouse.containsMouse ? Theme.surfaceHover : "transparent"
            AppIcon {
                anchors.centerIn: parent
                name: "close"
                iconSize: 11
                tone: "auto"
                opacity: 0.75
            }
            MouseArea {
                id: clearMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    input.text = ""
                    input.forceActiveFocus()
                }
            }
        }
    }
}
