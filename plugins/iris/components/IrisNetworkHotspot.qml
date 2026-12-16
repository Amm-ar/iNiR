pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.iris.style

// The hotspot: on and off, what it shares, its name and password, and the code a phone's camera joins with.
ColumnLayout {
    id: root

    property real rowRadius: IrisStyle.radiusTile
    readonly property real d: IrisStyle.density
    property bool editing: false
    property bool shown: false
    readonly property bool valid: name.text.trim().length > 0 && name.text.trim().length <= 32 && /^[ -~]{8,63}$/.test(word.text)
    spacing: 6 * root.d
    Component.onCompleted: Hotspot.watchers++
    Component.onDestruction: Hotspot.watchers--

    function save(): void {
        if (!root.valid || Hotspot.busy) return
        Hotspot.rename(name.text.trim(), word.text)
        root.editing = false
    }

    IrisControlRow {
        plateRadius: root.rowRadius
        glyph: "wifi_tethering"
        label: Hotspot.ssid
        detail: Hotspot.statusText + (Hotspot.on ? " · " + (Hotspot.source.length > 0 ? Translation.tr("Sharing %1").arg(Hotspot.source) : Translation.tr("No internet to share")) : "")
        on: Hotspot.on
        available: !Hotspot.busy
        onToggled: Hotspot.toggle()
    }
    IrisText {
        visible: text.length > 0
        Layout.fillWidth: true
        Layout.leftMargin: 10 * root.d
        Layout.rightMargin: 10 * root.d
        role: IrisText.Meta
        wrapMode: Text.Wrap
        color: Hotspot.error.length > 0 ? IrisStyle.danger : IrisStyle.subtext
        text: Hotspot.error || (Hotspot.on || Hotspot.wifi.length === 0 ? ""
            : Hotspot.overWifi ? Translation.tr("Your internet comes over %1. The hotspot needs the Wi-Fi card for itself, so there would be nothing to share.").arg(Hotspot.wifi)
            : Translation.tr("Turning it on disconnects this computer from %1.").arg(Hotspot.wifi))
    }
    IrisHotspotDevices { visible: Hotspot.on; rowRadius: root.rowRadius }
    IrisText {
        visible: !root.editing
        Layout.fillWidth: true
        Layout.leftMargin: 10 * root.d
        Layout.rightMargin: 10 * root.d
        role: IrisText.Meta
        textFormat: Text.PlainText
        elide: Text.ElideRight
        text: Translation.tr("Password") + "  " + (Hotspot.password.length === 0 ? Translation.tr("Made when you first turn it on") : root.shown ? Hotspot.password : "••••••••")
    }
    IrisNetworkField { id: name; visible: root.editing; Layout.leftMargin: 4 * root.d; Layout.rightMargin: 4 * root.d; placeholderText: Translation.tr("Name"); onAccepted: word.forceActiveFocus(); Keys.onEscapePressed: root.editing = false }
    IrisNetworkField { id: word; visible: root.editing; Layout.leftMargin: 4 * root.d; Layout.rightMargin: 4 * root.d; placeholderText: Translation.tr("Password, at least 8 characters"); onAccepted: root.save(); Keys.onEscapePressed: root.editing = false }

    // Dark on white whatever the style: cameras read it best.
    Rectangle {
        visible: root.shown && !root.editing && Hotspot.code.length > 0
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: picture.width + 32
        implicitHeight: implicitWidth
        radius: IrisStyle.radiusSmall
        color: "#ffffff"
        Canvas {
            id: picture
            readonly property var rows: Hotspot.code
            readonly property int step: Math.max(1, Math.floor(170 / Math.max(1, rows.length)))
            anchors.centerIn: parent
            width: step * rows.length
            height: width
            onRowsChanged: requestPaint()
            onVisibleChanged: requestPaint()
            onPaint: {
                const ink = getContext("2d")
                ink.reset()
                ink.fillStyle = "#000000"
                rows.forEach((row, y) => { for (let x = 0; x < row.length; x++) if (row[x] === "1") ink.fillRect(x * step, y * step, step, step) })
            }
        }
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
            visible: !root.editing && Hotspot.password.length > 0
            text: root.shown ? Translation.tr("Hide") : Translation.tr("Show code")
            onClicked: root.shown = !root.shown
        }
        Key {
            visible: root.editing
            text: Translation.tr("Cancel")
            onClicked: root.editing = false
        }
        Key {
            emphasized: root.editing
            enabled: !Hotspot.busy && (!root.editing || root.valid)
            text: root.editing ? Translation.tr("Save") : Translation.tr("Change")
            onClicked: {
                if (root.editing) { root.save(); return }
                name.text = Hotspot.ssid
                word.text = Hotspot.password
                root.editing = true
                name.forceActiveFocus()
            }
        }
    }
}
