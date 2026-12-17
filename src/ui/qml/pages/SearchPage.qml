import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import WitchFinder

Item {
    id: page

    readonly property int leftWidth: Math.max(300, Math.min(360, width * 0.35))
    readonly property var activeHits: {
        // Reading phase (stateChanged) keeps this fresh after bridge resets.
        const _phase = backend.phase
        return (backend.platform === 0 && backend.mode === 0) ? backend.hits : []
    }
    readonly property int hitCount: activeHits ? activeHits.length : 0
    readonly property bool compactCols: resultsCard.width < 480
    readonly property real colRank: compactCols ? 28 : 34
    readonly property real colDist: compactCols ? 68 : 82
    readonly property real colTp: compactCols ? 54 : 70

    property int selectedIndex: -1
    property int lastHitCount: 0
    property bool rangeNoteOpen: false

    // ---------------------------------------------------------------- helpers
    function fmtInt(v) {
        return String(Math.round(Number(v))).replace(/\B(?=(\d{3})+(?!\d))/g, ",")
    }

    function fmtElapsed(seconds) {
        const total = Math.max(0, Math.floor(Number(seconds) || 0))
        const m = Math.floor(total / 60)
        const s = total % 60
        return (m < 10 ? "0" : "") + m + ":" + (s < 10 ? "0" : "") + s
    }

    function tpOf(hit) {
        if (!hit) return ""
        if (hit.tp && hit.tp.length > 0) return hit.tp
        return "/tp " + hit.x + " " + hit.approxY + " " + hit.z
    }

    function selectedHit() {
        if (!page.activeHits || page.selectedIndex < 0 || page.selectedIndex >= page.activeHits.length)
            return null
        return page.activeHits[page.selectedIndex]
    }

    function copyHit(hit) {
        if (!hit) return
        const tp = page.tpOf(hit)
        backend.copyText(tp)
        toast.show(qsTranslate("WitchFinder", "已复制 /tp"), tp, "success")
    }

    function activateHit(index) {
        if (index < 0 || index >= page.hitCount) return
        page.selectedIndex = index
        page.copyHit(page.activeHits[index])
    }

    function selectFromMap(index) {
        if (index < 0 || index >= page.hitCount) return
        page.selectedIndex = index
        resultList.positionViewAtIndex(index, ListView.Contain)
    }

    function syncSelection() {
        const count = page.hitCount
        if (count === 0) {
            if (page.selectedIndex !== -1) page.selectedIndex = -1
        } else if (page.selectedIndex < 0 || page.selectedIndex >= count) {
            page.selectedIndex = 0
        }
    }

    function handleSessionChange() {
        const count = page.hitCount
        const gained = count > 0 && page.lastHitCount === 0
        page.lastHitCount = count
        page.syncSelection()
        const ph = backend.phase
        if (ph === "running") {
            page.rangeNoteOpen = false
            mapPanel.resetView()
        }
        if (count === 0) mapPanel.resetView()
        else if (gained) Qt.callLater(function() { mapPanel.focusHits() })
    }

    function openOverlay(name) {
        if (name === "more") moreOptionsOverlay.opened = true
        else if (name === "lowY") lowYOverlay.opened = true
        else if (name === "validate") page.openValidate()
    }

    function openValidate() {
        validateOverlay.setCandidate(backend.seed.trim(), page.selectedHit())
        validateOverlay.opened = true
    }

    function presetClick() {
        toast.show(qsTranslate("WitchFinder", "范围预设规划中"),
                   qsTranslate("WitchFinder", "v0.2 固定为区域 −512…511"), "info")
    }

    function errorText() {
        const _localeTag = backend.locale
        if (backend.errorKind === "invalidSeed")
            return qsTranslate("WitchFinder", "种子无效：请输入 −2^63 到 2^63−1 之间的整数。")
        if (backend.errorKind === "internal")
            return qsTranslate("WitchFinder", "搜索失败：内部错误，请重试或查看活动栏。")
        if (backend.errorKind === "translation")
            return qsTranslate("WitchFinder", "界面语言加载失败：已保留当前语言。")
        return qsTranslate("WitchFinder", "出现错误，请重试。")
    }

    function blockText() {
        const _localeTag = backend.locale
        const r = backend.startBlockReason
        if (r === "emptySeed") return qsTranslate("WitchFinder", "缺少必要信息")
        if (r === "invalidSeed") return qsTranslate("WitchFinder", "种子无效")
        if (r === "bedrock") return qsTranslate("WitchFinder", "基岩版暂未接入")
        if (r === "farmMode") return qsTranslate("WitchFinder", "农场规划暂未接入")
        if (r === "running") return qsTranslate("WitchFinder", "正在搜索…")
        return ""
    }

    function actionHint() {
        const _localeTag = backend.locale
        const r = backend.startBlockReason
        if (r === "running")
            return backend.cancelling ? qsTranslate("WitchFinder", "正在停止搜索，请稍候…")
                                      : qsTranslate("WitchFinder", "搜索进行中 · 可点击「取消」提前结束并保留已有结果")
        if (r === "emptySeed") return qsTranslate("WitchFinder", "缺少必要信息") + " · " + qsTranslate("WitchFinder", "请先填写世界种子")
        if (r === "invalidSeed") return qsTranslate("WitchFinder", "种子无效") + " · " + qsTranslate("WitchFinder", "请输入 −2^63 到 2^63−1 之间的整数")
        if (r === "bedrock") return qsTranslate("WitchFinder", "基岩版暂未接入") + " · " + qsTranslate("WitchFinder", "当前仅支持 Java 26.3")
        if (r === "farmMode") return qsTranslate("WitchFinder", "农场规划暂未接入") + " · " + qsTranslate("WitchFinder", "点击「低 Y 查找」可返回")
        if (backend.phase === "completed")
            return qsTranslate("WitchFinder", "搜索完成 · 命中 ") + page.hitCount + qsTranslate("WitchFinder", " 条 · 用时 ") + page.fmtElapsed(backend.elapsedSeconds)
        if (backend.phase === "cancelled")
            return qsTranslate("WitchFinder", "已停止 · 保留 ") + page.hitCount + qsTranslate("WitchFinder", " 条结果")
        if (backend.phase === "failed")
            return qsTranslate("WitchFinder", "搜索失败 · 请查看错误提示后重试")
        return qsTranslate("WitchFinder", "就绪 · 将扫描 ") + page.fmtInt(backend.total > 0 ? backend.total : backend.regionCount) + qsTranslate("WitchFinder", " 个区域 · 约 ±262,144 方块")
    }

    function actionHintColor() {
        if (backend.startBlockReason === "invalidSeed" || backend.phase === "failed") return Theme.danger
        if (backend.startBlockReason === "bedrock" || backend.startBlockReason === "farmMode") return Theme.amber
        return Theme.muted
    }

    function runningLabel() {
        const _localeTag = backend.locale
        const pct = (Math.max(0, Math.min(1, backend.progress)) * 100).toFixed(1) + "%"
        if (backend.cancelling) return qsTranslate("WitchFinder", "正在停止…") + "  " + pct
        let s = qsTranslate("WitchFinder", "正在搜索 ") + pct + "  ·  " + page.fmtElapsed(backend.elapsedSeconds)
        if (page.leftWidth >= 332) {
            s += "  ·  " + qsTranslate("WitchFinder", "已扫描 ") + page.fmtInt(backend.processed)
                    + " / " + page.fmtInt(backend.total)
        }
        return s
    }

    function resultsHint() {
        const _localeTag = backend.locale
        if (backend.mode === 1) return qsTranslate("WitchFinder", "农场规划 · 预览")
        if (page.hitCount > 0) return qsTranslate("WitchFinder", "点击行复制 /tp 命令")
        return qsTranslate("WitchFinder", "还没有结果")
    }

    function mapEmptyHint() {
        const _localeTag = backend.locale
        if (backend.platform === 1) return qsTranslate("WitchFinder", "基岩版搜索尚未接入（界面预览）")
        if (backend.mode === 1) return qsTranslate("WitchFinder", "农场规划模式 · 不显示低 Y 命中")
        const ph = backend.phase
        if (ph === "completed") return qsTranslate("WitchFinder", "没有找到估算 Y ≤ -40 的候选")
        if (ph === "cancelled") return qsTranslate("WitchFinder", "已停止 · 尚无命中")
        if (ph === "failed") return qsTranslate("WitchFinder", "搜索失败")
        return qsTranslate("WitchFinder", "开始搜索后，命中点会显示在这里")
    }

    function emptyIconName() {
        if (backend.mode === 1) return "target"
        if (backend.platform === 1) return "info"
        if (backend.running) return "refresh"
        if (backend.phase === "failed") return "warning"
        if (backend.phase === "cancelled") return "stop"
        return "search"
    }

    function emptyAccent() {
        if (backend.phase === "failed") return Theme.danger
        if (backend.phase === "completed" || backend.phase === "cancelled" || backend.running
                || backend.mode === 1 || backend.platform === 1) return Theme.amber
        return Theme.brandText
    }

    function emptyTitle() {
        const _localeTag = backend.locale
        if (backend.mode === 1) return qsTranslate("WitchFinder", "农场规划尚未接入")
        if (backend.platform === 1) return qsTranslate("WitchFinder", "基岩版搜索尚未接入")
        if (backend.running) return backend.cancelling ? qsTranslate("WitchFinder", "正在停止…")
                                                       : qsTranslate("WitchFinder", "正在搜索…")
        if (backend.phase === "failed") return qsTranslate("WitchFinder", "搜索失败")
        if (backend.phase === "cancelled") return qsTranslate("WitchFinder", "已停止 · 保留 0 条结果")
        if (backend.phase === "completed") return qsTranslate("WitchFinder", "没有找到估算 Y ≤ ") + backend.threshold + qsTranslate("WitchFinder", " 的候选。")
        return qsTranslate("WitchFinder", "填写种子并开始搜索后，结果会显示在这里。")
    }

    function emptySub() {
        const _localeTag = backend.locale
        if (backend.mode === 1) return qsTranslate("WitchFinder", "可建农场评分、覆盖率与 AFK 挂机点规划中；点击左侧「返回低 Y 查找」回到当前可用模式。")
        if (backend.platform === 1) return qsTranslate("WitchFinder", "基岩版搜索将在后续版本接入（界面预览）；当前仅支持 Java 26.3。")
        if (backend.running) {
            if (backend.cancelling) return qsTranslate("WitchFinder", "正在停止搜索，已找到的结果会保留。")
            return qsTranslate("WitchFinder", "已扫描 ") + page.fmtInt(backend.processed)
                    + " / " + page.fmtInt(backend.total) + qsTranslate("WitchFinder", " 个区域 · 完成后一次性显示结果")
        }
        if (backend.phase === "failed") return qsTranslate("WitchFinder", "搜索过程出现内部错误；请查看左侧错误提示后重试，详情可在活动栏查看。")
        if (backend.phase === "cancelled") return qsTranslate("WitchFinder", "已停止 · 当前没有命中的候选；可以重新开始搜索。")
        if (backend.phase === "completed") return qsTranslate("WitchFinder", "可以尝试更换种子；v0.2 的搜索范围固定为区域 −512…511，暂不支持扩大范围。")
        if (backend.errorKind === "invalidSeed")
            return qsTranslate("WitchFinder", "请填写有效的世界种子：−2^63 到 2^63−1 之间的整数。")
        if (backend.seed.trim().length === 0)
            return qsTranslate("WitchFinder", "填写世界种子后，点击左侧「开始搜索」；也可以先用示例种子 -143551518615525778 体验。")
        return qsTranslate("WitchFinder", "点击左侧「开始搜索」，结果会按估算 Y 升序显示。")
    }

    function noticeText() {
        const _localeTag = backend.locale
        if (backend.phase === "cancelled")
            return qsTranslate("WitchFinder", "已停止 · 保留 ") + page.hitCount + qsTranslate("WitchFinder", " 条结果")
        return qsTranslate("WitchFinder", "搜索失败")
                + (page.hitCount > 0 ? qsTranslate("WitchFinder", " · 保留 ") + page.hitCount + qsTranslate("WitchFinder", " 条结果")
                                     : qsTranslate("WitchFinder", " · 请查看错误提示后重试"))
    }

    function noticeBg() { return backend.phase === "failed" ? Theme.dangerSoft : Theme.amberSoft }
    function noticeBorder() {
        return backend.phase === "failed" ? Theme.alpha(Theme.danger, 0.35) : Theme.alpha(Theme.amber, 0.32)
    }
    function noticeFg() { return backend.phase === "failed" ? Theme.danger : Theme.amber }

    // -------------------------------------------------------------- lifecycle
    Component.onCompleted: {
        page.lastHitCount = page.hitCount
        page.syncSelection()
        if (page.hitCount > 0) {
            page.selectedIndex = 0
            Qt.callLater(function() { mapPanel.focusHits() })
        }
    }

    Connections {
        target: backend
        function onHitsChanged() { page.handleSessionChange() }
        function onStateChanged() { page.handleSessionChange() }
    }

    // ================================ layout =================================
    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 12
        anchors.bottomMargin: 8
        spacing: 8

        // ---- page header ----
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 1
                Text {
                    text: qsTranslate("WitchFinder", "搜索工作台")
                    color: Theme.ink
                    font.family: Theme.fontFamily
                    font.pixelSize: 21
                    font.weight: Font.DemiBold
                }
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: qsTranslate("WitchFinder", "输入世界种子，在固定范围内找出估算高度较低的沼泽女巫小屋候选。")
                    color: Theme.muted
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                }
            }
            StatusPill {
                text: qsTranslate("WitchFinder", "近似估算")
                tone: "amber"
                dot: true
            }
            Text {
                text: qsTranslate("WitchFinder", "建议进游戏确认")
                color: Theme.faint
                font.family: Theme.fontFamily
                font.pixelSize: 10
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10

            // ============================ LEFT COLUMN =========================
            ColumnLayout {
                Layout.preferredWidth: page.leftWidth
                Layout.minimumWidth: page.leftWidth
                Layout.maximumWidth: page.leftWidth
                Layout.fillHeight: true
                spacing: 7

                Flickable {
                    id: leftFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: width
                    contentHeight: leftCol.implicitHeight + 10
                    boundsBehavior: Flickable.StopAtBounds
                    interactive: contentHeight > height

                    function scrollBy(dy) {
                        const maxY = Math.max(0, contentHeight - height)
                        contentY = Math.max(0, Math.min(maxY, contentY - dy))
                    }

                    WheelHandler {
                        onWheel: (event) => {
                            leftFlick.scrollBy(event.angleDelta.y * 0.6)
                            event.accepted = true
                        }
                    }

                    ScrollBar.vertical: AppScrollBar { policy: ScrollBar.AsNeeded }

                    ColumnLayout {
                        id: leftCol
                        width: leftFlick.width - 9
                        spacing: 8

                        // ---------- 1. 搜索设置 ----------
                        AppCard {
                            Layout.fillWidth: true
                            title: qsTranslate("WitchFinder", "搜索设置")
                            tag: backend.platform === 0 ? "Java" : qsTranslate("WitchFinder", "基岩版")
                            hint: qsTranslate("WitchFinder", "平台、版本与种子")

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                SegmentedControl {
                                    Layout.fillWidth: true
                                    options: ["Java", qsTranslate("WitchFinder", "基岩版")]
                                    currentIndex: backend.platform
                                    enabled: !backend.running
                                    onActivated: function(index) { backend.platform = index }
                                }
                                AppComboBox {
                                    Layout.preferredWidth: 96
                                    model: [backend.version]
                                    currentIndex: 0
                                    enabled: !backend.running
                                    onActivated: function(index) { /* fixed v0.2: 26.3 only */ }
                                    ToolTip.visible: hovered
                                    ToolTip.text: qsTranslate("WitchFinder", "v0.2 仅支持 Minecraft 26.3；更多版本见「更多选项」")
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Layout.topMargin: 1

                                Text {
                                    text: qsTranslate("WitchFinder", "世界种子")
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                }
                                Item { Layout.fillWidth: true }
                                Item {
                                    Layout.preferredWidth: exampleText.implicitWidth + 4
                                    Layout.preferredHeight: 16

                                    Text {
                                        id: exampleText
                                        anchors.centerIn: parent
                                        text: qsTranslate("WitchFinder", "填入示例")
                                        color: Theme.brandText
                                        opacity: !exampleMouse.enabled ? 0.4 : (exampleMouse.containsMouse ? 1.0 : 0.8)
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.underline: exampleMouse.containsMouse
                                    }
                                    MouseArea {
                                        id: exampleMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        enabled: !backend.running
                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: backend.seed = "-143551518615525778"
                                    }
                                    ToolTip.visible: exampleMouse.containsMouse
                                    ToolTip.text: qsTranslate("WitchFinder", "示例种子 -143551518615525778（固定范围内命中 15008, -2784）")
                                }
                            }

                            Field {
                                id: seedField
                                Layout.fillWidth: true
                                placeholder: qsTranslate("WitchFinder", "填写种子，例如 -143551518615525778")
                                mono: true
                                inputHeight: 36
                                clearable: true
                                enabled: !backend.running
                                invalid: backend.errorKind === "invalidSeed" || backend.startBlockReason === "invalidSeed"
                                text: backend.seed
                                onTextChanged: if (text !== backend.seed) backend.seed = text
                                onEditingFinished: if (backend.canStart) backend.start()

                                Connections {
                                    target: backend
                                    function onSeedChanged() {
                                        if (seedField.text !== backend.seed) seedField.text = backend.seed
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Layout.topMargin: 1

                                SegmentedControl {
                                    Layout.fillWidth: true
                                    options: [qsTranslate("WitchFinder", "低 Y 查找"), qsTranslate("WitchFinder", "农场规划")]
                                    currentIndex: backend.mode
                                    enabled: !backend.running
                                    onActivated: function(index) { backend.mode = index }
                                }
                                AppButton {
                                    text: qsTranslate("WitchFinder", "更多选项")
                                    iconName: "sliders"
                                    small: true
                                    enabled: !backend.running
                                    onClicked: moreOptionsOverlay.opened = true
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                visible: backend.platform === 1
                                Layout.preferredHeight: bedrockNote.implicitHeight + 16
                                radius: 8
                                color: Theme.amberSoft
                                border.width: 1
                                border.color: Theme.alpha(Theme.amber, 0.32)

                                RowLayout {
                                    id: bedrockNote
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 9
                                    anchors.topMargin: 8
                                    anchors.bottomMargin: 8
                                    spacing: 7

                                    AppIcon { name: "warning"; iconSize: 13; tone: "auto"; Layout.alignment: Qt.AlignTop; Layout.topMargin: 1 }
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTranslate("WitchFinder", "基岩版搜索将在后续版本接入（界面预览）。当前仅 Java 26.3 可以开始搜索。")
                                        color: Theme.ink2
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        wrapMode: Text.Wrap
                                        lineHeight: 1.35
                                    }
                                }
                            }
                        }

                        // ---------- 2a. 低 Y 筛选 ----------
                        AppCard {
                            Layout.fillWidth: true
                            visible: backend.mode === 0
                            title: qsTranslate("WitchFinder", "低 Y 筛选")
                            tag: qsTranslate("WitchFinder", "固定条件")
                            hint: qsTranslate("WitchFinder", "近似估算")

                            Rectangle {
                                Layout.fillWidth: true
                                height: 44
                                radius: 10
                                color: Theme.brand50
                                border.width: 1
                                border.color: Theme.lineStrong

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    ColumnLayout {
                                        spacing: 0
                                        Text {
                                            text: qsTranslate("WitchFinder", "估算 Y 门槛")
                                            color: Theme.muted
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 9
                                        }
                                        RowLayout {
                                            spacing: 5
                                            Text {
                                                text: "≤ " + backend.threshold
                                                color: Theme.brandText
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 20
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                    }
                                    Item { Layout.fillWidth: true }
                                    StatusPill {
                                        text: qsTranslate("WitchFinder", "越低越稀有")
                                        tone: "amber"
                                    }
                                }
                            }

                            GridLayout {
                                Layout.fillWidth: true
                                columns: page.leftWidth < 330 ? 1 : 2
                                columnSpacing: 7
                                rowSpacing: 4

                                Repeater {
                                    model: [
                                        { label: qsTranslate("WitchFinder", "沼泽群系门"), on: true },
                                        { label: qsTranslate("WitchFinder", "footprint 地形估算"), on: true },
                                        { label: qsTranslate("WitchFinder", "真实生成验证"), on: false },
                                        { label: qsTranslate("WitchFinder", "可建农场评分"), on: false }
                                    ]
                                    delegate: Rectangle {
                                        Layout.fillWidth: true
                                        height: 25
                                        radius: 7
                                        color: Theme.surface2
                                        border.width: 1
                                        border.color: Theme.line

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            spacing: 5

                                            Rectangle {
                                                width: 5
                                                height: 5
                                                radius: 3
                                                color: modelData.on ? Theme.ok : Theme.amber
                                                opacity: modelData.on ? 1 : 0.65
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.label
                                                color: Theme.ink2
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                elide: Text.ElideRight
                                            }
                                            Text {
                                                text: modelData.on ? qsTranslate("WitchFinder", "已启用") : qsTranslate("WitchFinder", "规划中")
                                                color: modelData.on ? Theme.ok : Theme.amber
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 9
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                AppButton {
                                    text: qsTranslate("WitchFinder", "条件说明")
                                    iconName: "help"
                                    small: true
                                    onClicked: lowYOverlay.opened = true
                                }
                                Item { Layout.fillWidth: true }
                                AppButton {
                                    text: qsTranslate("WitchFinder", "清空结果")
                                    iconName: "trash"
                                    small: true
                                    ghost: true
                                    enabled: !backend.running && (page.hitCount > 0 || backend.phase !== "idle")
                                    onClicked: backend.clearResults()
                                    ToolTip.visible: hovered
                                    ToolTip.text: qsTranslate("WitchFinder", "清空当前结果并重置搜索状态")
                                }
                            }
                        }

                        // ---------- 2b. 农场规划占位（预览） ----------
                        AppCard {
                            Layout.fillWidth: true
                            visible: backend.mode === 1
                            title: qsTranslate("WitchFinder", "农场规划")
                            tag: qsTranslate("WitchFinder", "预览")
                            hint: qsTranslate("WitchFinder", "规划中")

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: farmCol.implicitHeight + 24
                                radius: 10
                                color: Theme.brand50
                                border.width: 1
                                border.color: Theme.lineStrong

                                ColumnLayout {
                                    id: farmCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    anchors.topMargin: 11
                                    spacing: 6

                                    RowLayout {
                                        spacing: 6
                                        AppIcon { name: "target"; iconSize: 14; tone: "auto" }
                                        Text {
                                            text: qsTranslate("WitchFinder", "农场规划 · 预览")
                                            color: Theme.ink
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                        }
                                        Item { Layout.fillWidth: true }
                                        StatusPill { text: qsTranslate("WitchFinder", "尚未接入"); tone: "amber" }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTranslate("WitchFinder", "规划中的能力：")
                                        color: Theme.muted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        topPadding: 2
                                    }
                                    Repeater {
                                        model: [
                                            qsTranslate("WitchFinder", "可建农场评分：评估候选能否改建为高效女巫小屋农场"),
                                            qsTranslate("WitchFinder", "覆盖率：农场平台覆盖与刷怪范围估算"),
                                            qsTranslate("WitchFinder", "AFK 挂机点：建议的挂机位置与安全距离")
                                        ]
                                        delegate: RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6
                                            Rectangle { width: 4; height: 4; radius: 2; color: Theme.amber; Layout.alignment: Qt.AlignTop; Layout.topMargin: 5 }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData
                                                color: Theme.ink2
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 10
                                                wrapMode: Text.Wrap
                                                lineHeight: 1.35
                                            }
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTranslate("WitchFinder", "当前为预览，不会执行农场规划计算，也不会生成任何结果。")
                                        color: Theme.muted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        wrapMode: Text.Wrap
                                        topPadding: 1
                                    }
                                    AppButton {
                                        text: qsTranslate("WitchFinder", "返回低 Y 查找")
                                        iconName: "arrow-right"
                                        small: true
                                        primary: true
                                        onClicked: backend.mode = 0
                                    }
                                }
                            }
                        }

                        // ---------- 3. 搜索范围 ----------
                        AppCard {
                            Layout.fillWidth: true
                            title: qsTranslate("WitchFinder", "搜索范围")
                            tag: qsTranslate("WitchFinder", "固定")
                            hint: qsTranslate("WitchFinder", "v0.2 只读")

                            Rectangle {
                                Layout.fillWidth: true
                                height: 50
                                radius: 10
                                color: Theme.surface2
                                border.width: 1
                                border.color: Theme.line

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 11
                                    anchors.rightMargin: 10
                                    anchors.topMargin: 5
                                    anchors.bottomMargin: 5
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTranslate("WitchFinder", "区域 X/Z  ") + backend.regionMinX + "…" + backend.regionMaxX
                                        color: Theme.ink
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: page.fmtInt(backend.regionCount) + qsTranslate("WitchFinder", " 个区域 · 约 ±262,144 方块（边长 524,288 格）")
                                        color: Theme.muted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: [qsTranslate("WitchFinder", "附近"), qsTranslate("WitchFinder", "局部"),
                                            qsTranslate("WitchFinder", "全局"), qsTranslate("WitchFinder", "世界")]
                                    delegate: Rectangle {
                                        Layout.fillWidth: true
                                        height: 26
                                        radius: 7
                                        color: index === 2 ? Theme.brand50 : (presetMouse.containsMouse ? Theme.surfaceHover : Theme.surface2)
                                        border.width: 1
                                        border.color: index === 2 ? Theme.alpha(Theme.brand500, 0.45) : Theme.line

                                        Text {
                                            anchors.centerIn: parent
                                            text: modelData
                                            color: index === 2 ? Theme.brandText : Theme.muted
                                            font.family: Theme.fontFamily
                                            font.pixelSize: 10
                                            font.weight: index === 2 ? Font.DemiBold : Font.Normal
                                        }
                                        MouseArea {
                                            id: presetMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: page.presetClick()
                                        }
                                        ToolTip.visible: presetMouse.containsMouse
                                        ToolTip.text: qsTranslate("WitchFinder", "v0.2 范围固定为全局（区域 −512…511）；预设切换规划中")
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                height: 38
                                radius: 9
                                color: Theme.surface2
                                border.width: 1
                                border.color: Theme.line

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 11
                                    anchors.rightMargin: 11
                                    spacing: 6

                                    Repeater {
                                        model: [
                                            { k: qsTranslate("WitchFinder", "中心 X"), v: "0" },
                                            { k: qsTranslate("WitchFinder", "中心 Z"), v: "0" },
                                            { k: qsTranslate("WitchFinder", "最多找几个"), v: qsTranslate("WitchFinder", "全部") }
                                        ]
                                        delegate: ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 0
                                            Text {
                                                text: modelData.k
                                                color: Theme.muted
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 8
                                            }
                                            Text {
                                                text: modelData.v
                                                color: Theme.ink2
                                                font.family: modelData.v === "0" ? Theme.monoFamily : Theme.fontFamily
                                                font.pixelSize: 11
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                AppButton {
                                    text: qsTranslate("WitchFinder", "耗时预测")
                                    iconName: "info"
                                    small: true
                                    ghost: true
                                    onClicked: page.rangeNoteOpen = !page.rangeNoteOpen
                                    ToolTip.visible: hovered
                                    ToolTip.text: qsTranslate("WitchFinder", "查看耗时预测的占位说明")
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    text: qsTranslate("WitchFinder", "固定范围 · 只读")
                                    color: Theme.faint
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                visible: page.rangeNoteOpen
                                Layout.preferredHeight: noteRow.implicitHeight + 18
                                radius: 9
                                color: Theme.amberSoft
                                border.width: 1
                                border.color: Theme.alpha(Theme.amber, 0.32)

                                RowLayout {
                                    id: noteRow
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    anchors.topMargin: 8
                                    anchors.bottomMargin: 8
                                    spacing: 7

                                    AppIcon { name: "info"; iconSize: 13; tone: "auto"; Layout.alignment: Qt.AlignTop; Layout.topMargin: 1 }
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTranslate("WitchFinder", "耗时预测 · 规划中：实际耗时取决于 CPU 与命中密度；v0.2 暂不提供预估，请以搜索中的进度与用时为准。")
                                        color: Theme.ink2
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                        wrapMode: Text.Wrap
                                        lineHeight: 1.4
                                    }
                                    AppButton {
                                        iconName: "close"
                                        small: true
                                        ghost: true
                                        onClicked: page.rangeNoteOpen = false
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: qsTranslate("WitchFinder", "v0.2 固定为以原点为中心；自定义矩形与范围预设将在后续版本开放。")
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                wrapMode: Text.Wrap
                                lineHeight: 1.3
                            }
                        }
                    }
                }

                // ---------- 操作区（固定在左栏底部） ----------
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        Layout.fillWidth: true
                        visible: backend.errorKind.length > 0
                        Layout.preferredHeight: errorRow.implicitHeight + 16
                        radius: 9
                        color: Theme.dangerSoft
                        border.width: 1
                        border.color: Theme.alpha(Theme.danger, 0.38)

                        RowLayout {
                            id: errorRow
                            anchors.fill: parent
                            anchors.leftMargin: 9
                            anchors.rightMargin: 5
                            anchors.topMargin: 8
                            anchors.bottomMargin: 8
                            spacing: 6

                            AppIcon { name: "warning"; iconSize: 14; tone: "auto"; Layout.alignment: Qt.AlignTop; Layout.topMargin: 1 }
                            Text {
                                Layout.fillWidth: true
                                text: page.errorText()
                                color: Theme.danger
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                wrapMode: Text.Wrap
                                lineHeight: 1.35
                            }
                            AppButton {
                                iconName: "close"
                                small: true
                                ghost: true
                                onClicked: backend.clearError()
                                ToolTip.visible: hovered
                                ToolTip.text: qsTranslate("WitchFinder", "关闭错误提示")
                            }
                        }
                    }

                    // running: progress-filled button + cancel
                    Rectangle {
                        visible: backend.running
                        Layout.fillWidth: true
                        Layout.preferredHeight: 44
                        radius: 10
                        clip: true
                        color: Theme.brand800
                        border.width: 1
                        border.color: Theme.brand700

                        Rectangle {
                            height: parent.height
                            width: parent.width * Math.max(0, Math.min(1, backend.progress))
                            radius: 10
                            gradient: Gradient {
                                GradientStop { position: 0.0; color: backend.cancelling ? "#7C5A28" : Theme.brand700 }
                                GradientStop { position: 1.0; color: backend.cancelling ? "#B88B44" : Theme.brand500 }
                            }
                            Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        }
                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 7
                            AppIcon {
                                name: backend.cancelling ? "refresh" : "search"
                                iconSize: 14
                                tone: "white"
                                RotationAnimator on rotation {
                                    from: 0
                                    to: 360
                                    duration: 900
                                    loops: Animation.Infinite
                                    running: backend.running
                                }
                            }
                            Text {
                                text: page.runningLabel()
                                color: "#FFFFFF"
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                        }
                    }

                    AppButton {
                        visible: backend.running
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36
                        text: backend.cancelling ? qsTranslate("WitchFinder", "正在取消…") : qsTranslate("WitchFinder", "取消")
                        iconName: "stop"
                        danger: true
                        enabled: !backend.cancelling
                        onClicked: backend.cancel()
                    }

                    AppButton {
                        visible: !backend.running
                        Layout.fillWidth: true
                        Layout.preferredHeight: 42
                        text: qsTranslate("WitchFinder", "开始搜索")
                        iconName: "play"
                        primary: true
                        enabled: backend.canStart
                        onClicked: backend.start()
                    }

                    Text {
                        Layout.fillWidth: true
                        text: page.actionHint()
                        color: page.actionHintColor()
                        font.family: Theme.fontFamily
                        font.pixelSize: 9
                        wrapMode: Text.Wrap
                        lineHeight: 1.3
                    }
                }
            }

            // ============================ RIGHT COLUMN ========================
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.minimumWidth: 0
                spacing: 10

                // ---------- map card ----------
                Rectangle {
                    id: mapCard
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(238, Math.min(382, page.height * 0.48))
                    Layout.minimumHeight: 220
                    color: Theme.surface
                    radius: Theme.radius
                    border.width: 1
                    border.color: Theme.line

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 8
                            Layout.topMargin: 8
                            Layout.bottomMargin: 7
                            spacing: 7

                            Text {
                                text: qsTranslate("WitchFinder", "地图")
                                color: Theme.ink
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            StatusPill {
                                text: backend.platform === 0 ? ("Java · " + backend.version)
                                                             : qsTranslate("WitchFinder", "基岩版 · 预览")
                                tone: "brand"
                            }
                            Item { Layout.fillWidth: true }

                            RowLayout {
                                visible: mapCard.width >= 480
                                spacing: 4
                                Rectangle { width: 6; height: 6; radius: 3; color: Theme.amberBright; Layout.alignment: Qt.AlignVCenter }
                                Text {
                                    text: qsTranslate("WitchFinder", "命中小屋")
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                }
                            }
                            RowLayout {
                                visible: mapCard.width >= 480
                                spacing: 4
                                Rectangle {
                                    width: 10
                                    height: 9
                                    radius: 2
                                    color: "transparent"
                                    border.width: 1.4
                                    border.color: Theme.brand500
                                    Layout.alignment: Qt.AlignVCenter
                                }
                                Text {
                                    text: qsTranslate("WitchFinder", "搜索范围")
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                }
                            }
                            AppButton {
                                text: qsTranslate("WitchFinder", "适配")
                                iconName: "fit"
                                small: true
                                ghost: true
                                onClicked: mapPanel.resetView()
                                ToolTip.visible: hovered
                                ToolTip.text: qsTranslate("WitchFinder", "重置缩放，显示完整搜索范围")
                            }
                        }

                        MapPanel {
                            id: mapPanel
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.leftMargin: 12
                            Layout.rightMargin: 12
                            Layout.bottomMargin: 12
                            Layout.topMargin: 0

                            hits: page.activeHits
                            selectedIndex: page.selectedIndex
                            seed: backend.seed.trim()
                            platform: backend.platform
                            mode: backend.mode
                            regionMinX: backend.regionMinX
                            regionMaxX: backend.regionMaxX
                            regionMinZ: backend.regionMinZ
                            regionMaxZ: backend.regionMaxZ
                            blockExtent: backend.blockExtent
                            regionCount: backend.regionCount
                            running: backend.running
                            cancelling: backend.cancelling
                            progress: backend.progress
                            emptyHintText: page.mapEmptyHint()

                            onHitClicked: function(index) { page.selectFromMap(index) }
                        }
                    }
                }

                // ---------- results card ----------
                Rectangle {
                    id: resultsCard
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumHeight: 170
                    color: Theme.surface
                    radius: Theme.radius
                    border.width: 1
                    border.color: Theme.line

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        // header
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 14
                            Layout.rightMargin: 12
                            Layout.topMargin: 9
                            Layout.bottomMargin: 7
                            spacing: 7

                            Text {
                                text: qsTranslate("WitchFinder", "结果")
                                color: Theme.ink
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                font.weight: Font.DemiBold
                            }
                            StatusPill {
                                text: (backend.running ? backend.liveHits : page.hitCount) + qsTranslate("WitchFinder", " 个")
                                tone: page.hitCount > 0 ? "brand" : "muted"
                            }
                            Text {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                horizontalAlignment: Text.AlignRight
                                text: page.resultsHint()
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }
                        }

                        // cancelled / failed notice
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.leftMargin: 12
                            Layout.rightMargin: 12
                            Layout.bottomMargin: 6
                            visible: backend.mode === 0 && backend.platform === 0
                                     && (backend.phase === "cancelled" || backend.phase === "failed")
                            height: 28
                            radius: 8
                            color: page.noticeBg()
                            border.width: 1
                            border.color: page.noticeBorder()

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 9
                                anchors.rightMargin: 9
                                spacing: 6
                                AppIcon {
                                    name: backend.phase === "failed" ? "warning" : "info"
                                    iconSize: 12
                                    tone: "auto"
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: page.noticeText()
                                    color: page.noticeFg()
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        // column header
                        RowLayout {
                            visible: page.hitCount > 0
                            Layout.fillWidth: true
                            Layout.leftMargin: 16
                            Layout.rightMargin: 14
                            Layout.topMargin: 1
                            Layout.bottomMargin: 4
                            spacing: 8

                            Text {
                                Layout.preferredWidth: page.colRank
                                text: qsTranslate("WitchFinder", "排名")
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                            }
                            Text {
                                Layout.fillWidth: true
                                text: qsTranslate("WitchFinder", "小屋估算坐标 (X / 估算 Y / Z)")
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.preferredWidth: page.colDist
                                text: qsTranslate("WitchFinder", "距离")
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                horizontalAlignment: Text.AlignRight
                            }
                            Text {
                                visible: !page.compactCols
                                Layout.preferredWidth: 48
                                text: qsTranslate("WitchFinder", "验证")
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                horizontalAlignment: Text.AlignHCenter
                            }
                            Text {
                                visible: !page.compactCols
                                Layout.preferredWidth: 44
                                text: qsTranslate("WitchFinder", "农场")
                                color: Theme.muted
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                horizontalAlignment: Text.AlignHCenter
                            }
                            Text {
                                Layout.preferredWidth: page.colTp
                                text: "/tp"
                                color: Theme.muted
                                font.family: Theme.monoFamily
                                font.pixelSize: 9
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }

                        Rectangle {
                            visible: page.hitCount > 0
                            Layout.fillWidth: true
                            Layout.leftMargin: 10
                            Layout.rightMargin: 10
                            height: 1
                            color: Theme.line
                            opacity: 0.8
                        }

                        // rows
                        ListView {
                            id: resultList
                            visible: page.hitCount > 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.leftMargin: 6
                            Layout.rightMargin: 6
                            Layout.topMargin: 3
                            Layout.bottomMargin: 3
                            clip: true
                            spacing: 1
                            model: page.activeHits
                            boundsBehavior: Flickable.StopAtBounds
                            ScrollBar.vertical: AppScrollBar { policy: ScrollBar.AsNeeded }

                            delegate: Rectangle {
                                id: hitRow
                                width: ListView.view ? ListView.view.width : 0
                                height: 40
                                radius: 8
                                color: index === page.selectedIndex ? Theme.brand50
                                                                    : (rowMouse.containsMouse ? Theme.surface2 : "transparent")
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                                Rectangle {
                                    visible: index === page.selectedIndex
                                    anchors.left: parent.left
                                    anchors.leftMargin: 1
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 3
                                    height: 22
                                    radius: 2
                                    color: Theme.brand600
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 8
                                    spacing: 8

                                    Text {
                                        Layout.preferredWidth: page.colRank - 10
                                        text: "#" + modelData.rank
                                        color: index === page.selectedIndex ? Theme.brandText : Theme.muted
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 10
                                        font.weight: index === page.selectedIndex ? Font.DemiBold : Font.Normal
                                    }

                                    // X / 估算 Y / Z
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 5

                                        Text {
                                            text: "X"
                                            color: Theme.faint
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 9
                                        }
                                        Text {
                                            text: page.fmtInt(modelData.x)
                                            color: Theme.ink
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                        }
                                        Rectangle {
                                            width: 48
                                            height: 22
                                            radius: 6
                                            color: Theme.amberSoft
                                            border.width: 1
                                            border.color: Theme.alpha(Theme.amber, 0.36)
                                            Text {
                                                anchors.centerIn: parent
                                                text: "Y " + modelData.approxY
                                                color: Theme.amber
                                                font.family: Theme.monoFamily
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                            }
                                        }
                                        Text {
                                            text: "Z"
                                            color: Theme.faint
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 9
                                        }
                                        Text {
                                            text: page.fmtInt(modelData.z)
                                            color: Theme.ink
                                            font.family: Theme.monoFamily
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                    }

                                    Text {
                                        Layout.preferredWidth: page.colDist - 8
                                        text: page.fmtInt(modelData.distance) + qsTranslate("WitchFinder", " 格")
                                        color: Theme.ink2
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 10
                                        horizontalAlignment: Text.AlignRight
                                    }

                                    Item {
                                        visible: !page.compactCols
                                        Layout.preferredWidth: 48
                                        Layout.preferredHeight: 22
                                        StatusPill {
                                            anchors.centerIn: parent
                                            text: qsTranslate("WitchFinder", "估算")
                                            tone: "amber"
                                        }
                                    }
                                    Text {
                                        visible: !page.compactCols
                                        Layout.preferredWidth: 44
                                        text: "—"
                                        color: Theme.faint
                                        font.family: Theme.monoFamily
                                        font.pixelSize: 11
                                        horizontalAlignment: Text.AlignHCenter
                                    }

                                    // copy /tp chip
                                    Item {
                                        Layout.preferredWidth: page.colTp
                                        Layout.preferredHeight: 24

                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: page.compactCols ? 46 : 58
                                            height: 24
                                            radius: 6
                                            color: copyMouse.containsMouse ? Theme.brand100 : Theme.surface2
                                            border.width: 1
                                            border.color: copyMouse.containsMouse ? Theme.alpha(Theme.brand500, 0.5) : Theme.line
                                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                                            RowLayout {
                                                anchors.centerIn: parent
                                                spacing: 3
                                                AppIcon { name: "copy"; iconSize: 10; tone: "auto"; opacity: 0.8 }
                                                Text {
                                                    text: page.compactCols ? qsTranslate("WitchFinder", "复制")
                                                                           : qsTranslate("WitchFinder", "复制 /tp")
                                                    color: copyMouse.containsMouse ? Theme.brandText : Theme.ink2
                                                    font.family: Theme.fontFamily
                                                    font.pixelSize: 9
                                                    font.weight: Font.DemiBold
                                                }
                                            }
                                            MouseArea {
                                                id: copyMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    page.selectedIndex = index
                                                    page.copyHit(modelData)
                                                }
                                            }
                                            ToolTip.visible: copyMouse.containsMouse
                                            ToolTip.text: page.tpOf(modelData) + qsTranslate("WitchFinder", " · 点击复制")
                                        }
                                    }
                                }

                                MouseArea {
                                    id: rowMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    z: -1
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.activateHit(index)
                                }

                                Rectangle {
                                    visible: index < page.hitCount - 1
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    height: 1
                                    color: Theme.line
                                    opacity: 0.55
                                }
                            }
                        }

                        // empty state
                        Item {
                            visible: page.hitCount === 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Column {
                                anchors.centerIn: parent
                                width: Math.min(parent.width - 44, 430)
                                spacing: 7

                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 54
                                    height: 54
                                    radius: 17
                                    color: Theme.alpha(page.emptyAccent(), 0.10)
                                    border.width: 1
                                    border.color: Theme.alpha(page.emptyAccent(), 0.30)

                                    AppIcon {
                                        anchors.centerIn: parent
                                        name: page.emptyIconName()
                                        iconSize: 24
                                        tone: "auto"
                                        RotationAnimator on rotation {
                                            from: 0
                                            to: 360
                                            duration: 1000
                                            loops: Animation.Infinite
                                            running: backend.running
                                        }
                                    }
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    text: page.emptyTitle()
                                    color: Theme.ink2
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 13
                                    font.weight: Font.DemiBold
                                    wrapMode: Text.Wrap
                                }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    text: page.emptySub()
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    wrapMode: Text.Wrap
                                    lineHeight: 1.4
                                }
                                Rectangle {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    visible: backend.phase === "idle" && backend.mode === 0 && backend.platform === 0
                                    height: 22
                                    width: idleChip.implicitWidth + 18
                                    radius: 11
                                    color: Theme.surface2
                                    border.width: 1
                                    border.color: Theme.line
                                    Text {
                                        id: idleChip
                                        anchors.centerIn: parent
                                        text: qsTranslate("WitchFinder", "范围固定 · 区域 −512…511 · 估算 Y ≤ −40")
                                        color: Theme.muted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 9
                                    }
                                }
                            }
                        }

                        // selected candidate detail strip
                        Rectangle {
                            visible: page.hitCount > 0 && resultsCard.height >= 230
                            Layout.fillWidth: true
                            Layout.leftMargin: 8
                            Layout.rightMargin: 8
                            Layout.topMargin: 3
                            Layout.bottomMargin: 8
                            height: 40
                            radius: 9
                            color: Theme.surface2
                            border.width: 1
                            border.color: Theme.line

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 7
                                spacing: 7

                                AppIcon { name: "target"; iconSize: 13; tone: "auto"; opacity: 0.8; Layout.alignment: Qt.AlignVCenter }
                                Text {
                                    Layout.fillWidth: true
                                    text: page.selectedHit() !== null
                                          ? qsTranslate("WitchFinder", "已选 #") + page.selectedHit().rank
                                            + qsTranslate("WitchFinder", " · 估算 Y ") + page.selectedHit().approxY
                                            + qsTranslate("WitchFinder", " · 群系：沼泽（群系门通过） · 真实生成：未验证（规划中） · 农场评分：未接入")
                                          : qsTranslate("WitchFinder", "选择一行以查看候选详情与验证入口")
                                    color: Theme.ink2
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    elide: Text.ElideRight
                                }
                                AppButton {
                                    text: qsTranslate("WitchFinder", "验证候选")
                                    iconName: "target"
                                    small: true
                                    onClicked: page.openValidate()
                                    ToolTip.visible: hovered
                                    ToolTip.text: qsTranslate("WitchFinder", "打开候选验证（规划中）")
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // =============================== overlays ================================
    MoreOptionsOverlay {
        id: moreOptionsOverlay
        parent: Overlay.overlay
        anchors.fill: parent
    }
    LowYConditionOverlay {
        id: lowYOverlay
        parent: Overlay.overlay
        anchors.fill: parent
    }
    ValidateCandidateOverlay {
        id: validateOverlay
        parent: Overlay.overlay
        anchors.fill: parent
    }
    ChatToast {
        id: toast
        parent: Overlay.overlay
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 56
        width: 340
    }
}
