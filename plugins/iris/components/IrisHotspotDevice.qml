pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.iris.style

// What a device on the hotspot opens to: its data and time limits, its name, holding it and disconnecting it.
ColumnLayout {
    id: root

    required property var device
    property real rowRadius: IrisStyle.radiusTile
    readonly property real d: IrisStyle.density
    property string typing: ""      // "data", "time" or "name": what the field is for
    property bool info: false
    readonly property bool shut: root.device ? root.device.blocked || root.device.waiting : false
    spacing: 6 * root.d

    function limit(bytes: real, seconds: real, daily: bool): void { Hotspot.limit(root.device.mac, bytes, seconds, daily) }
    function type(what: string): void {
        root.typing = what
        field.text = what === "name" ? root.device.name || root.device.host : ""
        field.forceActiveFocus()
    }
    readonly property bool valid: root.typing === "name" || /^\d{1,7}([.,]\d+)?$/.test(field.text.trim()) && root.typed > 0
    readonly property real typed: Number(field.text.trim().replace(",", "."))
    function save(): void {
        if (!root.valid) return
        if (root.typing === "name") Hotspot.nickname(root.device.mac, field.text.trim())
        else if (root.typing === "data") root.limit(root.typed * 1e6, root.device.limitSeconds, root.device.daily)
        else root.limit(root.device.limitBytes, root.typed * 60, root.device.daily)
        root.typing = ""
    }

    IrisNetworkRow {
        rowRadius: root.rowRadius
        glyph: "info"
        label: Translation.tr("Device info")
        detail: root.info ? Translation.tr("Tap an address to copy it") : root.device?.ip ?? ""
        expandable: true
        open: root.info
        onTapped: root.info = !root.info
        onExpanded: root.info = !root.info
    }
    Repeater {
        model: root.info && root.device ? Hotspot.infoOf(root.device).length : 0
        RowLayout {
            id: fact
            required property int index
            readonly property var row: root.device ? Hotspot.infoOf(root.device)[fact.index] ?? null : null
            property bool copied: false
            Layout.fillWidth: true
            Layout.leftMargin: 10 * root.d
            Layout.rightMargin: 10 * root.d
            spacing: 10 * root.d
            Timer { id: told; interval: 1500; onTriggered: fact.copied = false }
            TapHandler {
                enabled: fact.row?.copy ?? false
                onTapped: { Quickshell.clipboardText = fact.row.value; fact.copied = true; told.restart() }
            }
            IrisText { text: fact.row?.label ?? ""; role: IrisText.Meta }
            IrisText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: fact.copied ? Translation.tr("Copied") : fact.row?.value ?? ""
                color: fact.row?.copy ? IrisStyle.accent : IrisStyle.text
                font.pixelSize: IrisStyle.typeMeta
            }
        }
    }

    component Choices: ColumnLayout {
        id: choices
        property string title: ""
        property string kind: ""
        property var presets: []
        property real current: 0
        property var wordFor: null
        signal picked(real value)
        Layout.fillWidth: true
        Layout.leftMargin: 10 * root.d
        Layout.rightMargin: 10 * root.d
        spacing: 4 * root.d
        IrisText { text: choices.title; role: IrisText.Meta }
        Flow {
            Layout.fillWidth: true
            spacing: 5 * root.d
            Repeater {
                // An amount typed by hand gets a chip too.
                model: choices.presets.includes(choices.current) ? choices.presets : choices.presets.concat([choices.current])
                IrisChip {
                    required property real modelData
                    label: modelData === 0 ? Translation.tr("No limit") : choices.wordFor(modelData)
                    selected: modelData === choices.current
                    onClicked: choices.picked(modelData)
                }
            }
            IrisChip {
                label: Translation.tr("Other…")
                selected: root.typing === choices.kind
                onClicked: root.type(choices.kind)
            }
        }
    }
    Choices {
        visible: !root.shut && !root.info
        title: Translation.tr("Data")
        kind: "data"
        presets: Hotspot.dataChoices
        current: root.device?.limitBytes ?? 0
        wordFor: Hotspot.amount
        onPicked: value => root.limit(value, root.device.limitSeconds, root.device.daily)
    }
    Flow {
        visible: !root.shut && !root.info && root.device?.limitBytes > 0
        Layout.fillWidth: true
        Layout.leftMargin: 10 * root.d
        Layout.rightMargin: 10 * root.d
        spacing: 5 * root.d
        Repeater {
            model: Hotspot.moreChoices
            IrisChip {
                required property real modelData
                glyph: "add"
                label: Hotspot.amount(modelData)
                Accessible.name: Translation.tr("Add %1").arg(label)
                onClicked: Hotspot.addData(root.device, modelData)
            }
        }
    }
    Choices {
        visible: !root.shut && !root.info
        title: Translation.tr("Time")
        kind: "time"
        presets: Hotspot.timeChoices
        current: root.device?.limitSeconds ?? 0
        wordFor: Hotspot.span
        onPicked: value => root.limit(root.device.limitBytes, value, root.device.daily)
    }
    IrisControlRow {
        visible: !root.shut && !root.info && (root.device?.limitBytes > 0 || root.device?.limitSeconds > 0)
        plateRadius: root.rowRadius
        glyph: "today"
        label: Translation.tr("New every day")
        detail: Translation.tr("Starts over at midnight")
        on: root.device?.daily ?? false
        onToggled: root.limit(root.device.limitBytes, root.device.limitSeconds, !root.device.daily)
    }
    IrisNetworkField {
        id: field
        visible: root.typing.length > 0
        Layout.leftMargin: 4 * root.d
        Layout.rightMargin: 4 * root.d
        placeholderText: root.typing === "data" ? Translation.tr("Limit in MB") : root.typing === "time" ? Translation.tr("Limit in minutes") : Translation.tr("Name")
        inputMethodHints: root.typing === "name" ? Qt.ImhNone : Qt.ImhFormattedNumbersOnly
        onAccepted: root.save()
        Keys.onEscapePressed: root.typing = ""
    }
    component Key: IrisButton {
        Layout.fillWidth: true
        implicitHeight: Math.round(34 * root.d)
        buttonRadius: IrisStyle.capsule(height)
        buttonRadiusPressed: IrisStyle.capsule(height)
    }
    GridLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4 * root.d
        Layout.rightMargin: 4 * root.d
        Layout.bottomMargin: 6 * root.d
        columns: 2
        rowSpacing: 6 * root.d
        columnSpacing: 6 * root.d
        uniformCellWidths: true
        Key { visible: root.typing.length > 0; text: Translation.tr("Cancel"); onClicked: root.typing = "" }
        Key { visible: root.typing.length > 0; emphasized: true; enabled: root.valid; text: Translation.tr("Save"); onClicked: root.save() }
        Key {
            visible: root.typing.length === 0
            emphasized: root.shut || (root.device?.hold ?? false)
            text: root.shut ? Translation.tr("Allow") : root.device?.hold ? Translation.tr("Resume") : Translation.tr("Hold")
            onClicked: root.shut || root.device.hold ? Hotspot.allow(root.device.mac) : Hotspot.hold(root.device.mac, true)
        }
        Key {
            visible: root.typing.length === 0 && !(root.device?.blocked ?? false)
            danger: true
            text: Translation.tr("Disconnect")
            onClicked: Hotspot.disconnect(root.device.mac)
        }
        Key { visible: root.typing.length === 0 && !root.shut; text: Translation.tr("Start over"); onClicked: Hotspot.startOver(root.device.mac) }
        Key { visible: root.typing.length === 0; text: Translation.tr("Rename"); onClicked: root.type("name") }
    }
}
