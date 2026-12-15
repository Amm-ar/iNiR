pragma ComponentBehavior: Bound

import QtQuick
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
            return root.notices.map(entry => ({ entry: entry, head: false, more: 0, key: "", ids: [] }))
        const groups = new Map()
        for (const entry of root.notices) {
            const key = root.groupKey(entry)
            if (groups.has(key)) groups.get(key).push(entry)
            else groups.set(key, [entry])
        }
        const rows = []
        groups.forEach((entries, key) => {
            const ids = entries.map(entry => entry.notificationId), open = root.unfolded[key] === true
            if (entries.length > 1 && open) rows.push({ entry: entries[0], head: true, more: 0, key: key, ids: ids })
            for (const entry of entries.length > 1 && !open ? entries.slice(0, 1) : entries)
                rows.push({ entry: entry, head: false, more: open ? 0 : entries.length - 1, key: key, ids: ids })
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
        for (const id of Array.from(ids)) Notifications.discardNotification(id)
    }
    readonly property real idealWidth: NihilStyle.s(348)
    readonly property real idealHeight: Math.min(NihilStyle.s(640), stream.topPad + stack.implicitHeight + root.side)

    Component.onCompleted: Notifications.ensureInitialized()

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
                    onClicked: Notifications.discardAllNotifications()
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
                // Delete draws the list anew: the keys stay at the same place in it.
                property int held: -1
                model: root.rows.slice(0, 60)
                onModelChanged: if (notes.held >= 0) Qt.callLater(() => {
                    root.go(Math.min(notes.held, notes.count - 1))
                    notes.held = -1
                })
                delegate: Loader {
                    id: slot
                    required property var modelData
                    required property int index
                    width: stack.width
                    sourceComponent: slot.modelData.head ? groupHead : noticeCard
                    Keys.onDeletePressed: { notes.held = slot.index; slot.item.drop() }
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
