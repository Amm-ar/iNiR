pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Every window of every workspace at once, as large as fits, a block for each workspace. A tap goes to the window, the
// cross or Delete closes it; the arrows, Enter and Escape work too.
PanelWindow {
    id: root

    readonly property bool open: GlobalStates.allWindowsOpen
    property real shown: 0
    Behavior on shown { NumberAnimation { id: fade; duration: Appearance.calcEffectiveDuration(220); easing.type: Easing.OutCubic } }
    onOpenChanged: root.shown = root.open ? 1 : 0
    onShownChanged: if (!root.open && root.shown === 0) GlobalStates.allWindowsLoaded = false

    screen: Quickshell.screens.find(s => s.name === NiriService.currentOutput) ?? Quickshell.screens[0]
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:allWindows"
    WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    anchors { top: true; bottom: true; left: true; right: true }
    mask: Region { width: root.open ? root.width : 0; height: root.open ? root.height : 0 }

    // ─── What there is ───
    readonly property var groups: {
        const byWorkspace = {}
        for (const w of NiriService.windows ?? []) byWorkspace[w.workspace_id] = (byWorkspace[w.workspace_id] ?? []).concat([w])
        const several = Quickshell.screens.length > 1
        return Array.from(NiriService.allWorkspaces ?? []).filter(ws => byWorkspace[ws.id])
            .sort((a, b) => String(a.output).localeCompare(String(b.output)) || a.idx - b.idx)
            .map(ws => ({
                id: ws.id, focused: ws.is_focused === true,
                title: (MinimizedWindows.isStashWorkspace(ws.id) ? Translation.tr("Minimized") : ws.name || Translation.tr("Workspace %1").arg(ws.idx)) + (several ? ` · ${ws.output}` : ""),
                windows: byWorkspace[ws.id].slice().sort((a, b) => root.column(a) - root.column(b) || root.row(a) - root.row(b))
            }))
    }
    function column(w: var): real { return w.layout?.pos_in_scrolling_layout?.[0] ?? 999 }
    function row(w: var): real { return w.layout?.pos_in_scrolling_layout?.[1] ?? 0 }
    function aspect(w: var): real {
        const size = w.layout?.window_size ?? [16, 10]
        return Math.max(0.6, Math.min(2.2, size[0] / Math.max(1, size[1]) || 1.6))
    }

    // ─── Where it goes: blocks side by side, rows as tall as the screen allows ───
    readonly property real gap: 14
    readonly property real pad: 12
    readonly property real head: 30
    readonly property real label: 30
    readonly property real roomWidth: root.width - 80
    readonly property real roomHeight: root.height - 110
    function arrange(tall: real): var {
        const cards = [], blocks = [], lines = []
        let x = 0, y = 0, line = { from: 0, height: 0, width: 0 }
        for (const group of root.groups) {
            const most = root.roomWidth - root.pad * 2, inside = []
            let cx = 0, cy = 0, wide = 0
            for (const w of group.windows) {
                const width = Math.min(most, tall * root.aspect(w))
                if (cx > 0 && cx + width > most) { cx = 0; cy += tall + root.label + root.gap }
                inside.push({ window: w, x: cx, y: cy, width: width })
                cx += width + root.gap
                wide = Math.max(wide, cx - root.gap)
            }
            const width = Math.max(150, wide + root.pad * 2), height = root.head + cy + tall + root.label + root.pad
            if (x > 0 && x + width > root.roomWidth) {
                lines.push(line)
                y += line.height + root.gap
                x = 0
                line = { from: blocks.length, height: 0, width: 0 }
            }
            blocks.push({ id: group.id, title: group.title, focused: group.focused, x: x, y: y, width: width, height: height, line: lines.length })
            for (const card of inside)
                cards.push({ id: card.window.id, window: card.window, x: x + root.pad + card.x, y: y + root.head + card.y, width: card.width, height: tall, line: lines.length })
            x += width + root.gap
            line.width = x - root.gap
            line.height = Math.max(line.height, height)
        }
        lines.push(line)
        for (const item of blocks.concat(cards)) item.x += (root.roomWidth - lines[item.line].width) / 2
        return { cards: cards, blocks: blocks, height: y + line.height }
    }
    readonly property var plan: {
        let low = 110, high = Math.max(110, root.height * 0.5)
        if (root.arrange(low).height >= root.roomHeight) return root.arrange(low) // then it scrolls
        for (let i = 0; i < 12; i++) {
            const mid = (low + high) / 2
            if (root.arrange(mid).height <= root.roomHeight) low = mid
            else high = mid
        }
        return root.arrange(low)
    }

    // ─── Doing things ───
    property int currentId: -1
    readonly property int at: root.plan.cards.findIndex(c => c.id === root.currentId)
    function close(): void { GlobalStates.allWindowsOpen = false }
    function go(id: int): void {
        root.close()
        if (MinimizedWindows.isMinimized(id)) MinimizedWindows.restore(id)
        else NiriService.focusWindow(id)
    }
    function shut(id: int): void {
        if (id === root.currentId) root.currentId = (root.plan.cards[root.at + 1] ?? root.plan.cards[root.at - 1])?.id ?? -1
        NiriService.closeWindow(id)
        keys.forceActiveFocus() // the cross goes with its card and would take the keys along
    }
    // The nearest card that way.
    function step(dx: int, dy: int): void {
        const cards = root.plan.cards, from = cards[root.at]
        if (!from) { root.currentId = cards[0]?.id ?? -1; return }
        const middle = c => [c.x + c.width / 2, c.y + c.height / 2], [x, y] = middle(from)
        let best = null, least = Infinity
        for (const c of cards) {
            const [cx, cy] = middle(c), along = (cx - x) * dx + (cy - y) * dy, aside = Math.abs((cx - x) * dy) + Math.abs((cy - y) * dx)
            if (along > 1 && along + aside * 3 < least) { least = along + aside * 3; best = c }
        }
        if (best) {
            root.currentId = best.id
            if (best.y < view.contentY) view.contentY = Math.max(0, best.y - root.head)
            else if (best.y + best.height + root.label > view.contentY + view.height) view.contentY = best.y + best.height + root.label + root.pad - view.height
        }
    }
    Component.onCompleted: {
        root.currentId = NiriService.activeWindow?.id ?? -1
        if (NiriService.inOverview) NiriService.toggleOverview()
        WindowPreviewService.captureForTaskView()
        root.shown = root.open ? 1 : 0
        keys.forceActiveFocus()
    }

    Rectangle {
        anchors.fill: parent
        color: Appearance.m3colors.m3background
        opacity: root.shown * 0.86
    }
    Item {
        id: keys
        anchors.fill: parent
        opacity: root.shown
        scale: 0.94 + root.shown * 0.06
        focus: true
        Keys.onEscapePressed: root.close()
        Keys.onLeftPressed: root.step(-1, 0)
        Keys.onRightPressed: root.step(1, 0)
        Keys.onUpPressed: root.step(0, -1)
        Keys.onDownPressed: root.step(0, 1)
        Keys.onReturnPressed: if (root.at >= 0) root.go(root.currentId)
        Keys.onEnterPressed: if (root.at >= 0) root.go(root.currentId)
        Keys.onDeletePressed: if (root.at >= 0) root.shut(root.currentId)

        MouseArea { anchors.fill: parent; onClicked: root.close() }

        StyledText {
            anchors.centerIn: parent
            visible: root.groups.length === 0
            text: Translation.tr("No open windows")
            font.pixelSize: Appearance.font.pixelSize.huge
            color: Appearance.colors.colOnLayer0
        }
        Flickable {
            id: view
            x: 40
            y: 60
            width: root.roomWidth
            height: root.roomHeight
            contentHeight: root.plan.height
            topMargin: Math.max(0, (height - contentHeight) / 2)
            interactive: contentHeight > height
            clip: interactive

            Repeater {
                model: ScriptModel { values: root.plan.blocks; objectProp: "id" }
                Rectangle {
                    id: block
                    required property var modelData
                    x: modelData.x
                    y: modelData.y
                    width: modelData.width
                    height: modelData.height
                    radius: Appearance.rounding.large
                    color: Appearance.colors.colLayer1
                    border.width: modelData.focused ? 1 : 0
                    border.color: Appearance.colors.colPrimary
                    StyledText {
                        x: root.pad + 4
                        width: parent.width - x * 2
                        height: root.head
                        verticalAlignment: Text.AlignVCenter
                        text: block.modelData.title
                        elide: Text.ElideRight
                        color: block.modelData.focused ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                }
            }
            Repeater {
                model: ScriptModel { values: root.plan.cards; objectProp: "id" }
                Item {
                    id: card
                    required property var modelData
                    readonly property var win: card.modelData.window
                    readonly property bool current: root.currentId === card.modelData.id
                    property bool placed: false
                    Component.onCompleted: Qt.callLater(() => card.placed = true)
                    x: modelData.x
                    y: modelData.y
                    width: modelData.width
                    height: modelData.height + root.label
                    Behavior on x { enabled: card.placed; NumberAnimation { duration: Appearance.calcEffectiveDuration(220); easing.type: Easing.OutCubic } }
                    Behavior on y { enabled: card.placed; NumberAnimation { duration: Appearance.calcEffectiveDuration(220); easing.type: Easing.OutCubic } }
                    Accessible.role: Accessible.Button
                    Accessible.name: card.win.title || card.win.app_id || ""

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onPositionChanged: root.currentId = card.modelData.id
                        onClicked: event => {
                            if (event.button === Qt.MiddleButton) root.shut(card.modelData.id)
                            else root.go(card.modelData.id)
                        }
                    }

                    ClippingRectangle {
                        id: picture
                        width: parent.width
                        height: card.modelData.height
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colLayer2
                        SmartAppIcon {
                            anchors.centerIn: parent
                            visible: still.status !== Image.Ready && !stream.streaming
                            icon: card.win.app_id ?? ""
                            iconSize: Math.min(64, picture.height * 0.5)
                        }
                        Image {
                            id: still
                            anchors.fill: parent
                            visible: !stream.streaming
                            source: WindowPreviewService.getPreviewUrl(card.modelData.id)
                            sourceSize.width: 960
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            retainWhileLoading: true
                        }
                        // Each stream is a compositor session: with many windows the stills do.
                        LiveWindowCapture {
                            id: stream
                            anchors.fill: parent
                            windowId: card.modelData.id
                            active: root.open && root.plan.cards.length <= 12
                        }
                    }
                    Rectangle {
                        anchors.fill: picture
                        radius: picture.radius
                        color: "transparent"
                        border.width: card.current ? 3 : 0
                        border.color: Appearance.colors.colPrimary
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        height: root.label
                        spacing: 6
                        SmartAppIcon {
                            id: mark
                            anchors.verticalCenter: parent.verticalCenter
                            icon: card.win.app_id ?? ""
                            iconSize: 18
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, card.width - mark.width - 12)
                            text: card.win.title || card.win.app_id || ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            color: Appearance.colors.colOnLayer1
                        }
                    }
                    // Always there: a finger cannot hover.
                    RippleButton {
                        anchors.right: picture.right
                        anchors.top: picture.top
                        anchors.margins: 6
                        implicitWidth: 32
                        implicitHeight: 32
                        buttonRadius: 16
                        colBackground: Appearance.colors.colLayer1
                        Accessible.name: Translation.tr("Close")
                        onClicked: root.shut(card.modelData.id)
                        contentItem: MaterialSymbol {
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: "close"
                            iconSize: 18
                            color: Appearance.colors.colOnLayer1
                        }
                    }
                }
            }
        }
    }
}
