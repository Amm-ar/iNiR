pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.iris.style

// What a paired device opens to: connecting by itself, its name, and leaving or forgetting it.
ColumnLayout {
    id: root

    required property var device
    property real rowRadius: IrisStyle.radiusTile
    readonly property real d: IrisStyle.density
    property bool renaming: false
    property bool sure: false
    onSureChanged: if (root.sure) unsure.restart()
    Timer { id: unsure; interval: 4000; onTriggered: root.sure = false }
    spacing: 6 * root.d

    function rename(): void {
        if (name.text.trim().length > 0) root.device.name = name.text.trim()
        root.renaming = false
    }

    IrisControlRow {
        plateRadius: root.rowRadius
        glyph: "autorenew"
        label: Translation.tr("Connects by itself")
        on: root.device?.trusted ?? false
        onToggled: root.device.trusted = !root.device.trusted
    }
    IrisNetworkField {
        id: name
        visible: root.renaming
        Layout.leftMargin: 4 * root.d
        Layout.rightMargin: 4 * root.d
        placeholderText: Translation.tr("Name")
        onAccepted: root.rename()
        Keys.onEscapePressed: root.renaming = false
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
        }
        Key {
            visible: root.renaming
            text: Translation.tr("Cancel")
            onClicked: root.renaming = false
        }
        Key {
            visible: root.renaming
            emphasized: true
            text: Translation.tr("Save")
            onClicked: root.rename()
        }
        Key {
            visible: !root.renaming
            enabled: !BluetoothPairing.busy
            text: root.device?.connected ? Translation.tr("Disconnect") : Translation.tr("Connect")
            onClicked: root.device.connected ? BluetoothPairing.disconnect(root.device) : BluetoothPairing.connect(root.device)
        }
        Key {
            visible: !root.renaming
            text: Translation.tr("Rename")
            onClicked: {
                name.text = BluetoothPairing.nameOf(root.device)
                root.renaming = true
                name.forceActiveFocus()
            }
        }
        Key {
            visible: !root.renaming
            danger: true
            emphasized: root.sure
            enabled: !BluetoothPairing.busy
            text: root.sure ? Translation.tr("Really?") : Translation.tr("Forget")
            onClicked: if (root.sure) BluetoothPairing.forget(root.device); else root.sure = true
        }
    }
}
