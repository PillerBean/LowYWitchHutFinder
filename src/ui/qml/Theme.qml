pragma Singleton
import QtQuick

// WitchFinder purple theme. Visual language follows SlimeFinder's QML theme
// (same author), recoloured around a witch-purple palette with witch-gold
// accents. Light is the default; dark keeps the same deep-aubergine sidebar.
QtObject {
    id: theme

    property bool dark: false

    // ---- surfaces / text ----
    readonly property color canvas: dark ? "#120D1B" : "#F3EFF8"
    readonly property color paper: dark ? "#171120" : "#FAF8FE"
    readonly property color surface: dark ? "#1E162B" : "#FFFFFF"
    readonly property color surface2: dark ? "#261D36" : "#F5F0FB"
    readonly property color surfaceHover: dark ? "#35284C" : "#E9DDF7"
    readonly property color ink: dark ? "#F0E9F8" : "#281F36"
    readonly property color ink2: dark ? "#D8CBE9" : "#433657"
    readonly property color muted: dark ? "#A192B8" : "#766A8B"
    readonly property color faint: dark ? "#7C6E93" : "#9D92AE"
    readonly property color line: dark ? "#332745" : "#E7DEF2"
    readonly property color lineStrong: dark ? "#4A3A63" : "#D4C4E7"

    // ---- deep aubergine chrome + purple brand ramp ----
    readonly property color brand950: "#1A1027"
    readonly property color brand900: dark ? "#231633" : "#261638"
    readonly property color brand800: dark ? "#312047" : "#35204E"
    readonly property color brand700: dark ? "#6B479D" : "#5D3A8E"
    readonly property color brand600: dark ? "#8762B8" : "#7650AA"
    readonly property color brand500: dark ? "#AE8AD9" : "#9B75CC"
    readonly property color brand100: dark ? "#3B2C52" : "#ECE1F9"
    readonly property color brand50: dark ? "#2A1F3C" : "#F6F0FD"
    readonly property color brandText: dark ? "#C4A6EB" : "#5D3A8E"

    // ---- accents / status ----
    readonly property color amber: dark ? "#E0B25E" : "#B27A27"
    readonly property color amberBright: dark ? "#F2C979" : "#C28A34"
    readonly property color amberSoft: dark ? "#2B2318" : "#FFF6E6"
    readonly property color danger: dark ? "#E58C9A" : "#B5495B"
    readonly property color dangerSoft: dark ? "#3B2230" : "#FDECEF"
    readonly property color ok: dark ? "#7FD09A" : "#2F7A4E"
    readonly property color okSoft: dark ? "#1E2F26" : "#EAF7EE"

    // selected / active control surfaces
    readonly property color segActive: dark ? "#3A2B52" : "#FFFFFF"
    // NOTE: Qt QML hex colours are #AARRGGBB (alpha first), not #RRGGBBAA.
    readonly property color scrim: dark ? "#B8080510" : "#6E1A1027"

    // ---- sidebar chrome (always deep aubergine) ----
    readonly property color sidebarInk: "#F3EDFA"
    readonly property color sidebarMuted: "#C4B6D9"
    readonly property color sidebarFaint: "#8E7CA8"
    readonly property color sidebarLine: "#2E2140"
    readonly property color sidebarHover: "#291A3D"
    readonly property color sidebarActive: "#5D3A8E"
    readonly property color sidebarActiveHover: "#6A469C"

    // ---- map canvas (dark plum in both themes) ----
    readonly property color mapBg: dark ? "#160F22" : "#211532"
    readonly property color mapBg2: dark ? "#261A38" : "#35234F"
    readonly property color mapGrid: "#12FFFFFF"
    readonly property color mapBorder: dark ? "#6C538E" : "#8A68B5"
    readonly property color mapAccent: dark ? "#F0C36D" : "#F6CE7C"
    readonly property color mapText: "#E5D8F8"

    readonly property string fontFamily: "Microsoft YaHei UI"
    readonly property string monoFamily: "Cascadia Mono"
    readonly property int radius: 12
    readonly property int radiusSmall: 8
    readonly property int controlHeight: 32
    readonly property int spacing: 8
    readonly property int pageMargin: 16

    readonly property int motionFast: 120
    readonly property int motionBase: 180
    readonly property int motionSlow: 240

    // Small helper for alpha colours in Canvas / inline style bindings.
    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a)
    }
}
