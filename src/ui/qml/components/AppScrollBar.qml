import QtQuick
import QtQuick.Controls
import WitchFinder

ScrollBar {
    id: root

    policy: ScrollBar.AsNeeded
    minimumSize: 0.08
    width: 8

    contentItem: Rectangle {
        implicitWidth: 5
        implicitHeight: 5
        radius: 3
        color: root.pressed ? Theme.brand500 : Theme.lineStrong
        // Hide completely when the content fits (ScrollBar.size == 1.0).
        opacity: root.active ? 1.0 : (root.size < 0.999 ? 0.6 : 0.0)
        Behavior on opacity { NumberAnimation { duration: 140 } }
        Behavior on color { ColorAnimation { duration: 120 } }
    }

    background: Item {}
}
