pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.iris.style

// Mobile data: on and off, a row for each carrier profile, the network mode and the SIM slots.
ColumnLayout {
    id: root

    property real rowRadius: IrisStyle.radiusTile
    readonly property real d: IrisStyle.density
    spacing: 4 * root.d
    Component.onCompleted: MobileData.watchers++
    Component.onDestruction: MobileData.watchers--

    function size(bytes: real): string {
        return bytes >= 1e9 ? `${(bytes / 1e9).toFixed(2)} GB` : bytes >= 1e6 ? `${(bytes / 1e6).toFixed(1)} MB` : `${Math.round(bytes / 1e3)} kB`
    }

    component Heading: IrisText {
        Layout.fillWidth: true
        Layout.leftMargin: 10 * root.d
        Layout.topMargin: 4 * root.d
        role: IrisText.Meta
    }

    IrisControlRow {
        plateRadius: root.rowRadius
        glyph: MobileData.materialSymbol
        label: MobileData.carrier || MobileData.simCarrier || Translation.tr("Mobile data")
        detail: [MobileData.statusText, MobileData.radioOn ? MobileData.technology : "",
            MobileData.radioOn && MobileData.signal > 0 ? MobileData.signal + "%" : "",
            MobileData.roaming ? Translation.tr("Roaming") : ""].filter(t => t.length > 0).join(" · ")
        on: MobileData.radioOn
        available: !MobileData.busy
        onToggled: MobileData.setRadio(!MobileData.radioOn)
    }
    Repeater {
        model: MobileData.radioOn ? MobileData.profiles : []
        IrisNetworkRow {
            id: profile
            required property var modelData
            // NetworkManager refuses a profile made for another carrier's SIM.
            readonly property bool fits: modelData.code.length === 0 || MobileData.simCode.length === 0 || modelData.code === MobileData.simCode
            rowRadius: root.rowRadius
            lit: MobileData.connected && MobileData.activeProfile === modelData.uuid
            glyph: "sim_card"
            label: modelData.name
            detail: lit ? Translation.tr("Connected, tap to disconnect") : fits ? Translation.tr("Tap to connect") : Translation.tr("Other SIM")
            mark: lit ? "check" : ""
            available: fits && !MobileData.busy
            onTapped: if (profile.lit) MobileData.disconnectData(); else MobileData.connectProfile(modelData.uuid)
        }
    }

    Heading { visible: modes.visible; text: Translation.tr("Network mode") }
    Flow {
        id: modes
        visible: MobileData.radioOn && MobileData.modes.length > 1
        Layout.fillWidth: true
        Layout.leftMargin: 6 * root.d
        Layout.rightMargin: 6 * root.d
        spacing: 6 * root.d
        Repeater {
            model: MobileData.modes
            IrisChip {
                required property var modelData
                label: modelData.label
                selected: MobileData.mode === modelData.id
                enabled: !MobileData.busy
                onClicked: if (!selected) MobileData.setMode(modelData.id)
            }
        }
    }

    Heading { visible: slots.visible; text: Translation.tr("SIM card") }
    Flow {
        id: slots
        visible: MobileData.slotCount > 1
        Layout.fillWidth: true
        Layout.leftMargin: 6 * root.d
        Layout.rightMargin: 6 * root.d
        spacing: 6 * root.d
        Repeater {
            model: MobileData.slotCount
            IrisChip {
                required property int index
                label: Translation.tr("SIM %1").arg(index + 1)
                selected: MobileData.slot === index + 1
                enabled: MobileData.slotsSelectable && !MobileData.busy
                onClicked: if (!selected) MobileData.selectSlot(String(index + 1))
            }
        }
        IrisChip {
            label: Translation.tr("I changed the SIM card")
            enabled: MobileData.slotsSelectable && !MobileData.busy
            onClicked: MobileData.selectSlot("rescan")
        }
    }
    Heading {
        Layout.rightMargin: 10 * root.d
        wrapMode: Text.Wrap
        color: MobileData.error.length > 0 ? IrisStyle.danger : IrisStyle.subtext
        text: MobileData.error || (MobileData.busy ? Translation.tr("Working…")
            : Translation.tr("This session: %1 down, %2 up").arg(root.size(MobileData.receivedBytes)).arg(root.size(MobileData.sentBytes)))
    }
    IrisNetworkRow {
        rowRadius: root.rowRadius
        glyph: "chat"
        label: Translation.tr("Messages and codes")
        mark: "open_in_new"
        onTapped: { GlobalStates.controlPanelOpen = false; MobileMessages.open("messages") }
    }
}
