pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Messages, USSD codes, mobile data and the hotspot in one window, dressed by the style in use.
FloatingWindow {
    id: root

    title: Translation.tr("Mobile")
    // Closed from outside the window turns its own `visible` off, which would cut a plain binding.
    Binding { target: root; property: "visible"; value: MobileMessages.windowOpen }
    onClosed: MobileMessages.windowOpen = false
    implicitWidth: 900
    implicitHeight: 640
    minimumSize: Qt.size(380, 420)
    color: Appearance.colors.colLayer0Base

    readonly property var niriWindow: (NiriService.windows ?? []).find(w => w.title === root.title && w.pid === Quickshell.processId) ?? null
    function focusIt(): void { if (root.niriWindow) NiriService.focusWindow(root.niriWindow.id) }
    // Opened from a key or the tray it carries no activation token, so niri maps it without focus.
    property bool met: false
    onNiriWindowChanged: if (root.niriWindow && !root.met) { root.met = true; root.focusIt() }
    onVisibleChanged: if (!root.visible) root.met = false
    Binding { target: MobileMessages; property: "windowFocused"; value: root.visible && (root.niriWindow?.is_focused ?? false) }
    Connections { target: MobileMessages; function onRaise(): void { root.focusIt() } }
    // The readings on the data page follow closely while the window is there.
    onBackingWindowVisibleChanged: MobileData.watchers += root.backingWindowVisible ? 1 : -1
    Component.onDestruction: if (root.backingWindowVisible) MobileData.watchers--

    Item {
        id: head
        x: 16
        y: 12
        width: parent.width - 32
        height: 40
        Row {
            spacing: 6
            Repeater {
                model: [{ page: "messages", glyph: "chat", label: Translation.tr("Messages") },
                    { page: "codes", glyph: "dialpad", label: Translation.tr("Codes") },
                    { page: "data", glyph: "signal_cellular_alt", label: Translation.tr("Mobile data") },
                    { page: "hotspot", glyph: "wifi_tethering", label: Translation.tr("Hotspot") }]
                    .filter(entry => entry.page === "hotspot" || MobileMessages.available)
                MobileButton {
                    required property var modelData
                    glyph: modelData.glyph
                    label: root.width < 600 && !toggled ? "" : modelData.label
                    toggled: MobileMessages.page === modelData.page
                    onClicked: MobileMessages.page = modelData.page
                }
            }
        }
        StyledText {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.width >= 760 && MobileMessages.available
            text: MobileData.connected ? `${MobileData.carrier} · ${MobileData.technology}` : MobileData.statusText
            color: Appearance.colors.colSubtext
        }
    }

    Item {
        x: 16
        y: head.y + head.height + 12
        width: parent.width - 32
        height: parent.height - y - 16
        MobileMessagesPage { anchors.fill: parent; visible: MobileMessages.page === "messages" }
        MobileCodesPage { anchors.fill: parent; visible: MobileMessages.page === "codes" }
        MobileDataPage { anchors.fill: parent; visible: MobileMessages.page === "data" }
        MobileHotspotPage { anchors.fill: parent; visible: MobileMessages.page === "hotspot" }
    }
}
