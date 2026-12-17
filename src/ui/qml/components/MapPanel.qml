import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import WitchFinder

// World map panel.
//  - Java: amber markers for low-Y candidate hits.
//  - Bedrock: spawn-shell rings around the suggested AFK centre + covered huts.
//  - Background: real biome colours from backend.biomeGrid() for the current
//    view (debounced + signature cached), with a dark veil so grid, search
//    frame and markers stay readable. Falls back to the plum backdrop when
//    there is no seed or the grid is unavailable.
// The view follows the effective (clipped) search rectangle; it no longer
// assumes a fixed origin-centred 524,288-block square. The plot fills the map
// card content rectangle (the caller insets MapPanel ~12px from the card
// edges): a wide rectangle with Z as the base span and X = Z * plot aspect,
// so world geometry keeps a uniform scale (circles stay circles).
Item {
    id: root

    // ---- data ----
    property var hits: []            // Java: [{rank, approxY, x, z, ...}]
    property var coverage: ({})      // Bedrock: {valid,count,centerX,centerZ,huts,...}
    property bool isBedrock: false
    property bool javaExact: false   // Java third-party exact tier: label Y as exact
    property int selectedIndex: -1
    property string seed: ""
    property int platform: 0
    property int mode: 0
    property int versionId: 0
    property string versionLabel: ""

    // ---- effective search scope (clipped, block coordinates, inclusive) ----
    property int searchMinX: -262144
    property int searchMaxX: 262144
    property int searchMinZ: -262144
    property int searchMaxZ: 262144
    property int searchCenterX: 0
    property int searchCenterZ: 0
    property int regionMinX: -512
    property int regionMaxX: 512
    property int regionMinZ: -512
    property int regionMaxZ: 512
    property int blockExtent: 524288
    property int gridColumns: 0
    property int regionCount: 0
    property bool scopeValid: true

    // ---- session ----
    property bool running: false
    property bool cancelling: false
    property string phase: "idle"
    property real progress: 0.0
    property string emptyHintText: ""

    // ---- view state (block-space Z span is the base; X span follows aspect) ----
    property real viewSpan: 0.0
    property real viewCenterX: 0.0
    property real viewCenterZ: 0.0
    property real pulse: 0.0
    // True while the view is the fitted view (resetView); cleared by zoom,
    // focus or pan. Used for pan gating, resize handling and the "fit" tooltip.
    property bool atFit: true

    // Plot rectangle inside MapPanel. The caller already gives MapPanel a 12px
    // card margin on the left/right; fill that rectangle (only a 4px vertical
    // breathing inset), instead of a centred square with wide side margins.
    readonly property real plotX: 0.0
    readonly property real plotY: 4.0
    readonly property real plotW: Math.max(1, root.width)
    readonly property real plotH: Math.max(1, root.height - 8)
    readonly property real aspect: root.plotW / Math.max(1, root.plotH)
    readonly property bool plotReady: root.plotW > 120 && root.plotH > 90

    readonly property real fitCenterX: (root.searchMinX + root.searchMaxX) / 2
    readonly property real fitCenterZ: (root.searchMinZ + root.searchMaxZ) / 2
    readonly property real searchSpanX: Math.max(1, root.searchMaxX - root.searchMinX + 1)
    readonly property real searchSpanZ: Math.max(1, root.searchMaxZ - root.searchMinZ + 1)
    // Fit covers the whole effective search rectangle: fitSpanZ >= searchSpanZ
    // and fitSpanX = fitSpanZ * aspect >= searchSpanX (extra X context is fine).
    readonly property real fitSpanZ: Math.max(1, Math.max(root.searchSpanZ, root.searchSpanX / root.aspect))
    readonly property real fitSpanX: root.fitSpanZ * root.aspect
    // SlimeFinder-style ABSOLUTE zoom limits in px/block: fit always stays
    // inside [minScale, maxScale]. For large ranges fit is the zoom-out floor;
    // small ranges may zoom out farther, but never below 0.5 px/block.
    readonly property real fitScale: root.plotH / Math.max(1, root.fitSpanZ)
    readonly property real minScale: Math.min(0.5, root.fitScale)
    readonly property real maxScale: Math.max(8.0, root.fitScale)
    // Z-span equivalents of the scale limits (smallest span = closest zoom).
    readonly property real minSpanZ: root.plotH / root.maxScale
    readonly property real maxSpanZ: root.plotH / root.minScale
    readonly property real curSpanZ: root.viewSpan > 0 ? root.viewSpan : root.fitSpanZ
    readonly property real curSpanX: root.curSpanZ * root.aspect
    readonly property real curCX: root.viewSpan > 0 ? root.viewCenterX : root.fitCenterX
    readonly property real curCZ: root.viewSpan > 0 ? root.viewCenterZ : root.fitCenterZ
    readonly property bool atMinScale: root.pxPerBlock <= root.minScale * 1.001
    readonly property real zoomFactor: root.fitSpanZ / Math.max(1, root.curSpanZ)
    // Uniform pixels-per-block used for both axes (no stretching).
    readonly property real pxPerBlock: root.plotH / Math.max(1, root.curSpanZ)
    readonly property real worldEdge: 29999984

    // ---- markers / coverage shortcuts ----
    readonly property var covHuts: (root.coverage && root.coverage.valid && root.coverage.huts) ? root.coverage.huts : []
    readonly property bool covValid: root.isBedrock && root.coverage !== undefined && root.coverage !== null
                                       && root.coverage.valid === true && root.covHuts.length > 0
    readonly property bool hasMarkers: root.isBedrock ? root.covValid : (root.hits && root.hits.length > 0)

    // ---- biome layer ----
    property bool biomeOk: false
    property var biomeCss: []
    property int biomeCols: 0
    property int biomeRows: 0
    property real biomeX0: 0
    property real biomeX1: 0
    property real biomeZ0: 0
    property real biomeZ1: 0
    property var biomeLegend: []
    property string biomeSig: ""
    property string biomeFailedSig: ""

    signal hitClicked(int index)

    // ---------------------------------------------------------------- helpers
    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

    function fmtInt(v) {
        const n = Math.round(Number(v))
        return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ",")
    }

    function rgbCss(v) {
        const n = Number(v) & 0xFFFFFF
        return "#" + ("000000" + n.toString(16)).slice(-6)
    }

    function rgba(v, a) {
        const n = Number(v) & 0xFFFFFF
        return "rgba(" + ((n >> 16) & 255) + "," + ((n >> 8) & 255) + "," + (n & 255) + "," + a + ")"
    }

    function zoomLabel() {
        const f = root.zoomFactor
        if (f < 0.999) return String(Math.round(f * 100) / 100)
        if (f >= 100000) return Math.round(f / 1000) + "k"
        if (f >= 1000) return (f / 1000).toFixed(1) + "k"
        if (f >= 10) return String(Math.round(f))
        return String(Math.round(f * 10) / 10)
    }

    function worldToX(wx) {
        return root.plotX + root.plotW / 2 + (wx - root.curCX) * root.pxPerBlock
    }

    function worldToY(wz) {
        return root.plotY + root.plotH / 2 + (wz - root.curCZ) * root.pxPerBlock
    }

    function clampView() {
        const spanZ = root.clamp(root.curSpanZ, root.minSpanZ, root.maxSpanZ)
        const hx = spanZ * root.aspect / 2
        const hz = spanZ / 2
        // Keep the view inside the world border, not inside the search square:
        // hits and Bedrock coverage shells on the search edge need context that
        // extends a little past the effective search rectangle. biomeGrid()
        // supports any in-world range, and resetView()/fit still shows exactly
        // the effective search range.
        const limX = root.worldEdge - hx
        const limZ = root.worldEdge - hz
        const cx = limX > 0 ? root.clamp(root.curCX, -limX, limX) : 0
        const cz = limZ > 0 ? root.clamp(root.curCZ, -limZ, limZ) : 0
        root.viewSpan = spanZ
        root.viewCenterX = cx
        root.viewCenterZ = cz
    }

    function resetView() {
        root.atFit = true
        root.viewSpan = root.fitSpanZ
        root.viewCenterX = root.fitCenterX
        root.viewCenterZ = root.fitCenterZ
    }

    function focusRect(x0, x1, z0, z1, pad, minWanted) {
        const spreadX = Math.max(0, x1 - x0)
        const spreadZ = Math.max(0, z1 - z0)
        let wantedZ = Math.max(spreadZ, spreadX / root.aspect) * pad + 12000
        if (minWanted > 0) wantedZ = Math.max(wantedZ, minWanted)
        // Focus never zooms farther out than fit: if the range is already small
        // enough to fit, fitting it is the best context.
        const spanZ = root.clamp(wantedZ, root.minSpanZ, root.fitSpanZ)
        if (spanZ >= root.fitSpanZ * 0.999) { root.resetView(); return }
        root.atFit = false
        root.viewSpan = spanZ
        root.viewCenterX = (x0 + x1) / 2
        root.viewCenterZ = (z0 + z1) / 2
        root.clampView()
    }

    function focusHits() {
        if (root.isBedrock) { root.focusCoverage(); return }
        if (!root.hits || root.hits.length === 0) { root.resetView(); return }
        let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity
        for (let i = 0; i < root.hits.length; ++i) {
            const h = root.hits[i]
            minX = Math.min(minX, h.x); maxX = Math.max(maxX, h.x)
            minZ = Math.min(minZ, h.z); maxZ = Math.max(maxZ, h.z)
        }
        root.focusRect(minX, maxX, minZ, maxZ, 2.2, 28000)
    }

    function focusCoverage() {
        if (!root.covValid) { root.resetView(); return }
        const c = root.coverage
        const outer = Number(c.outerRadius) || 128
        let minX = c.centerX - outer, maxX = c.centerX + outer
        let minZ = c.centerZ - outer, maxZ = c.centerZ + outer
        for (let i = 0; i < root.covHuts.length; ++i) {
            minX = Math.min(minX, root.covHuts[i].x); maxX = Math.max(maxX, root.covHuts[i].x)
            minZ = Math.min(minZ, root.covHuts[i].z); maxZ = Math.max(maxZ, root.covHuts[i].z)
        }
        const wantedZ = Math.max(outer * 2 * 1.55,
                                 Math.max(maxZ - minZ, (maxX - minX) / root.aspect) * 1.6, 420)
        const spanZ = root.clamp(wantedZ, root.minSpanZ, root.fitSpanZ)
        if (spanZ >= root.fitSpanZ * 0.999) { root.resetView(); return }
        root.atFit = false
        root.viewSpan = spanZ
        root.viewCenterX = c.centerX
        root.viewCenterZ = c.centerZ
        root.clampView()
    }

    function zoomBy(factor) {
        // Absolute px/block limits (SlimeFinder-style): the zoom never leaves
        // [minScale, maxScale]. For large ranges this is identical to "fit is
        // the zoom-out floor"; small ranges may zoom out to 0.5 px/block.
        const cur = root.pxPerBlock
        const target = root.clamp(cur * factor, root.minScale, root.maxScale)
        if (Math.abs(target - cur) <= cur * 0.0001) return
        // Landing on (or within 0.5% of) the fitted scale snaps back to the
        // centred fit view, so "fit" is always the full effective range.
        if (Math.abs(target - root.fitScale) <= root.fitScale * 0.005) { root.resetView(); return }
        const spanZ = root.plotH / target
        root.atFit = false
        root.viewSpan = spanZ
        root.viewCenterX = root.curCX
        root.viewCenterZ = root.curCZ
        root.clampView()
    }

    function panByPixels(dx, dy) {
        if (root.atFit) return
        root.atFit = false
        root.viewCenterX = root.curCX - dx / root.plotW * root.curSpanX
        root.viewCenterZ = root.curCZ - dy / root.plotH * root.curSpanZ
        root.clampView()
    }

    function hitIndexAt(mx, my) {
        let n = 0
        let getter = null
        if (root.isBedrock) {
            if (!root.covValid) return -1
            n = root.covHuts.length
            getter = function(i) { return root.covHuts[i] }
        } else {
            if (!root.hits) return -1
            n = root.hits.length
            getter = function(i) { return root.hits[i] }
        }
        let best = -1
        let bestD = 15 * 15
        for (let i = 0; i < n; ++i) {
            const h = getter(i)
            const dx = root.worldToX(h.x) - mx
            const dy = root.worldToY(h.z) - my
            const d = dx * dx + dy * dy
            if (d < bestD) { bestD = d; best = i }
        }
        return best
    }

    function infoLine() {
        const _localeTag = backend.locale
        // Keep the pill readable on 1000x650 windows (plotH ~220): drop the
        // secondary metric there; the results list still carries every value.
        const compact = root.plotH < 230
        if (root.isBedrock) {
            if (root.covValid) {
                if (root.selectedIndex >= 0 && root.selectedIndex < root.covHuts.length) {
                    const h = root.covHuts[root.selectedIndex]
                    return "#" + (root.selectedIndex + 1) + "  X " + root.fmtInt(h.x) + "  Z " + root.fmtInt(h.z)
                            + (compact ? "" : ("  " + qsTranslate("WitchFinder", "距 AFK") + " " + root.fmtInt(h.dist) + qsTranslate("WitchFinder", " 格")))
                }
                const c = root.coverage
                if (compact)
                    return qsTranslate("WitchFinder", "AFK 中心") + " (" + root.fmtInt(c.centerX) + ", " + root.fmtInt(c.centerZ) + ")"
                return qsTranslate("WitchFinder", "AFK 中心") + " (" + root.fmtInt(c.centerX) + ", " + root.fmtInt(c.centerZ) + ")"
                        + "  ·  " + qsTranslate("WitchFinder", "覆盖") + " " + root.covHuts.length + qsTranslate("WitchFinder", " 座")
                        + "  ·  " + qsTranslate("WitchFinder", "缩放") + " " + root.zoomLabel() + "×"
            }
            return qsTranslate("WitchFinder", "区域") + " " + root.regionMinX + "…" + root.regionMaxX
                    + (compact ? "" : ("  ·  " + qsTranslate("WitchFinder", "缩放") + " " + root.zoomLabel() + "×"))
        }
        if (root.selectedIndex >= 0 && root.hits && root.selectedIndex < root.hits.length) {
            const h = root.hits[root.selectedIndex]
            return "#" + (h.rank !== undefined ? h.rank : root.selectedIndex + 1)
                    + "  X " + root.fmtInt(h.x) + "  Z " + root.fmtInt(h.z)
                    + (compact ? "" : ("  " + (root.javaExact
                                               ? qsTranslate("WitchFinder", "精确 Y")
                                               : qsTranslate("WitchFinder", "估算 Y")) + " " + h.approxY))
        }
        return qsTranslate("WitchFinder", "区域") + " " + root.regionMinX + "…" + root.regionMaxX
                + (compact ? "" : ("  ·  " + qsTranslate("WitchFinder", "缩放") + " " + root.zoomLabel() + "×"))
    }

    function emptyHint() {
        const _localeTag = backend.locale
        if (root.mode === 1) return qsTranslate("WitchFinder", "农场规划模式 · 不显示低 Y 命中")
        if (root.phase === "coverage") return qsTranslate("WitchFinder", "正在计算最佳覆盖方案…")
        if (root.running) {
            return (root.cancelling ? qsTranslate("WitchFinder", "正在停止…")
                                    : qsTranslate("WitchFinder", "正在扫描…"))
                    + " " + Math.round(root.progress * 100) + "%"
        }
        if (root.cancelling) return qsTranslate("WitchFinder", "正在停止…")
        if (root.hasMarkers) return ""
        return root.emptyHintText.length > 0 ? root.emptyHintText
                                              : qsTranslate("WitchFinder", "开始搜索后，标记会显示在这里")
    }

    // ---- biome loading (debounced + signature cache) -------------------------
    function clearBiome() {
        root.biomeOk = false
        root.biomeCss = []
        root.biomeCols = 0
        root.biomeRows = 0
        root.biomeLegend = []
        biomeCanvas.requestPaint()
        canvas.requestPaint()
    }

    function resetBiome() {
        root.biomeSig = ""
        root.biomeFailedSig = ""
        root.clearBiome()
    }

    function scheduleBiome() {
        if (root.width <= 40 || root.height <= 40) return
        biomeTimer.restart()
    }

    function loadBiome() {
        if (root.seed.length === 0 || root.width <= 40 || root.height <= 40 || root.searchMaxX < root.searchMinX) {
            root.clearBiome()
            return
        }
        const spanX = root.curSpanX
        const spanZ = root.curSpanZ
        let x0 = Math.floor(root.curCX - spanX / 2)
        let x1 = Math.ceil(root.curCX + spanX / 2)
        let z0 = Math.floor(root.curCZ - spanZ / 2)
        let z1 = Math.ceil(root.curCZ + spanZ / 2)
        if (x1 <= x0) x1 = x0 + 1
        if (z1 <= z0) z1 = z0 + 1
        x0 = Math.max(x0, -29999984)
        x1 = Math.min(x1, 29999984)
        z0 = Math.max(z0, -29999984)
        z1 = Math.min(z1, 29999984)
        if (x1 <= x0 || z1 <= z0) { root.clearBiome(); return }
        // Sample density follows the rectangular plot (~1 sample per 3px),
        // clamped to the backend's recommended range.
        const cols = Math.max(48, Math.min(128, Math.round(root.plotW / 3)))
        const rows = Math.max(48, Math.min(128, Math.round(root.plotH / 3)))
        const sig = [root.seed, root.platform, root.versionId, x0, z0, x1, z1, cols, rows].join("|")
        if (sig === root.biomeSig && (root.biomeOk || root.biomeFailedSig === sig)) {
            biomeCanvas.requestPaint()
            canvas.requestPaint()
            return
        }
        let res = null
        try {
            res = backend.biomeGrid(x0, z0, x1, z1, cols, rows)
        } catch (e) {
            res = null
        }
        root.biomeSig = sig
        if (res && res.ok === true && res.colors && res.colors.length > 0) {
            const css = []
            for (let i = 0; i < res.colors.length; ++i) css.push(root.rgbCss(res.colors[i]))
            root.biomeCss = css
            root.biomeCols = res.cols || cols
            root.biomeRows = res.rows || rows
            root.biomeX0 = res.x0 !== undefined ? res.x0 : x0
            root.biomeX1 = res.x1 !== undefined ? res.x1 : x1
            root.biomeZ0 = res.z0 !== undefined ? res.z0 : z0
            root.biomeZ1 = res.z1 !== undefined ? res.z1 : z1
            root.biomeLegend = res.legend ? res.legend : []
            root.biomeFailedSig = ""
            root.biomeOk = true
        } else {
            root.biomeFailedSig = sig
            root.biomeOk = false
            root.biomeCss = []
            root.biomeCols = 0
            root.biomeRows = 0
            root.biomeLegend = []
        }
        biomeCanvas.requestPaint()
        canvas.requestPaint()
    }

    function noteViewChanged() {
        biomeCanvas.requestPaint()
        canvas.requestPaint()
        root.scheduleBiome()
    }

    function handleResize() {
        if (root.width <= 40 || root.height <= 40) return
        if (root.atFit) root.resetView()
        else root.clampView()
        root.noteViewChanged()
    }

    // ---- Canvas --------------------------------------------------------------
    Canvas {
        id: biomeCanvas
        anchors.fill: parent
        visible: root.biomeOk
        antialiasing: true
        renderStrategy: Canvas.Immediate
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            root.paintBiome(ctx)
        }
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Immediate
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            root.paintMap(ctx)
        }
    }

    MouseArea {
        id: mapMouse
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        hoverEnabled: true
        property real pressX: 0
        property real pressY: 0
        property real lastX: 0
        property real lastY: 0
        property bool dragging: false

        onPressed: (mouse) => {
            pressX = mouse.x
            pressY = mouse.y
            lastX = mouse.x
            lastY = mouse.y
            dragging = false
        }
        onPositionChanged: (mouse) => {
            if (!pressed) {
                cursorShape = root.hitIndexAt(mouse.x, mouse.y) >= 0
                              ? Qt.PointingHandCursor
                              : (root.atFit ? Qt.ArrowCursor : Qt.OpenHandCursor)
                return
            }
            if (Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) > 4) dragging = true
            if (dragging && !root.atFit) {
                root.panByPixels(mouse.x - lastX, mouse.y - lastY)
                lastX = mouse.x
                lastY = mouse.y
            }
        }
        onReleased: (mouse) => {
            if (!dragging) {
                const idx = root.hitIndexAt(mouse.x, mouse.y)
                if (idx >= 0) root.hitClicked(idx)
            }
            dragging = false
        }
        onWheel: (wheel) => {
            const step = wheel.angleDelta.y > 0 ? 1.25 : (1 / 1.25)
            root.zoomBy(step)
            wheel.accepted = true
        }
    }

    // ---- change handlers -----------------------------------------------------
    onHitsChanged: canvas.requestPaint()
    onCoverageChanged: canvas.requestPaint()
    onSelectedIndexChanged: canvas.requestPaint()
    onSeedChanged: {
        root.resetBiome()
        root.scheduleBiome()
    }
    onPlatformChanged: {
        root.resetBiome()
        root.scheduleBiome()
    }
    onVersionIdChanged: {
        root.resetBiome()
        root.scheduleBiome()
    }
    onModeChanged: canvas.requestPaint()
    onScopeValidChanged: canvas.requestPaint()
    onPhaseChanged: canvas.requestPaint()
    onRunningChanged: canvas.requestPaint()
    onProgressChanged: canvas.requestPaint()
    onViewSpanChanged: root.noteViewChanged()
    onViewCenterXChanged: root.noteViewChanged()
    onViewCenterZChanged: root.noteViewChanged()
    onSearchMinXChanged: root.handleBoundsChanged()
    onSearchMaxXChanged: root.handleBoundsChanged()
    onSearchMinZChanged: root.handleBoundsChanged()
    onSearchMaxZChanged: root.handleBoundsChanged()
    onWidthChanged: root.handleResize()
    onHeightChanged: root.handleResize()

    function handleBoundsChanged() {
        if (root.width <= 40 || root.height <= 40) return
        root.resetView()
        root.scheduleBiome()
    }

    Connections {
        target: Theme
        function onDarkChanged() {
            biomeCanvas.requestPaint()
            canvas.requestPaint()
        }
    }

    Timer {
        id: biomeTimer
        interval: 260
        repeat: false
        onTriggered: root.loadBiome()
    }

    Timer {
        id: pulseTimer
        interval: 60
        repeat: true
        running: root.selectedIndex >= 0 || root.running
        onTriggered: {
            root.pulse = (root.pulse + 0.13) % (Math.PI * 2)
            canvas.requestPaint()
        }
    }

    Component.onCompleted: {
        root.resetView()
        root.scheduleBiome()
    }

    // ---- seed pill (top-centre inside the plot) -------------------------------
    Rectangle {
        visible: root.seed.length > 0 && root.plotReady
        // Top-centre: the top-left corner holds the Z-axis tick label and the
        // top-right holds the zoom readout.
        x: root.plotX + (root.plotW - width) / 2
        y: root.plotY + 8
        height: 24
        width: Math.min(seedRow.implicitWidth + 16, Math.max(90, root.plotW - 160))
        radius: 7
        color: "#D91A1027"
        border.width: 1
        border.color: "#24FFFFFF"

        RowLayout {
            id: seedRow
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 5

            AppIcon {
                name: "search"
                iconSize: 10
                tone: "white"
                opacity: 0.8
                Layout.alignment: Qt.AlignVCenter
            }
            Text {
                Layout.fillWidth: true
                text: root.seed
                color: "#EADFF8"
                font.family: Theme.monoFamily
                font.pixelSize: 10
                elide: Text.ElideMiddle
                Layout.alignment: Qt.AlignVCenter
            }
        }
    }

    // ---- empty-seed prompt ---------------------------------------------------
    Column {
        visible: root.seed.length === 0
        anchors.centerIn: parent
        spacing: 8
        width: Math.min(parent.width - 48, 420)

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 46
            height: 46
            radius: 14
            color: "#12FFFFFF"
            border.width: 1
            border.color: "#22FFFFFF"
            AppIcon {
                anchors.centerIn: parent
                name: "map"
                iconSize: 22
                tone: "white"
                opacity: 0.82
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTranslate("WitchFinder", "请先填写世界种子，再显示地图")
            color: "#EADFF8"
            font.family: Theme.fontFamily
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: qsTranslate("WitchFinder", "地图会按当前版本绘制真实群系颜色，并显示有效搜索范围、区域网格与命中 / 覆盖标记。")
            color: "#B7A6CE"
            font.family: Theme.fontFamily
            font.pixelSize: 10
            wrapMode: Text.Wrap
            lineHeight: 1.35
        }
    }

    // ---- no-marker hint inside the plot --------------------------------------
    Rectangle {
        id: noHitPill
        visible: root.seed.length > 0 && !root.hasMarkers && root.mode === 0 && root.plotReady
        x: root.plotX + (root.plotW - width) / 2
        y: root.plotY + root.plotH * 0.60
        height: 25
        width: Math.min(nhText.implicitWidth + 20, root.plotW - 20)
        radius: 8
        color: "#D01A1027"
        border.width: 1
        border.color: "#1EFFFFFF"

        Text {
            id: nhText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, root.plotW - 40)
            text: root.emptyHint()
            color: "#DDD0F0"
            font.family: Theme.fontFamily
            font.pixelSize: 10
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
        }
    }

    // ---- selected/info pill (bottom-left inside the plot) --------------------
    Rectangle {
        visible: root.seed.length > 0 && root.plotReady
        x: root.plotX + 8
        // Bottom row sits above a ~22px band reserved for the X/Z tick labels.
        y: root.plotY + root.plotH - height - 26
        height: 23
        width: Math.min(infoText.implicitWidth + 16, root.plotW - 54)
        radius: 7
        color: "#D91A1027"
        border.width: 1
        border.color: "#24FFFFFF"

        Text {
            id: infoText
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.plotW - 70)
            text: root.infoLine()
            color: "#EADFF8"
            font.family: Theme.monoFamily
            font.pixelSize: 9
            elide: Text.ElideRight
        }
    }

    // ---- zoom / focus buttons ------------------------------------------------
    Column {
        id: zoomCol
        visible: root.seed.length > 0 && root.plotReady
        x: root.plotX + root.plotW - 34
        y: root.plotY + root.plotH - height - 26
        spacing: 4

        Rectangle {
            width: 26
            height: 26
            radius: 8
            color: focusMouse.containsMouse ? "#3C2C59" : "#D91A1027"
            border.width: 1
            border.color: focusMouse.containsMouse ? "#9B75CC" : "#24FFFFFF"
            visible: root.hasMarkers
            AppIcon {
                anchors.centerIn: parent
                name: "target"
                iconSize: 13
                tone: "white"
                opacity: 0.9
            }
            MouseArea {
                id: focusMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.isBedrock ? root.focusCoverage() : root.focusHits()
            }
            ToolTip.visible: focusMouse.containsMouse
            ToolTip.text: root.isBedrock ? qsTranslate("WitchFinder", "聚焦覆盖方案")
                                         : qsTranslate("WitchFinder", "聚焦命中")
        }
        Rectangle {
            width: 26
            height: 26
            radius: 8
            color: inMouse.containsMouse ? "#3C2C59" : "#D91A1027"
            border.width: 1
            border.color: inMouse.containsMouse ? "#9B75CC" : "#24FFFFFF"
            AppIcon {
                anchors.centerIn: parent
                name: "plus"
                iconSize: 13
                tone: "white"
                opacity: 0.9
            }
            MouseArea {
                id: inMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.zoomBy(1.45)
            }
            ToolTip.visible: inMouse.containsMouse
            ToolTip.text: qsTranslate("WitchFinder", "放大")
        }
        Rectangle {
            width: 26
            height: 26
            radius: 8
            color: outMouse.containsMouse && !root.atMinScale ? "#3C2C59" : "#D91A1027"
            border.width: 1
            border.color: outMouse.containsMouse && !root.atMinScale ? "#9B75CC" : "#24FFFFFF"
            opacity: root.atMinScale ? 0.62 : 1.0
            AppIcon {
                anchors.centerIn: parent
                name: "minus"
                iconSize: 13
                tone: "white"
                opacity: 0.9
            }
            MouseArea {
                id: outMouse
                anchors.fill: parent
                hoverEnabled: true
                // Kept enabled for hover/tooltip; clicking at min scale is a no-op.
                cursorShape: root.atMinScale ? Qt.ArrowCursor : Qt.PointingHandCursor
                onClicked: if (!root.atMinScale) root.zoomBy(1 / 1.45)
            }
            ToolTip.visible: outMouse.containsMouse
            ToolTip.text: root.atMinScale
                          ? (root.atFit ? qsTranslate("WitchFinder", "重置缩放，显示完整有效搜索范围")
                                        : qsTranslate("WitchFinder", "适配"))
                          : qsTranslate("WitchFinder", "缩小")
        }
    }

    // ---- zoom readout (top-right inside the plot; hidden on tiny plots) ------
    Rectangle {
        visible: root.seed.length > 0 && root.plotW >= 320 && root.plotH >= 180
        x: root.plotX + root.plotW - width - 8
        y: root.plotY + 8
        height: 23
        width: zoomText.implicitWidth + 16
        radius: 7
        color: "#D91A1027"
        border.width: 1
        border.color: "#24FFFFFF"

        Text {
            id: zoomText
            anchors.centerIn: parent
            text: qsTranslate("WitchFinder", "缩放") + " " + root.zoomLabel() + "×"
            color: "#EADFF8"
            font.family: Theme.monoFamily
            font.pixelSize: 9
        }
    }

    // ================================ painting ================================
    function roundedRect(ctx, x, y, w, h, r) {
        const rr = Math.min(r, w / 2, h / 2)
        ctx.beginPath()
        ctx.moveTo(x + rr, y)
        ctx.lineTo(x + w - rr, y)
        ctx.quadraticCurveTo(x + w, y, x + w, y + rr)
        ctx.lineTo(x + w, y + h - rr)
        ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h)
        ctx.lineTo(x + rr, y + h)
        ctx.quadraticCurveTo(x, y + h, x, y + h - rr)
        ctx.lineTo(x, y + rr)
        ctx.quadraticCurveTo(x, y, x + rr, y)
        ctx.closePath()
    }

    function softBlob(ctx, cx, cy, rx, ry, rgb, a) {
        if (rx <= 0 || ry <= 0) return
        ctx.save()
        ctx.translate(cx, cy)
        ctx.scale(1, ry / rx)
        const g = ctx.createRadialGradient(0, 0, 0, 0, 0, rx)
        g.addColorStop(0, "rgba(" + rgb + "," + a + ")")
        g.addColorStop(0.55, "rgba(" + rgb + "," + (a * 0.45) + ")")
        g.addColorStop(1, "rgba(" + rgb + ",0)")
        ctx.fillStyle = g
        ctx.beginPath()
        ctx.arc(0, 0, rx, 0, Math.PI * 2)
        ctx.fill()
        ctx.restore()
    }

    function paintBackdrop(ctx, w, h) {
        const bg = ctx.createLinearGradient(0, 0, w, h)
        bg.addColorStop(0, Theme.mapBg)
        bg.addColorStop(0.55, Theme.mapBg2)
        bg.addColorStop(1, Theme.mapBg)
        ctx.fillStyle = bg
        ctx.fillRect(0, 0, w, h)

        const base = Math.min(w, h)
        root.softBlob(ctx, w * 0.18, h * 0.22, base * 0.60, base * 0.40, "137,108,196", 0.30)
        root.softBlob(ctx, w * 0.84, h * 0.16, base * 0.52, base * 0.34, "183,140,224", 0.22)
        root.softBlob(ctx, w * 0.70, h * 0.92, base * 0.72, base * 0.42, "82,62,140", 0.36)
        root.softBlob(ctx, w * 0.10, h * 0.90, base * 0.42, base * 0.30, "221,170,96", 0.13)
        root.softBlob(ctx, w * 0.50, h * 0.50, base * 0.80, base * 0.55, "110,84,170", 0.15)

        for (let i = 0; i < 46; ++i) {
            const sx = ((i * 977 + 131) % 1000) / 1000 * w
            const sy = ((i * 613 + 47) % 1000) / 1000 * h
            ctx.beginPath()
            ctx.arc(sx, sy, 0.7 + (i % 3) * 0.35, 0, Math.PI * 2)
            ctx.fillStyle = "rgba(229,216,248," + (0.08 + (i % 4) * 0.035) + ")"
            ctx.fill()
        }
    }

    // Real biome colours for the current view, drawn on the lower Canvas so
    // frequent marker/grid repaints do not redraw thousands of cells.
    function paintBiome(ctx) {
        const w = root.width
        const h = root.height
        if (w <= 0 || h <= 0) return
        ctx.clearRect(0, 0, w, h)
        if (!root.biomeOk) return
        ctx.save()
        root.roundedRect(ctx, 0.5, 0.5, w - 1, h - 1, 12)
        ctx.clip()
        root.paintBackdrop(ctx, w, h)

        const pw = root.plotW
        const ph = root.plotH
        const cols = root.biomeCols
        const rows = root.biomeRows
        const colors = root.biomeCss
        const bw = root.biomeX1 - root.biomeX0 + 1
        const bh = root.biomeZ1 - root.biomeZ0 + 1
        if (cols < 1 || rows < 1 || bw <= 0 || bh <= 0 || !colors || colors.length < cols * rows) {
            ctx.restore()
            return
        }
        const px = root.plotX
        const py = root.plotY
        const scale = root.pxPerBlock
        const ox = px + pw / 2 + (root.biomeX0 - root.curCX) * scale
        const oy = py + ph / 2 + (root.biomeZ0 - root.curCZ) * scale
        const cw = bw * scale / cols
        const ch = bh * scale / rows
        const cellW = Math.max(1, Math.ceil(cw) + 1)
        const cellH = Math.max(1, Math.ceil(ch) + 1)
        ctx.save()
        ctx.beginPath()
        ctx.rect(px, py, pw, ph)
        ctx.clip()
        for (let r = 0; r < rows; ++r) {
            const yy = Math.floor(oy + r * ch)
            for (let c = 0; c < cols; ++c) {
                const idx = r * cols + c
                if (idx >= colors.length) break
                ctx.fillStyle = colors[idx]
                ctx.fillRect(Math.floor(ox + c * cw), yy, cellW, cellH)
            }
        }
        ctx.restore()
        ctx.restore()
    }

    function paintMap(ctx) {
        const w = root.width
        const h = root.height
        if (w <= 0 || h <= 0) return
        ctx.clearRect(0, 0, w, h)
        const pw = root.plotW
        const ph = root.plotH
        const showPlot = root.seed.length > 0 && pw > 0 && ph > 0

        if (!root.biomeOk) {
            ctx.save()
            root.roundedRect(ctx, 0.5, 0.5, w - 1, h - 1, 12)
            ctx.clip()
            root.paintBackdrop(ctx, w, h)
            if (showPlot) {
                const plate = ctx.createLinearGradient(root.plotX, root.plotY,
                                                       root.plotX + pw, root.plotY + ph)
                plate.addColorStop(0, "rgba(155,117,204,0.16)")
                plate.addColorStop(1, "rgba(88,63,142,0.10)")
                ctx.fillStyle = plate
                ctx.fillRect(root.plotX, root.plotY, pw, ph)
            }
            ctx.restore()
        }

        if (showPlot) root.paintPlot(ctx)

        root.roundedRect(ctx, 0.5, 0.5, w - 1, h - 1, 12)
        ctx.strokeStyle = Theme.alpha(Theme.mapBorder, 0.45)
        ctx.lineWidth = 1
        ctx.stroke()
    }

    // Small dark pill + label used for the inside-plot axis ticks so numbers
    // stay readable over biome colours.
    function drawTick(ctx, label, x, y, align) {
        ctx.font = "9px '" + Theme.fontFamily + "'"
        ctx.textBaseline = "middle"
        const tw = ctx.measureText(label).width
        const w = tw + 12
        const h = 17
        let left = x - w / 2
        if (align === "left") left = x
        else if (align === "right") left = x - w
        const top = y - h / 2
        ctx.fillStyle = "rgba(16,10,26,0.78)"
        root.roundedRect(ctx, left, top, w, h, 5)
        ctx.fill()
        ctx.strokeStyle = "rgba(255,255,255,0.10)"
        ctx.lineWidth = 1
        ctx.stroke()
        ctx.fillStyle = "rgba(236,226,250,0.94)"
        ctx.textAlign = align
        ctx.fillText(label, x, y + 0.5)
        ctx.textAlign = "left"
    }

    function paintPlot(ctx) {
        const pw = root.plotW
        const ph = root.plotH
        const px = root.plotX
        const py = root.plotY
        const cx = px + pw / 2
        const cy = py + ph / 2
        const spanX = root.curSpanX
        const spanZ = root.curSpanZ
        const viewLeft = root.curCX - spanX / 2
        const viewRight = root.curCX + spanX / 2
        const viewTop = root.curCZ - spanZ / 2
        const viewBottom = root.curCZ + spanZ / 2
        const mapX = function(wx) { return px + pw / 2 + (wx - root.curCX) * root.pxPerBlock }
        const mapY = function(wz) { return py + ph / 2 + (wz - root.curCZ) * root.pxPerBlock }

        // The plot now fills the panel width, so its corners coincide with the
        // card radius: clip all plot painting to the rounded panel silhouette.
        ctx.save()
        root.roundedRect(ctx, 0.5, 0.5, root.width - 1, root.height - 1, 12)
        ctx.clip()

        // translucent veil over the biome colours so overlays stay readable
        if (root.biomeOk) {
            ctx.save()
            ctx.beginPath()
            ctx.rect(px, py, pw, ph)
            ctx.clip()
            const vg = ctx.createLinearGradient(0, py, 0, py + ph)
            vg.addColorStop(0, "rgba(22,13,36,0.36)")
            vg.addColorStop(1, "rgba(12,8,20,0.26)")
            ctx.fillStyle = vg
            ctx.fillRect(px, py, pw, ph)
            ctx.restore()
        }

        ctx.save()
        ctx.beginPath()
        ctx.rect(px, py, pw, ph)
        ctx.clip()

        // ---- region grid (adaptive, aligned to 512-block regions) ----
        const steps = [512, 1024, 2048, 4096, 8192, 16384, 32768, 65536, 131072,
                       262144, 524288, 1048576, 2097152, 4194304, 8388608,
                       16777216, 33554432, 67108864, 134217728]
        let stepBlocks = steps[steps.length - 1]
        const gridBasis = Math.max(spanX, spanZ)
        for (let s = 0; s < steps.length; ++s) {
            if (steps[s] >= gridBasis / 16) { stepBlocks = steps[s]; break }
        }
        const gridAlpha = root.biomeOk ? 0.105 : 0.075
        const kx0 = Math.ceil(viewLeft / stepBlocks)
        const kx1 = Math.floor(viewRight / stepBlocks)
        for (let k = kx0; k <= kx1; ++k) {
            const gx = mapX(k * stepBlocks)
            ctx.beginPath()
            ctx.moveTo(gx, py)
            ctx.lineTo(gx, py + ph)
            ctx.strokeStyle = (k === 0) ? "rgba(229,216,248,0.22)"
                                        : "rgba(229,216,248," + gridAlpha + ")"
            ctx.lineWidth = 1
            ctx.stroke()
        }
        const kz0 = Math.ceil(viewTop / stepBlocks)
        const kz1 = Math.floor(viewBottom / stepBlocks)
        for (let k = kz0; k <= kz1; ++k) {
            const gy = mapY(k * stepBlocks)
            ctx.beginPath()
            ctx.moveTo(px, gy)
            ctx.lineTo(px + pw, gy)
            ctx.strokeStyle = (k === 0) ? "rgba(229,216,248,0.22)"
                                        : "rgba(229,216,248," + gridAlpha + ")"
            ctx.lineWidth = 1
            ctx.stroke()
        }
        // fine block grid when zoomed in close (keeps the view readable)
        if (root.zoomFactor >= 24) {
            const fine = 128
            const fx0 = Math.ceil(viewLeft / fine)
            const fx1 = Math.floor(viewRight / fine)
            for (let k = fx0; k <= fx1; ++k) {
                if ((k * fine) % stepBlocks === 0) continue
                const gx = mapX(k * fine)
                ctx.beginPath()
                ctx.moveTo(gx, py)
                ctx.lineTo(gx, py + ph)
                ctx.strokeStyle = "rgba(229,216,248,0.05)"
                ctx.lineWidth = 1
                ctx.stroke()
            }
            const fz0 = Math.ceil(viewTop / fine)
            const fz1 = Math.floor(viewBottom / fine)
            for (let k = fz0; k <= fz1; ++k) {
                if ((k * fine) % stepBlocks === 0) continue
                const gy = mapY(k * fine)
                ctx.beginPath()
                ctx.moveTo(px, gy)
                ctx.lineTo(px + pw, gy)
                ctx.strokeStyle = "rgba(229,216,248,0.05)"
                ctx.lineWidth = 1
                ctx.stroke()
            }
        }

        // ---- effective search rectangle ----
        const bx0 = mapX(root.searchMinX - 0.5)
        const bx1 = mapX(root.searchMaxX + 0.5)
        const by0 = mapY(root.searchMinZ - 0.5)
        const by1 = mapY(root.searchMaxZ + 0.5)
        if (root.scopeValid && bx1 > px && bx0 < px + pw && by1 > py && by0 < py + ph) {
            const inside = bx0 >= px - 1 && bx1 <= px + pw + 1
                           && by0 >= py - 1 && by1 <= py + ph + 1
            ctx.strokeStyle = inside ? "rgba(246,206,124,0.86)" : "rgba(246,206,124,0.28)"
            ctx.lineWidth = 1.2
            ctx.strokeRect(bx0, by0, bx1 - bx0, by1 - by0)
            if (inside) {
                const cl = Math.min(16, Math.max(8, Math.min(bx1 - bx0, by1 - by0) * 0.16))
                ctx.strokeStyle = "rgba(246,206,124,0.96)"
                ctx.lineWidth = 2
                ctx.lineCap = "round"
                const corners = [
                    [bx0, by0, 1, 1], [bx1, by0, -1, 1],
                    [bx0, by1, 1, -1], [bx1, by1, -1, -1]
                ]
                for (let c = 0; c < corners.length; ++c) {
                    const x = corners[c][0], y = corners[c][1]
                    const dx = corners[c][2], dy = corners[c][3]
                    ctx.beginPath()
                    ctx.moveTo(x + dx * cl, y)
                    ctx.lineTo(x + dx * 2, y)
                    ctx.lineTo(x, y)
                    ctx.lineTo(x, y + dy * 2)
                    ctx.lineTo(x, y + dy * cl)
                    ctx.stroke()
                }
                ctx.lineCap = "butt"
            }
        }

        // ---- origin reference ----
        const ox = mapX(0)
        const oy = mapY(0)
        if (ox > px - 4 && ox < px + pw + 4 && oy > py - 4 && oy < py + ph + 4) {
            ctx.strokeStyle = "rgba(246,206,124,0.50)"
            ctx.lineWidth = 1
            ctx.beginPath()
            ctx.moveTo(Math.max(px, ox - 7), oy)
            ctx.lineTo(Math.min(px + pw, ox + 7), oy)
            ctx.moveTo(ox, Math.max(py, oy - 7))
            ctx.lineTo(ox, Math.min(py + ph, oy + 7))
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(ox, oy, 2.4, 0, Math.PI * 2)
            ctx.fillStyle = "rgba(246,206,124,0.9)"
            ctx.fill()
        }

        // ---- Bedrock coverage shells + AFK marker ----
        if (root.isBedrock && root.covValid) {
            const c = root.coverage
            const afx = mapX(c.centerX)
            const afy = mapY(c.centerZ)
            const scale = root.pxPerBlock
            const rOuter = (Number(c.outerRadius) || 0) * scale
            const rInner = (Number(c.innerRadius) || 24) * scale
            if (rOuter > 0.8) {
                if (rOuter > rInner + 0.5) {
                    ctx.beginPath()
                    ctx.arc(afx, afy, (rOuter + rInner) / 2, 0, Math.PI * 2)
                    ctx.lineWidth = Math.max(1, rOuter - rInner)
                    ctx.strokeStyle = "rgba(246,206,124,0.15)"
                    ctx.stroke()
                }
                ctx.beginPath()
                ctx.setLineDash([5, 4])
                ctx.arc(afx, afy, rOuter, 0, Math.PI * 2)
                ctx.strokeStyle = "rgba(246,206,124,0.80)"
                ctx.lineWidth = 1.4
                ctx.stroke()
                if (rInner > 1.5) {
                    ctx.beginPath()
                    ctx.arc(afx, afy, rInner, 0, Math.PI * 2)
                    ctx.strokeStyle = "rgba(246,206,124,0.48)"
                    ctx.lineWidth = 1.1
                    ctx.stroke()
                }
                ctx.setLineDash([])
            }
            const lim = Number(c.chunkLimit) || 0
            if (lim > 0) {
                const hx = (lim + 0.5) * 16 * scale
                ctx.beginPath()
                ctx.moveTo(afx + hx, afy)
                ctx.lineTo(afx, afy + hx)
                ctx.lineTo(afx - hx, afy)
                ctx.lineTo(afx, afy - hx)
                ctx.closePath()
                ctx.setLineDash([3, 4])
                ctx.strokeStyle = "rgba(196,166,235,0.55)"
                ctx.lineWidth = 1
                ctx.stroke()
                ctx.setLineDash([])
            }
            // AFK centre marker
            const afkGlow = ctx.createRadialGradient(afx, afy, 0, afx, afy, 15)
            afkGlow.addColorStop(0, "rgba(255,240,204,0.55)")
            afkGlow.addColorStop(1, "rgba(255,240,204,0)")
            ctx.fillStyle = afkGlow
            ctx.beginPath()
            ctx.arc(afx, afy, 15, 0, Math.PI * 2)
            ctx.fill()
            ctx.beginPath()
            ctx.arc(afx, afy, 8.4 + 1.2 * Math.sin(root.pulse), 0, Math.PI * 2)
            ctx.strokeStyle = "rgba(255,247,230,0.92)"
            ctx.lineWidth = 1.5
            ctx.stroke()
            ctx.beginPath()
            ctx.arc(afx, afy, 3.8, 0, Math.PI * 2)
            ctx.fillStyle = "#FFF0CC"
            ctx.fill()
            ctx.strokeStyle = "rgba(42,24,10,0.75)"
            ctx.lineWidth = 1
            ctx.stroke()
            const afkLabel = "AFK"
            ctx.font = "600 9px '" + Theme.fontFamily + "'"
            ctx.textAlign = "center"
            ctx.textBaseline = "middle"
            const aw = ctx.measureText(afkLabel).width
            let alx = afx + 12 + aw / 2
            let aly = afy - 15
            if (alx + aw / 2 + 6 > px + pw) alx = afx - 12 - aw / 2
            if (aly - 9 < py) aly = afy + 17
            ctx.fillStyle = "rgba(26,16,39,0.90)"
            ctx.beginPath()
            ctx.arc(alx, aly, 10, 0, Math.PI * 2)
            ctx.fill()
            ctx.strokeStyle = "rgba(255,240,204,0.55)"
            ctx.lineWidth = 1
            ctx.stroke()
            ctx.fillStyle = "#FFE9B8"
            ctx.fillText(afkLabel, alx, aly + 0.5)
        }

        // ---- markers ----
        if (root.isBedrock) {
            if (root.covValid) {
                const n = root.covHuts.length
                for (let i = 0; i < n; ++i) {
                    const hit = root.covHuts[i]
                    const hx = mapX(hit.x)
                    const hy = mapY(hit.z)
                    if (hx < px - 14 || hx > px + pw + 14 || hy < py - 14 || hy > py + ph + 14) continue
                    const sel = (i === root.selectedIndex)
                    const dense = n > 300
                    if (!dense) {
                        const gr = sel ? 15 : 10
                        const glow = ctx.createRadialGradient(hx, hy, 0, hx, hy, gr)
                        glow.addColorStop(0, sel ? "rgba(246,206,124,0.55)" : "rgba(246,206,124,0.34)")
                        glow.addColorStop(1, "rgba(246,206,124,0)")
                        ctx.fillStyle = glow
                        ctx.beginPath()
                        ctx.arc(hx, hy, gr, 0, Math.PI * 2)
                        ctx.fill()
                    }
                    const dotR = dense ? 2.2 : (sel ? 4.4 : 3.4)
                    ctx.beginPath()
                    ctx.arc(hx, hy, dotR, 0, Math.PI * 2)
                    ctx.fillStyle = sel ? "#FFF0CC" : Theme.mapAccent
                    ctx.fill()
                    ctx.strokeStyle = "rgba(42,24,10,0.75)"
                    ctx.lineWidth = 1
                    ctx.stroke()
                    if (sel) {
                        const pr = 8.8 + 1.4 * Math.sin(root.pulse)
                        ctx.beginPath()
                        ctx.arc(hx, hy, pr, 0, Math.PI * 2)
                        ctx.strokeStyle = "rgba(255,247,230,0.95)"
                        ctx.lineWidth = 1.6
                        ctx.stroke()
                        const label = "#" + (i + 1)
                        ctx.font = "600 10px '" + Theme.fontFamily + "'"
                        ctx.textAlign = "left"
                        ctx.textBaseline = "middle"
                        const tw = ctx.measureText(label).width
                        let lx = hx + 12
                        let ly = hy - 15
                        if (lx + tw + 14 > px + pw) lx = hx - tw - 22
                        if (ly - 9 < py) ly = hy + 18
                        ctx.fillStyle = "rgba(26,16,39,0.90)"
                        ctx.beginPath()
                        ctx.arc(lx + tw / 2, ly, 10, 0, Math.PI * 2)
                        ctx.fill()
                        ctx.strokeStyle = "rgba(246,206,124,0.55)"
                        ctx.lineWidth = 1
                        ctx.stroke()
                        ctx.fillStyle = "#FFE9B8"
                        ctx.fillText(label, lx, ly + 0.5)
                    }
                }
            }
        } else {
            const n = root.hits ? root.hits.length : 0
            for (let i = 0; i < n; ++i) {
                const hit = root.hits[i]
                const hx = mapX(hit.x)
                const hy = mapY(hit.z)
                if (hx < px - 14 || hx > px + pw + 14 || hy < py - 14 || hy > py + ph + 14) continue
                const sel = (i === root.selectedIndex)
                const dense = n > 300

                if (!dense) {
                    const gr = sel ? 16 : 11
                    const glow = ctx.createRadialGradient(hx, hy, 0, hx, hy, gr)
                    glow.addColorStop(0, sel ? "rgba(246,206,124,0.52)" : "rgba(246,206,124,0.32)")
                    glow.addColorStop(1, "rgba(246,206,124,0)")
                    ctx.fillStyle = glow
                    ctx.beginPath()
                    ctx.arc(hx, hy, gr, 0, Math.PI * 2)
                    ctx.fill()
                    ctx.beginPath()
                    ctx.arc(hx, hy, sel ? 6.4 : 5.2, 0, Math.PI * 2)
                    ctx.fillStyle = sel ? "rgba(246,206,124,0.40)" : "rgba(246,206,124,0.25)"
                    ctx.fill()
                }

                const dotR = dense ? 2.2 : (sel ? 4.6 : 3.6)
                ctx.beginPath()
                ctx.arc(hx, hy, dotR, 0, Math.PI * 2)
                ctx.fillStyle = sel ? "#FFF0CC" : Theme.mapAccent
                ctx.fill()
                ctx.strokeStyle = "rgba(42,24,10,0.72)"
                ctx.lineWidth = 1
                ctx.stroke()

                if (sel) {
                    const pr = 9.2 + 1.5 * Math.sin(root.pulse)
                    ctx.beginPath()
                    ctx.arc(hx, hy, pr, 0, Math.PI * 2)
                    ctx.strokeStyle = "rgba(255,247,230,0.95)"
                    ctx.lineWidth = 1.6
                    ctx.stroke()
                    ctx.beginPath()
                    ctx.arc(hx, hy, pr + 5.5, 0, Math.PI * 2)
                    ctx.strokeStyle = "rgba(246,206,124,0.28)"
                    ctx.lineWidth = 1
                    ctx.stroke()

                    const label = "#" + (hit.rank !== undefined ? hit.rank : (i + 1))
                    ctx.font = "600 10px '" + Theme.fontFamily + "'"
                    ctx.textAlign = "left"
                    ctx.textBaseline = "middle"
                    const tw = ctx.measureText(label).width
                    let lx = hx + 12
                    let ly = hy - 15
                    if (lx + tw + 12 > px + pw) lx = hx - tw - 20
                    if (ly - 9 < py) ly = hy + 18
                    ctx.fillStyle = "rgba(26,16,39,0.90)"
                    ctx.beginPath()
                    ctx.arc(lx + tw / 2, ly, 10, 0, Math.PI * 2)
                    ctx.fill()
                    ctx.strokeStyle = "rgba(246,206,124,0.55)"
                    ctx.lineWidth = 1
                    ctx.stroke()
                    ctx.fillStyle = "#FFE9B8"
                    ctx.fillText(label, lx, ly + 0.5)
                }
            }
        }

        // ---- scan line (scanning Z bands from minZ to maxZ) ----
        if (root.running && root.phase !== "coverage") {
            const prog = root.clamp(root.progress, 0, 1)
            const scanWorldZ = root.searchMinZ + prog * (root.searchMaxZ - root.searchMinZ + 1)
            const scanY = mapY(scanWorldZ)
            if (scanY >= py - 1 && scanY <= py + ph + 1) {
                const bandH = Math.min(ph, 46)
                if (prog > 0.001) {
                    const bandTop = Math.max(py, scanY - bandH)
                    const g = ctx.createLinearGradient(0, bandTop, 0, scanY)
                    g.addColorStop(0, "rgba(174,138,217,0)")
                    g.addColorStop(1, "rgba(174,138,217,0.20)")
                    ctx.fillStyle = g
                    ctx.fillRect(px, bandTop, pw, scanY - bandTop)
                }
                ctx.strokeStyle = "rgba(196,166,235,0.95)"
                ctx.lineWidth = 1.6
                ctx.beginPath()
                ctx.moveTo(px, scanY)
                ctx.lineTo(px + pw, scanY)
                ctx.stroke()
                ctx.strokeStyle = "rgba(246,206,124,0.35)"
                ctx.lineWidth = 1
                ctx.beginPath()
                ctx.moveTo(px, scanY + 2.5)
                ctx.lineTo(px + pw, scanY + 2.5)
                ctx.stroke()
            }
        }

        ctx.restore()   // plot clip

        // ---- corner brackets on the plot frame (outer rounded border is in paintMap) ----
        const bl = 13
        ctx.strokeStyle = "rgba(246,206,124,0.95)"
        ctx.lineWidth = 2
        ctx.lineCap = "round"
        const bc = [
            [px + 1.5, py + 1.5, 1, 1], [px + pw - 1.5, py + 1.5, -1, 1],
            [px + 1.5, py + ph - 1.5, 1, -1], [px + pw - 1.5, py + ph - 1.5, -1, -1]
        ]
        for (let c = 0; c < bc.length; ++c) {
            const x = bc[c][0], y = bc[c][1], dx = bc[c][2], dy = bc[c][3]
            ctx.beginPath()
            ctx.moveTo(x + dx * bl, y)
            ctx.lineTo(x, y)
            ctx.lineTo(x, y + dy * bl)
            ctx.stroke()
        }
        ctx.lineCap = "butt"

        // ---- axis ticks (inside the plot, on dark pills so biome colours stay readable) ----
        // X labels: bottom band (info pill / zoom buttons sit 26px above the
        // bottom edge); the bottom-left corner holds the Z-min label, so X-min
        // sits just to its right. Z labels: top-left, middle-left, bottom-left.
        // Anchors are a little inset from the rounded corners so no pill is
        // clipped by the card radius at 1000x650.
        const tickY = py + ph - 13
        const zBottomLabel = "Z " + root.fmtInt(Math.floor(viewBottom))
        ctx.font = "9px '" + Theme.fontFamily + "'"
        const xLeftAnchor = px + 8 + ctx.measureText(zBottomLabel).width + 12 + 6
        root.drawTick(ctx, "X " + root.fmtInt(Math.ceil(viewLeft)), xLeftAnchor, tickY, "left")
        root.drawTick(ctx, "X " + root.fmtInt(Math.round(root.curCX)), cx, tickY, "center")
        root.drawTick(ctx, "X " + root.fmtInt(Math.floor(viewRight)), px + pw - 14, tickY, "right")
        root.drawTick(ctx, "Z " + root.fmtInt(Math.ceil(viewTop)), px + 8, py + 13, "left")
        root.drawTick(ctx, "Z " + root.fmtInt(Math.round(root.curCZ)), px + 8, cy, "left")
        root.drawTick(ctx, zBottomLabel, px + 8, tickY, "left")

        ctx.restore()   // rounded outer clip
    }
}
