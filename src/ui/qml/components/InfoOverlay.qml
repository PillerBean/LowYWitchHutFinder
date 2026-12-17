import QtQuick
import QtQuick.Layouts
import WitchFinder

// Generic rich-text info modal (title + subtitle + body). Used by HelpOverlay
// style content; structured overlays build on AppModal directly.
AppModal {
    id: root

    property string body: ""
    property bool richText: true

    iconName: "info"
    cardWidth: 760
    cardHeight: 640

    Text {
        Layout.fillWidth: true
        text: root.body
        textFormat: root.richText ? Text.RichText : Text.PlainText
        wrapMode: Text.Wrap
        color: Theme.ink2
        linkColor: Theme.brandText
        font.family: Theme.fontFamily
        font.pixelSize: 11
        lineHeight: 1.55
        onLinkActivated: link => backend.openUrl(link)
    }
}
