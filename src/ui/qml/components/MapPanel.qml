import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import WitchFinder

// Purple world-distribution map drawn with Qt Quick Canvas.
// The square plot covers the fixed search range (524,288 blocks across) at
// zoom 1; scroll wheel / buttons zoom, drag pans when zoomed in.
Item {
    id: root

    property var hits: []
    property int selectedIndex: -1
    property string seed: ""
    property int platform: 0
    property int mode: 0
    property int regionMinX: -512
    property int regionMaxX: 511
    property int regionMinZ: -512
    property int regionMaxZ: 511
    property int blockExtent: 524288
    property int regionCount: 1048576
    property bool running: false
    property bool cancelling: false
    property real progress: 0.0

    property real zoom: 1.0
    property real centerX: 0.0
    property real centerZ: 0.0
    property real pulse: 0.0

    readonly property real halfExtent: blockExtent / 2
    readonly property real viewSpan: blockExtent / Math.max(1.0, zoom)
    readonly property real plotSize: Math.max(100, Math.min(width - 100, height - 44))
    readonly property real plotX: (width - plotSize) / 2 + 6
    readonly property real plotY: (height - plotSize) / 2 - 2

    signal hitClicked(int index)

    // ---- coordinate helpers -------------------------------------------------
    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)) }

    function fmtInt(v) {
        const n = Math.round(Number(v))
        return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, ",")
    }

    function worldToX(wx) {
        return root.plotX + root.plotSize / 2 + (wx - root.centerX) / root.viewSpan * root.plotSize
    }

    function worldToY(wz) {
        return root.plotY + root.plotSize / 2 + (wz - root.centerZ) / root.viewSpan * root.plotSize
    }

    function clampCenter() {
        const maxC = Math.max(0, root.halfExtent - root.viewSpan / 2)
        root.centerX = root.clamp(root.centerX, -maxC, maxC)
        root.centerZ = root.clamp(root.centerZ, -maxC, maxC)
    }

    function resetView() {
        root.zoom = 1.0
        root.centerX = 0.0
        root.centerZ = 0.0
    }

    function focusHits() {
        if (!root.hits || root.hits.length === 0) {
            root.resetView()
            return
        }
        let minX = Infinity, maxX = -Infinity, minZ = Infinity, maxZ = -Infinity
        for (let i = 0; i < root.hits.length; ++i) {
            const h = root.hits[i]
            minX = Math.min(minX, h.x)
            maxX = Math.max(maxX, h.x)
            minZ = Math.min(minZ, h.z)
            maxZ = Math.max(maxZ, h.z)
        }
        const spread = Math.max(maxX - minX, maxZ - minZ, 9000)
        const wanted = spread * 2.2 + 12000
        root.zoom = root.clamp(root.blockExtent / wanted, 1.0, 12.0)
        root.centerX = (minX + maxX) / 2
        root.centerZ = (minZ + maxZ) / 2
        root.clampCenter()
    }

    function zoomBy(factor) {
        root.zoom = root.clamp(root.zoom * factor, 1.0, 12.0)
        root.clampCenter()
    }

    function panByPixels(dx, dy) {
        if (root.zoom <= 1.001) return
        root.centerX -= dx / root.plotSize * root.viewSpan
        root.centerZ -= dy / root.plotSize * root.viewSpan
        root.clampCenter()
    }

    function hitIndexAt(mx, my) {
        if (!root.hits || root.hits.length === 0) return -1
        let best = -1
        let bestD = 15 * 15
        for (let i = 0; i < root.hits.length; ++i) {
            const h = root.hits[i]
            const dx = root.worldToX(h.x) - mx
            const dy = root.worldToY(h.z) - my
            const d = dx * dx + dy * dy
            if (d < bestD) {
                bestD = d
                best = i
            }
        }
        return best
    }

    function infoLine() {
        const _localeTag = backend.locale
        if (root.selectedIndex >= 0 && root.hits && root.selectedIndex < root.hits.length) {
            const h = root.hits[root.selectedIndex]
            return "#" + (h.rank !== undefined ? h.rank : root.selectedIndex + 1)
                    + "  X " + root.fmtInt(h.x) + "  Z " + root.fmtInt(h.z)
                    + "  " + qsTranslate("WitchFinder", "估算 Y") + " " + h.approxY
        }
        return qsTranslate("WitchFinder", "区域") + " " + root.regionMinX + "…" + root.regionMaxX
                + "  ·  " + qsTranslate("WitchFinder", "缩放") + " "
                + (Math.round(root.zoom * 10) / 10) + "×"
    }

    function emptyHint() {
        const _localeTag = backend.locale
        if (root.mode === 1) return qsTranslate("WitchFinder", "农场规划模式 · 不显示低 Y 命中")
        if (root.running) {
            return (root.cancelling ? qsTranslate("WitchFinder", "正在停止…")
                                    : qsTranslate("WitchFinder", "正在扫描…"))
                    + " " + Math.round(root.progress * 100) + "%"
        }
        if (root.cancelling) return qsTranslate("WitchFinder", "正在停止…")
        if (root.hits.length > 0) return ""
        // phase is passed implicitly through running/hits; the parent keeps
        // the hint simple and truthful for the idle / no-hit cases.
        return root.emptyHintText.length > 0 ? root.emptyHintText
                                              : qsTranslate("WitchFinder", "开始搜索后，命中点会显示在这里")
    }

    property string emptyHintText: ""

    // ---- canvas -------------------------------------------------------------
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
                              : (root.zoom > 1.001 ? Qt.OpenHandCursor : Qt.ArrowCursor)
                return
            }
            if (Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) > 4) dragging = true
            if (dragging && root.zoom > 1.001) {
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
            const step = wheel.angleDelta.y > 0 ? 1.2 : (1 / 1.2)
            root.zoomBy(step)
            wheel.accepted = true
        }
    }

    // redraw on data / selection / zoom changes
    onHitsChanged: {
        if (!root.hits || root.hits.length === 0) root.resetView()
        canvas.requestPaint()
    }
    onSelectedIndexChanged: canvas.requestPaint()
    onSeedChanged: canvas.requestPaint()
    onPlatformChanged: canvas.requestPaint()
    onModeChanged: canvas.requestPaint()
    onZoomChanged: canvas.requestPaint()
    onCenterXChanged: canvas.requestPaint()
    onCenterZChanged: canvas.requestPaint()
    onRunningChanged: canvas.requestPaint()
    onProgressChanged: canvas.requestPaint()
    onRegionMinXChanged: canvas.requestPaint()
    onBlockExtentChanged: canvas.requestPaint()

    Connections {
        target: Theme
        function onDarkChanged() { canvas.requestPaint() }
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

    // ---- seed pill (top-left inside the plot) --------------------------------
    Rectangle {
        visible: root.seed.length > 0 && root.plotSize > 110
        x: root.plotX + 8
        y: root.plotY + 8
        height: 24
        width: Math.min(seedRow.implicitWidth + 16, root.plotSize - 14)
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
        width: Math.min(parent.width - 48, 360)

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
            text: qsTranslate("WitchFinder", "地图会显示固定搜索范围、区域网格与命中的小屋候选；填写种子后即可预览。")
            color: "#B7A6CE"
            font.family: Theme.fontFamily
            font.pixelSize: 10
            wrapMode: Text.Wrap
            lineHeight: 1.35
        }
    }

    // ---- no-hit hint inside the plot -----------------------------------------
    Rectangle {
        id: noHitPill
        visible: root.seed.length > 0 && (!root.hits || root.hits.length === 0)
                 && root.mode === 0 && root.plotSize > 110
        x: root.plotX + (root.plotSize - width) / 2
        y: root.plotY + root.plotSize * 0.62
        height: 25
        width: Math.min(nhText.implicitWidth + 20, root.plotSize - 20)
        radius: 8
        color: "#D01A1027"
        border.width: 1
        border.color: "#1EFFFFFF"

        Text {
            id: nhText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, root.plotSize - 40)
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
        visible: root.seed.length > 0 && root.plotSize > 110
        x: root.plotX + 8
        y: root.plotY + root.plotSize - height - 8
        height: 23
        width: Math.min(infoText.implicitWidth + 16, root.plotSize - 54)
        radius: 7
        color: "#D91A1027"
        border.width: 1
        border.color: "#24FFFFFF"

        Text {
            id: infoText
            anchors.left: parent.left
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.plotSize - 70)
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
        visible: root.seed.length > 0 && root.plotSize > 110
        x: root.plotX + root.plotSize - 34
        y: root.plotY + root.plotSize - height - 8
        spacing: 4

        Rectangle {
            width: 26
            height: 26
            radius: 8
            color: focusMouse.containsMouse ? "#3C2C59" : "#D91A1027"
            border.width: 1
            border.color: focusMouse.containsMouse ? "#9B75CC" : "#24FFFFFF"
            visible: root.hits && root.hits.length > 0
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
                onClicked: root.focusHits()
            }
            ToolTip.visible: focusMouse.containsMouse
            ToolTip.text: qsTranslate("WitchFinder", "聚焦命中")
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
                onClicked: root.zoomBy(1.35)
            }
            ToolTip.visible: inMouse.containsMouse
            ToolTip.text: qsTranslate("WitchFinder", "放大")
        }
        Rectangle {
            width: 26
            height: 26
            radius: 8
            color: outMouse.containsMouse ? "#3C2C59" : "#D91A1027"
            border.width: 1
            border.color: outMouse.containsMouse ? "#9B75CC" : "#24FFFFFF"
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
                cursorShape: Qt.PointingHandCursor
                onClicked: root.zoomBy(1 / 1.35)
            }
            ToolTip.visible: outMouse.containsMouse
            ToolTip.text: qsTranslate("WitchFinder", "缩小")
        }
    }

    // ---- zoom readout (top-right inside the plot; hidden on tiny plots) ------
    Rectangle {
        visible: root.seed.length > 0 && root.plotSize >= 230
        x: root.plotX + root.plotSize - width - 8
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
            text: qsTranslate("WitchFinder", "缩放") + " " + (Math.round(root.zoom * 10) / 10) + "×"
            color: "#EADFF8"
            font.family: Theme.monoFamily
            font.pixelSize: 9
        }
    }

    // ---- Canvas painting ------------------------------------------------------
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

    function paintMap(ctx) {
        const w = root.width
        const h = root.height
        if (w <= 0 || h <= 0) return
        ctx.clearRect(0, 0, w, h)
        ctx.save()
        root.roundedRect(ctx, 0.5, 0.5, w - 1, h - 1, 12)
        ctx.clip()

        // deep plum backdrop with a diagonal gradient
        const bg = ctx.createLinearGradient(0, 0, w, h)
        bg.addColorStop(0, Theme.mapBg)
        bg.addColorStop(0.55, Theme.mapBg2)
        bg.addColorStop(1, Theme.mapBg)
        ctx.fillStyle = bg
        ctx.fillRect(0, 0, w, h)

        // soft organic blobs (decor only — not a biome map)
        const base = Math.min(w, h)
        root.softBlob(ctx, w * 0.18, h * 0.22, base * 0.60, base * 0.40, "137,108,196", 0.30)
        root.softBlob(ctx, w * 0.84, h * 0.16, base * 0.52, base * 0.34, "183,140,224", 0.22)
        root.softBlob(ctx, w * 0.70, h * 0.92, base * 0.72, base * 0.42, "82,62,140", 0.36)
        root.softBlob(ctx, w * 0.10, h * 0.90, base * 0.42, base * 0.30, "221,170,96", 0.13)
        root.softBlob(ctx, w * 0.50, h * 0.50, base * 0.80, base * 0.55, "110,84,170", 0.15)

        // sparse star-like dust
        for (let i = 0; i < 46; ++i) {
            const sx = ((i * 977 + 131) % 1000) / 1000 * w
            const sy = ((i * 613 + 47) % 1000) / 1000 * h
            ctx.beginPath()
            ctx.arc(sx, sy, 0.7 + (i % 3) * 0.35, 0, Math.PI * 2)
            ctx.fillStyle = "rgba(229,216,248," + (0.08 + (i % 4) * 0.035) + ")"
            ctx.fill()
        }

        const size = root.plotSize
        if (root.seed.length > 0 && size > 0) {
            const px = root.plotX
            const py = root.plotY
            const cx = px + size / 2
            const cy = py + size / 2
            const span = root.viewSpan
            const viewLeft = root.centerX - span / 2
            const viewRight = root.centerX + span / 2
            const viewTop = root.centerZ - span / 2
            const viewBottom = root.centerZ + span / 2
            const mapX = function(wx) { return cx + (wx - root.centerX) / span * size }
            const mapY = function(wz) { return cy + (wz - root.centerZ) / span * size }

            // plot plate
            const plate = ctx.createLinearGradient(px, py, px + size, py + size)
            plate.addColorStop(0, "rgba(155,117,204,0.16)")
            plate.addColorStop(1, "rgba(88,63,142,0.10)")
            ctx.fillStyle = plate
            ctx.fillRect(px, py, size, size)

            ctx.save()
            ctx.beginPath()
            ctx.rect(px, py, size, size)
            ctx.clip()

            // faint distance rings around the origin
            const rings = [65536, 131072, 196608]
            for (let r = 0; r < rings.length; ++r) {
                const rpx = rings[r] / span * size
                if (rpx > 10 && rpx < size * 0.74) {
                    ctx.beginPath()
                    ctx.setLineDash([3, 5])
                    ctx.strokeStyle = "rgba(229,216,248,0.16)"
                    ctx.lineWidth = 1
                    ctx.arc(mapX(0), mapY(0), rpx, 0, Math.PI * 2)
                    ctx.stroke()
                }
            }
            ctx.setLineDash([])

            // region grid (adaptive: 64 regions per cell at zoom 1)
            const level = Math.max(0, Math.floor(Math.log2(Math.max(1.0, root.zoom))))
            const stepBlocks = 32768 / Math.pow(2, level)
            const kx0 = Math.ceil(viewLeft / stepBlocks)
            const kx1 = Math.floor(viewRight / stepBlocks)
            for (let k = kx0; k <= kx1; ++k) {
                const gx = mapX(k * stepBlocks)
                ctx.beginPath()
                ctx.moveTo(gx, py)
                ctx.lineTo(gx, py + size)
                ctx.strokeStyle = (k === 0) ? "rgba(229,216,248,0.20)" : "rgba(229,216,248,0.075)"
                ctx.lineWidth = 1
                ctx.stroke()
            }
            const kz0 = Math.ceil(viewTop / stepBlocks)
            const kz1 = Math.floor(viewBottom / stepBlocks)
            for (let k = kz0; k <= kz1; ++k) {
                const gy = mapY(k * stepBlocks)
                ctx.beginPath()
                ctx.moveTo(px, gy)
                ctx.lineTo(px + size, gy)
                ctx.strokeStyle = (k === 0) ? "rgba(229,216,248,0.20)" : "rgba(229,216,248,0.075)"
                ctx.lineWidth = 1
                ctx.stroke()
            }

            // search-range boundary
            const bx0 = mapX(root.regionMinX * 512)
            const bx1 = mapX((root.regionMaxX + 1) * 512)
            const by0 = mapY(root.regionMinZ * 512)
            const by1 = mapY((root.regionMaxZ + 1) * 512)
            if (bx1 > px && bx0 < px + size && by1 > py && by0 < py + size) {
                const inside = bx0 >= px - 1 && bx1 <= px + size + 1
                               && by0 >= py - 1 && by1 <= py + size + 1
                ctx.strokeStyle = inside ? "rgba(246,206,124,0.82)" : "rgba(246,206,124,0.26)"
                ctx.lineWidth = 1.2
                ctx.strokeRect(bx0, by0, bx1 - bx0, by1 - by0)
                if (inside) {
                    const cl = Math.min(16, Math.max(8, (bx1 - bx0) * 0.16))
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

            // origin crosshair
            const ox = mapX(0)
            const oy = mapY(0)
            if (ox > px - 4 && ox < px + size + 4 && oy > py - 4 && oy < py + size + 4) {
                ctx.strokeStyle = "rgba(246,206,124,0.55)"
                ctx.lineWidth = 1
                ctx.beginPath()
                ctx.moveTo(Math.max(px, ox - 7), oy)
                ctx.lineTo(Math.min(px + size, ox + 7), oy)
                ctx.moveTo(ox, Math.max(py, oy - 7))
                ctx.lineTo(ox, Math.min(py + size, oy + 7))
                ctx.stroke()
                ctx.beginPath()
                ctx.arc(ox, oy, 2.4, 0, Math.PI * 2)
                ctx.fillStyle = "rgba(246,206,124,0.9)"
                ctx.fill()
            }

            // hit markers
            const n = root.hits ? root.hits.length : 0
            for (let i = 0; i < n; ++i) {
                const hit = root.hits[i]
                const hx = mapX(hit.x)
                const hy = mapY(hit.z)
                if (hx < px - 14 || hx > px + size + 14 || hy < py - 14 || hy > py + size + 14) continue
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

                    // rank label near the selected marker
                    const label = "#" + (hit.rank !== undefined ? hit.rank : (i + 1))
                    ctx.font = "600 10px '" + Theme.fontFamily + "'"
                    ctx.textAlign = "left"
                    ctx.textBaseline = "middle"
                    const tw = ctx.measureText(label).width
                    let lx = hx + 12
                    let ly = hy - 15
                    if (lx + tw + 12 > px + size) lx = hx - tw - 20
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

            // scanning band, bottom-to-top? the engine scans Z from min to max
            if (root.running) {
                const prog = root.clamp(root.progress, 0, 1)
                const scanY = py + prog * size
                const bandH = Math.min(size, 46)
                if (prog > 0.001) {
                    const bandTop = Math.max(py, scanY - bandH)
                    const g = ctx.createLinearGradient(0, bandTop, 0, scanY)
                    g.addColorStop(0, "rgba(174,138,217,0)")
                    g.addColorStop(1, "rgba(174,138,217,0.20)")
                    ctx.fillStyle = g
                    ctx.fillRect(px, bandTop, size, scanY - bandTop)
                }
                ctx.strokeStyle = "rgba(196,166,235,0.95)"
                ctx.lineWidth = 1.6
                ctx.beginPath()
                ctx.moveTo(px, scanY)
                ctx.lineTo(px + size, scanY)
                ctx.stroke()
                ctx.strokeStyle = "rgba(246,206,124,0.35)"
                ctx.lineWidth = 1
                ctx.beginPath()
                ctx.moveTo(px, scanY + 2.5)
                ctx.lineTo(px + size, scanY + 2.5)
                ctx.stroke()
            }

            ctx.restore()

            // plot border + corner brackets
            ctx.strokeStyle = "rgba(216,183,250,0.34)"
            ctx.lineWidth = 1
            ctx.strokeRect(px + 0.5, py + 0.5, size - 1, size - 1)
            const bl = 13
            ctx.strokeStyle = "rgba(246,206,124,0.95)"
            ctx.lineWidth = 2
            ctx.lineCap = "round"
            const bc = [
                [px + 1, py + 1, 1, 1], [px + size - 1, py + 1, -1, 1],
                [px + 1, py + size - 1, 1, -1], [px + size - 1, py + size - 1, -1, -1]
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

            // axis ticks (outside the plot, inside the gutters)
            ctx.font = "10px '" + Theme.fontFamily + "'"
            ctx.fillStyle = "rgba(229,216,248,0.68)"
            ctx.textBaseline = "middle"
            const xTicks = [
                { v: viewLeft, x: px, a: "left" },
                { v: root.centerX, x: cx, a: "center" },
                { v: viewRight, x: px + size, a: "right" }
            ]
            for (let t = 0; t < xTicks.length; ++t) {
                ctx.textAlign = xTicks[t].a
                ctx.fillText(root.fmtInt(Math.round(xTicks[t].v)), xTicks[t].x, py + size + 14)
            }
            const zTicks = [
                { v: viewTop, y: py, a: "top" },
                { v: root.centerZ, y: cy, a: "middle" },
                { v: viewBottom, y: py + size, a: "bottom" }
            ]
            ctx.textAlign = "right"
            for (let t = 0; t < zTicks.length; ++t) {
                let ty = zTicks[t].y
                if (zTicks[t].a === "top") ty += 5
                if (zTicks[t].a === "bottom") ty -= 5
                ctx.fillText(root.fmtInt(Math.round(zTicks[t].v)), px - 8, ty)
            }
            ctx.font = "9px '" + Theme.fontFamily + "'"
            ctx.fillStyle = "rgba(229,216,248,0.45)"
            ctx.textAlign = "left"
            ctx.fillText("Z ↓", 8, 14)
            ctx.textAlign = "right"
            ctx.fillText("X →", w - 10, h - 12)
        }

        ctx.restore()

        // outer hairline
        root.roundedRect(ctx, 0.5, 0.5, w - 1, h - 1, 12)
        ctx.strokeStyle = Theme.alpha(Theme.mapBorder, 0.45)
        ctx.lineWidth = 1
        ctx.stroke()
    }
}
