pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.iris.style

// The cable: whether it is plugged in, and the profiles kept for it.
ColumnLayout {
    id: root

    property real rowRadius: IrisStyle.radiusTile
    readonly property real d: IrisStyle.density
    readonly property bool plugged: NetworkProfiles.cableDevices.some(device => !["unavailable", "unmanaged"].includes(device.state))
    property string opened: NetworkProfiles.cables.find(p => p.active)?.uuid ?? ""
    spacing: 2 * root.d

    IrisText {
        visible: !root.plugged || NetworkProfiles.cables.length === 0
        Layout.fillWidth: true
        Layout.margins: 10 * root.d
        role: IrisText.Meta
        wrapMode: Text.Wrap
        text: root.plugged ? Translation.tr("Nothing saved for the cable yet") : Translation.tr("No cable plugged in")
    }
    Repeater {
        model: NetworkProfiles.cables
        ColumnLayout {
            id: entry
            required property var modelData
            readonly property bool open: root.opened === entry.modelData.uuid
            Layout.fillWidth: true
            spacing: 4 * root.d
            IrisNetworkRow {
                rowRadius: root.rowRadius
                glyph: "lan"
                label: entry.modelData.name
                detail: entry.modelData.active ? Translation.tr("Connected") : ""
                lit: entry.modelData.active
                open: entry.open
                expandable: true
                onTapped: root.opened = entry.open ? "" : entry.modelData.uuid
                onExpanded: root.opened = entry.open ? "" : entry.modelData.uuid
            }
            Loader {
                Layout.fillWidth: true
                visible: active
                active: entry.open
                sourceComponent: IrisNetworkProfile { profile: entry.modelData; rowRadius: root.rowRadius; reachable: root.plugged }
            }
        }
    }
}
