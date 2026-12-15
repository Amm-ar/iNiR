pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.iris.style

// What a saved network opens to: its address, connecting by itself, a fixed address, and leaving or forgetting it.
ColumnLayout {
    id: root

    required property var profile
    property real rowRadius: IrisStyle.radiusTile
    readonly property real d: IrisStyle.density
    readonly property string uuid: root.profile?.uuid ?? ""
    readonly property var device: NetworkProfiles.deviceOf(root.profile)
    readonly property bool working: NetworkProfiles.working === root.uuid
    // A cable that is not plugged in has nothing to connect to.
    property bool reachable: true
    property bool editing: false
    property bool manual: false
    property bool sure: false
    onSureChanged: if (root.sure) unsure.restart()
    Timer { id: unsure; interval: 4000; onTriggered: root.sure = false }
    spacing: 6 * root.d

    function edit(): void {
        root.manual = root.profile.manual
        address.text = root.profile.address
        gateway.text = root.profile.gateway
        dns.text = root.profile.dns
        root.editing = true
    }
    function save(): void {
        NetworkProfiles.setAddress(root.uuid, { manual: root.manual, address: address.text, gateway: gateway.text, dns: dns.text })
    }
    Connections {
        target: NetworkProfiles
        function onDone(what: string): void { if (what === root.uuid) root.editing = false }
    }

    IrisText {
        visible: text.length > 0
        Layout.fillWidth: true
        Layout.leftMargin: 10 * root.d
        Layout.rightMargin: 10 * root.d
        role: IrisText.Meta
        wrapMode: Text.Wrap
        text: !root.device ? "" : [[Translation.tr("Address"), root.device.address], [Translation.tr("Router"), root.device.gateway], ["DNS", root.device.dns]]
            .filter(line => line[1].length > 0).map(line => line[0] + "  " + line[1]).join("\n")
    }
    IrisControlRow {
        plateRadius: root.rowRadius
        glyph: "autorenew"
        label: Translation.tr("Connect automatically")
        on: root.profile?.auto ?? false
        available: !NetworkProfiles.busy
        onToggled: NetworkProfiles.setAuto(root.uuid, !root.profile.auto)
    }

    ColumnLayout {
        visible: root.editing
        Layout.fillWidth: true
        Layout.leftMargin: 4 * root.d
        Layout.rightMargin: 4 * root.d
        spacing: 6 * root.d
        IrisSegmented {
            Layout.fillWidth: true
            implicitHeight: Math.round(32 * root.d)
            accessibleName: Translation.tr("Address")
            options: [{ value: false, label: Translation.tr("Automatic") }, { value: true, label: Translation.tr("Fixed") }]
            current: root.manual
            onPicked: value => root.manual = value
        }
        IrisNetworkField { id: address; visible: root.manual; placeholderText: Translation.tr("Address, as in 192.168.1.50/24"); onAccepted: root.save(); Keys.onEscapePressed: root.editing = false }
        IrisNetworkField { id: gateway; visible: root.manual; placeholderText: Translation.tr("Router, as in 192.168.1.1"); onAccepted: root.save(); Keys.onEscapePressed: root.editing = false }
        IrisNetworkField { id: dns; placeholderText: root.manual ? Translation.tr("DNS, as in 1.1.1.1") : Translation.tr("DNS: automatic"); onAccepted: root.save(); Keys.onEscapePressed: root.editing = false }
    }
    IrisText {
        visible: text.length > 0
        Layout.fillWidth: true
        Layout.leftMargin: 10 * root.d
        Layout.rightMargin: 10 * root.d
        role: IrisText.Meta
        wrapMode: Text.Wrap
        color: NetworkProfiles.failed === root.uuid ? IrisStyle.danger : IrisStyle.subtext
        text: root.working ? Translation.tr("Working…") : NetworkProfiles.failed === root.uuid ? NetworkProfiles.error : ""
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4 * root.d
        Layout.rightMargin: 4 * root.d
        Layout.bottomMargin: 4 * root.d
        spacing: 6 * root.d
        uniformCellSizes: true
        component Key: IrisButton {
            Layout.fillWidth: true
            implicitHeight: Math.round(34 * root.d)
            buttonRadius: IrisStyle.capsule(height)
            buttonRadiusPressed: IrisStyle.capsule(height)
            enabled: !NetworkProfiles.busy
        }
        Key {
            visible: root.editing
            text: Translation.tr("Cancel")
            onClicked: root.editing = false
        }
        Key {
            visible: root.editing
            emphasized: true
            text: Translation.tr("Save")
            onClicked: root.save()
        }
        Key {
            visible: !root.editing && (root.reachable || (root.profile?.active ?? false))
            text: root.profile?.active ? Translation.tr("Disconnect") : Translation.tr("Connect")
            onClicked: root.profile.active ? NetworkProfiles.down(root.uuid) : NetworkProfiles.up(root.uuid)
        }
        Key {
            visible: !root.editing
            text: Translation.tr("Address")
            onClicked: root.edit()
        }
        Key {
            visible: !root.editing
            danger: true
            emphasized: root.sure
            text: root.sure ? Translation.tr("Really?") : Translation.tr("Forget")
            onClicked: if (root.sure) NetworkProfiles.forget(root.uuid); else root.sure = true
        }
    }
}
