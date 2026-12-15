pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.nihil.style
import qs.modules.nihil.state

// The day, on the slab pulled from under the clock: the month and what comes next, then what arrived, newest first. A
// panel of its own stacks them; the dashboard sets them side by side.
Item {
    id: root

    property var screen: null
    property bool open: false
    property bool slim: false

    readonly property bool narrow: root.slim || root.width < NihilStyle.s(600)
    readonly property real side: NihilStyle.s(16)
    readonly property var notices: [...Notifications.list].sort((a, b) => b.time - a.time)
    // The rows of the list: an app with several is one folded card, or its head and each of them once unfolded.
    property var unfolded: ({})
    readonly property var rows: {
        if (!(Config.options?.notifications?.groupByApp ?? true))
            return root.notices.map(entry => ({ id: "n" + entry.notificationId, entry: entry, head: false, more: 0, key: "", ids: [] }))
        const groups = new Map()
        for (const entry of root.notices) {
            const key = root.groupKey(entry)
            if (groups.has(key)) groups.get(key).push(entry)
            else groups.set(key, [entry])
        }
        const rows = []
        groups.forEach((entries, key) => {
            const ids = entries.map(entry => entry.notificationId), open = root.unfolded[key] === true
            if (entries.length > 1 && open) rows.push({ id: "g" + key, entry: entries[0], head: true, more: 0, key: key, ids: ids })
            for (const entry of entries.length > 1 && !open ? entries.slice(0, 1) : entries)
                rows.push({ id: "n" + entry.notificationId, entry: entry, head: false, more: open ? 0 : entries.length - 1, key: key, ids: ids })
        })
        return rows
    }
    // KDE Connect passes on the phone's notifications under its own name, titled with the phone's app.
    function fromPhone(entry: var): bool { return Notifications.appKey(entry).includes("kdeconnect") || entry.appName === "KDE Connect" }
    function groupKey(entry: var): string { return root.fromPhone(entry) ? "phone:" + entry.summary : Notifications.appKey(entry) }
    function groupName(entry: var): string { return root.fromPhone(entry) ? entry.summary : entry.appName }
    function fold(key: string, folded: bool): void {
        root.unfolded = Object.assign({}, root.unfolded, { [key]: !folded })
    }
    function dropAll(ids: var): void {
        Notifications.discardNotifications(Array.from(ids))
    }
    // Every card in sight slides off, one a moment after the other, then the list is cleared.
    function sweep(): void {
        if (clearing.running) return
        const cards = []
        for (let i = 0; i < notes.count; i++) {
            const card = notes.itemAt(i), y = card?.mapToItem(stream, 0, 0).y ?? -1
            if (card && y + card.height > 0 && y < stream.height) cards.push(card)
        }
        clearing.cards = cards
        clearing.ids = root.notices.map(entry => entry.notificationId)
        clearing.next = 0
        clearing.start()
    }
    Timer {
        id: clearing
        property var cards: []
        property var ids: []
        property int next: 0
        interval: clearing.next < clearing.cards.length ? Math.round(NihilStyle.durationShort / 3) : NihilStyle.durationMedium
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (clearing.next < clearing.cards.length) { clearing.cards[clearing.next++]?.item?.leave(true); return }
            clearing.stop()
            clearing.cards = []
            // One that arrived meanwhile was not asked to go.
            if (root.notices.every(entry => clearing.ids.includes(entry.notificationId))) Notifications.discardAllNotifications()
            else Notifications.discardNotifications(clearing.ids)
        }
    }
    readonly property real idealWidth: NihilStyle.s(348)
    readonly property real idealHeight: Math.min(NihilStyle.s(640), stream.topPad + stack.implicitHeight + root.side)

    Component.onCompleted: Notifications.ensureInitialized()
    property bool settled: false
    onOpenChanged: { root.settled = false; if (root.open) calm.restart() }
    Timer { id: calm; running: root.open; interval: 600; onTriggered: root.settled = true }

    function go(at: int): void {
        if (at < 0) return calendar.forceActiveFocus()
        notes.itemAt(Math.min(at, notes.count - 1))?.item?.forceActiveFocus()
    }

    TodayCalendar {
        id: calendar
        x: root.side
        y: root.narrow ? root.side - stream.contentY : root.side
        width: root.narrow ? root.width - root.side * 2 : Math.round(NihilStyle.clamp(root.width * 0.42, NihilStyle.s(280), NihilStyle.s(340)))
        height: implicitHeight
        cell: root.narrow ? NihilStyle.s(34) : NihilStyle.s(40)
        live: root.open
    }

    NScroller {
        id: stream
        x: root.narrow ? 0 : calendar.x + calendar.width + NihilStyle.s(10)
        width: root.width - x
        height: root.height
        sidePad: root.side
        topPad: root.narrow ? root.side + calendar.height + NihilStyle.s(18) : root.side
        bottomPad: root.side

        Column {
            id: stack
            width: parent.width
            spacing: NihilStyle.s(6)
            // The rest glide into the gap a card leaves; one that arrives while the list is open fades in.
            move: Transition {
                NumberAnimation { properties: "y"; duration: NihilStyle.durationMedium; easing.type: Easing.OutCubic }
                NumberAnimation { property: "opacity"; to: 1; duration: NihilStyle.durationShort }
            }
            add: Transition {
                enabled: root.settled
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: NihilStyle.durationMedium }
            }

            NHead {
                id: head
                width: parent.width
                title: Translation.tr("Notifications")
                note: root.notices.length > 0 ? String(root.notices.length) : ""
                NButton {
                    width: NihilStyle.s(30)
                    height: width
                    tone: "transparent"
                    icon: Notifications.silent ? "notifications_paused" : "bell"
                    iconSize: NihilStyle.s(16)
                    highlighted: Notifications.silent
                    Accessible.name: Translation.tr("Do not disturb")
                    onClicked: Notifications.toggleSilent()
                }
                NButton {
                    visible: root.notices.length > 0
                    width: NihilStyle.s(30)
                    height: width
                    tone: "transparent"
                    icon: "delete_sweep"
                    iconSize: NihilStyle.s(16)
                    Accessible.name: Translation.tr("Clear all")
                    onClicked: root.sweep()
                }
            }

            Item {
                width: parent.width
                height: Math.max(emptyState.implicitHeight + NihilStyle.s(8), root.narrow ? NihilStyle.s(88)
                    : stream.height - stream.topPad - stream.bottomPad - head.height - stack.spacing)
                visible: root.notices.length === 0
                NEmpty {
                    id: emptyState
                    compact: true
                    anchors.centerIn: parent
                    width: parent.width
                    icon: Notifications.silent ? "notifications_paused" : "notifications"
                    title: Translation.tr("All caught up")
                    note: Notifications.silent ? Translation.tr("Do not disturb is on") : Translation.tr("New notifications land here")
                }
            }

            Repeater {
                id: notes
                // Delete takes the card that holds the keys: they stay at the same place in the list.
                property int held: -1
                // By id: a card that stays is the same one, so a swipe on it goes on while another leaves.
                model: ScriptModel { values: root.rows.slice(0, 60); objectProp: "id" }
                onCountChanged: if (notes.held >= 0) Qt.callLater(() => {
                    root.go(Math.min(notes.held, notes.count - 1))
                    notes.held = -1
                })
                delegate: Loader {
                    id: slot
                    required property var modelData
                    required property int index
                    width: stack.width
                    sourceComponent: slot.modelData.head ? groupHead : noticeCard
                    Keys.onDeletePressed: { notes.held = slot.index; slot.item.leave(false) }
                    Keys.onUpPressed: root.go(slot.index - 1)
                    Keys.onDownPressed: root.go(slot.index + 1)
                    Component {
                        id: noticeCard
                        TodayNotice {
                            entry: slot.modelData.entry
                            more: slot.modelData.more
                            groupName: root.groupName(slot.modelData.entry)
                            onUnfolded: root.fold(slot.modelData.key, false)
                            onDropped: root.dropAll(slot.modelData.ids)
                        }
                    }
                    Component {
                        id: groupHead
                        TodayGroup {
                            entry: slot.modelData.entry
                            count: slot.modelData.ids.length
                            groupName: root.groupName(slot.modelData.entry)
                            onFolded: root.fold(slot.modelData.key, true)
                            onDropped: root.dropAll(slot.modelData.ids)
                        }
                    }
                }
            }
        }
    }
}
