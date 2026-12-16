pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.iris.style

// Who is on the hotspot, each opening to its limits, and the two rules for everyone: pause, and ask about new ones.
ColumnLayout {
    id: root

    property real rowRadius: IrisStyle.radiusTile
    readonly property real d: IrisStyle.density
    property string opened: ""
    Layout.fillWidth: true
    spacing: 2 * root.d

    IrisControlRow {
        visible: Hotspot.managed
        plateRadius: root.rowRadius
        glyph: "pause"
        label: Translation.tr("Pause sharing")
        detail: Translation.tr("They stay joined, offline")
        on: Hotspot.paused
        onToggled: Hotspot.pause(!Hotspot.paused)
    }
    IrisControlRow {
        visible: Hotspot.managed
        plateRadius: root.rowRadius
        glyph: "front_hand"
        label: Translation.tr("Ask about new devices")
        detail: Translation.tr("No internet until you allow them")
        on: Hotspot.askFirst
        onToggled: Hotspot.ask(!Hotspot.askFirst)
    }
    IrisText {
        visible: text.length > 0
        Layout.fillWidth: true
        Layout.leftMargin: 10 * root.d
        Layout.rightMargin: 10 * root.d
        Layout.topMargin: 6 * root.d
        Layout.bottomMargin: 2 * root.d
        role: IrisText.Meta
        wrapMode: Text.Wrap
        text: !Hotspot.guardInstalled ? Translation.tr("Run ./setup install once to manage the devices that join.")
            : !Hotspot.managed ? "" : Hotspot.macs.length === 0 ? Translation.tr("Nobody has joined yet") : Translation.tr("Devices")
    }
    Repeater {
        model: ScriptModel { values: Hotspot.macs }
        ColumnLayout {
            id: entry
            required property string modelData
            readonly property var device: Hotspot.devices.find(d => d.mac === entry.modelData) ?? null
            readonly property string why: entry.device ? Hotspot.stateOf(entry.device) : ""
            readonly property bool open: root.opened === entry.modelData
            function unfold(): void { root.opened = entry.open ? "" : entry.modelData }
            Layout.fillWidth: true
            spacing: 4 * root.d
            IrisNetworkRow {
                rowRadius: root.rowRadius
                glyph: entry.device ? Hotspot.glyphOf(entry.device) : ""
                label: Hotspot.nameOf(entry.device)
                detail: entry.device ? (entry.why.length > 0 ? entry.why + " · " : "") + Hotspot.usageOf(entry.device) : ""
                lit: entry.device !== null && entry.why.length === 0
                expandable: true
                open: entry.open
                onTapped: entry.unfold()
                onExpanded: entry.unfold()
            }
            Loader {
                Layout.fillWidth: true
                active: entry.open && entry.device !== null
                visible: active
                sourceComponent: IrisHotspotDevice { device: entry.device; rowRadius: root.rowRadius }
            }
        }
    }
}
