pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.iris.style

// All of Bluetooth in the Control Center and the Bluetooth card: the devices kept, the ones nearby to pair, what a
// pairing asks, and being seen by others.
ColumnLayout {
    id: root

    readonly property real d: IrisStyle.density
    // Its rows' corner: the plate it lies in sets it, so the rows stay concentric with that plate.
    property real rowRadius: IrisStyle.radiusTile
    readonly property var adapter: BluetoothPairing.adapter
    property string opened: ""
    spacing: 2 * root.d

    readonly property bool watching: root.visible
    onWatchingChanged: BluetoothPairing.watchers += root.watching ? 1 : -1
    Component.onDestruction: if (root.watching) BluetoothPairing.watchers--

    function stateOf(device: var): string {
        const path = device.dbusPath
        if (BluetoothPairing.working === path)
            return BluetoothPairing.verb === "pair" ? Translation.tr("Pairing…") : BluetoothPairing.verb === "connect" ? Translation.tr("Connecting…")
                : BluetoothPairing.verb === "disconnect" ? Translation.tr("Disconnecting…") : Translation.tr("Working…")
        if (BluetoothPairing.failed === path) return BluetoothPairing.error
        if (!device.connected) return ""
        return device.batteryAvailable ? Translation.tr("Connected · %1%").arg(Math.round(device.battery * 100)) : Translation.tr("Connected")
    }

    component Heading: IrisText {
        Layout.fillWidth: true
        Layout.leftMargin: 10 * root.d
        Layout.rightMargin: 10 * root.d
        Layout.topMargin: 6 * root.d
        Layout.bottomMargin: 2 * root.d
        role: IrisText.Meta
        wrapMode: Text.Wrap
    }

    IrisControlRow {
        plateRadius: root.rowRadius
        glyph: BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
        label: Translation.tr("Bluetooth")
        detail: !BluetoothStatus.available ? Translation.tr("No Bluetooth adapter") : !BluetoothStatus.enabled ? Translation.tr("Off")
            : BluetoothStatus.activeDeviceSummary(true) || Translation.tr("Nothing connected")
        on: BluetoothStatus.enabled
        available: BluetoothStatus.available
        onToggled: if (root.adapter) root.adapter.enabled = !root.adapter.enabled
    }

    IrisBluetoothAsk { rowRadius: root.rowRadius }

    Repeater {
        model: ScriptModel { values: BluetoothPairing.enabled ? BluetoothPairing.paired : [] }
        ColumnLayout {
            id: entry
            required property var modelData
            readonly property bool open: root.opened === entry.modelData.address
            function unfold(): void { root.opened = entry.open ? "" : entry.modelData.address }
            Layout.fillWidth: true
            spacing: 4 * root.d
            IrisNetworkRow {
                rowRadius: root.rowRadius
                glyph: BluetoothStatus.iconForDevice(entry.modelData)
                label: BluetoothPairing.nameOf(entry.modelData)
                detail: root.stateOf(entry.modelData)
                lit: entry.modelData.connected
                available: !BluetoothPairing.busy
                expandable: true
                open: entry.open
                // A tap connects; the one in use opens, so a stray touch never cuts the sound.
                onTapped: if (entry.modelData.connected) entry.unfold(); else BluetoothPairing.connect(entry.modelData)
                onExpanded: entry.unfold()
            }
            Loader {
                Layout.fillWidth: true
                visible: active
                active: entry.open
                sourceComponent: IrisBluetoothDevice { device: entry.modelData; rowRadius: root.rowRadius }
            }
        }
    }

    Heading {
        visible: BluetoothPairing.enabled
        text: BluetoothPairing.nearby.length > 0 ? Translation.tr("Nearby, tap to pair") + (BluetoothPairing.searching ? " · " + Translation.tr("searching…") : "")
            : BluetoothPairing.searching ? Translation.tr("Looking for devices…") : Translation.tr("No new devices found")
    }
    Repeater {
        model: ScriptModel { values: BluetoothPairing.enabled ? BluetoothPairing.nearby.slice(0, 10) : [] }
        IrisNetworkRow {
            id: found
            required property var modelData
            readonly property bool working: BluetoothPairing.working === modelData.dbusPath
            rowRadius: root.rowRadius
            glyph: BluetoothStatus.iconForDevice(modelData)
            label: BluetoothPairing.nameOf(modelData)
            detail: root.stateOf(modelData)
            mark: working ? "close" : "add"
            available: !BluetoothPairing.busy || working
            onTapped: if (found.working) BluetoothPairing.cancel(); else BluetoothPairing.pair(modelData)
        }
    }

    IrisControlRow {
        visible: BluetoothPairing.enabled
        plateRadius: root.rowRadius
        glyph: "visibility"
        label: Translation.tr("Visible to others")
        detail: root.adapter?.discoverable ? Translation.tr("As %1, for a few minutes").arg(root.adapter.name) : Translation.tr("To pair from a phone or computer")
        on: root.adapter?.discoverable ?? false
        onToggled: {
            if (!root.adapter.discoverable) root.adapter.pairable = true
            root.adapter.discoverable = !root.adapter.discoverable
        }
    }
}
