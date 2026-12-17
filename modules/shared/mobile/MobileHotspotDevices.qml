pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Who is on the hotspot, each opening to its limits, and the two rules for everyone: pause, and ask about new ones.
Column {
    id: root

    property string opened: ""
    spacing: 8

    component Rule: Rectangle {
        id: rule
        property string label: ""
        property string note: ""
        property bool on: false
        signal toggled()
        width: parent.width
        height: 62
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer1
        Column {
            anchors { left: parent.left; leftMargin: 18; right: knob.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
            StyledText { width: parent.width; text: rule.label; elide: Text.ElideRight }
            StyledText { width: parent.width; text: rule.note; color: Appearance.colors.colSubtext; elide: Text.ElideRight }
        }
        StyledSwitch {
            id: knob
            anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
            checked: rule.on
            Accessible.name: rule.label
            onClicked: { rule.toggled(); knob.checked = Qt.binding(() => rule.on) }
        }
    }
    Rule {
        visible: Hotspot.managed
        label: Translation.tr("Pause sharing")
        note: Translation.tr("They stay joined, offline")
        on: Hotspot.paused
        onToggled: Hotspot.pause(!Hotspot.paused)
    }
    Rule {
        visible: Hotspot.managed
        label: Translation.tr("Ask about new devices")
        note: Translation.tr("No internet until you allow them")
        on: Hotspot.askFirst
        onToggled: Hotspot.ask(!Hotspot.askFirst)
    }
    StyledText {
        width: parent.width
        visible: text.length > 0
        wrapMode: Text.Wrap
        color: Appearance.colors.colSubtext
        text: !Hotspot.guardInstalled ? Translation.tr("Run ./setup install once to manage the devices that join.")
            : Hotspot.managed && Hotspot.macs.length === 0 ? Translation.tr("Nobody has joined yet") : ""
    }

    Repeater {
        model: ScriptModel { values: Hotspot.macs }
        Rectangle {
            id: entry
            required property string modelData
            readonly property var device: Hotspot.devices.find(d => d.mac === entry.modelData) ?? null
            readonly property string why: entry.device ? Hotspot.stateOf(entry.device) : ""
            readonly property bool shut: entry.device ? entry.device.blocked || entry.device.waiting : false
            readonly property bool open: root.opened === entry.modelData && entry.device !== null
            property bool info: false
            property string typing: ""      // "data", "time" or "name": what the field is for
            readonly property real typed: Number(field.text.trim().replace(",", "."))
            readonly property bool valid: entry.typing === "name" || /^\d{1,7}([.,]\d+)?$/.test(field.text.trim()) && entry.typed > 0
            function limit(bytes: real, seconds: real, daily: bool): void { Hotspot.limit(entry.modelData, bytes, seconds, daily) }
            function type(what: string): void {
                entry.typing = what
                field.text = what === "name" ? entry.device.name || entry.device.host : ""
                field.take()
            }
            function save(): void {
                if (!entry.valid) return
                if (entry.typing === "name") Hotspot.nickname(entry.modelData, field.text.trim())
                else if (entry.typing === "data") entry.limit(entry.typed * 1e6, entry.device.limitSeconds, entry.device.daily)
                else entry.limit(entry.device.limitBytes, entry.typed * 60, entry.device.daily)
                entry.typing = ""
            }
            width: root.width
            height: head.height + (entry.open ? more.height + 16 : 0)
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer1
            clip: true

            RippleButton {
                id: head
                width: parent.width
                height: 62
                buttonRadius: Appearance.rounding.normal
                colBackground: "transparent"
                Accessible.name: Hotspot.nameOf(entry.device)
                onClicked: root.opened = entry.open ? "" : entry.modelData
                contentItem: Item {
                    MaterialSymbol {
                        id: mark
                        x: 18
                        anchors.verticalCenter: parent.verticalCenter
                        text: entry.device ? Hotspot.glyphOf(entry.device) : ""
                        iconSize: 24
                        color: entry.why.length === 0 ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                    }
                    Column {
                        anchors { left: mark.right; leftMargin: 14; right: arrow.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        StyledText { width: parent.width; text: Hotspot.nameOf(entry.device); textFormat: Text.PlainText; elide: Text.ElideRight }
                        StyledText {
                            width: parent.width
                            text: entry.device ? (entry.why.length > 0 ? entry.why + " · " : "") + Hotspot.usageOf(entry.device) : ""
                            color: Appearance.colors.colSubtext
                            elide: Text.ElideRight
                        }
                    }
                    MaterialSymbol {
                        id: arrow
                        anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                        text: entry.open ? "expand_less" : "expand_more"
                        iconSize: 22
                        color: Appearance.colors.colSubtext
                    }
                }
            }

            component Choices: Column {
                id: choices
                property string title: ""
                property string kind: ""
                property var presets: []
                property real current: 0
                property var wordFor: null
                signal picked(real value)
                width: parent.width
                spacing: 6
                StyledText { text: choices.title; color: Appearance.colors.colSubtext }
                Flow {
                    width: parent.width
                    spacing: 6
                    Repeater {
                        // An amount typed by hand gets a key too.
                        model: choices.presets.includes(choices.current) ? choices.presets : choices.presets.concat([choices.current])
                        MobileButton {
                            required property real modelData
                            label: modelData === 0 ? Translation.tr("No limit") : choices.wordFor(modelData)
                            strong: modelData === choices.current
                            onClicked: choices.picked(modelData)
                        }
                    }
                    MobileButton { label: Translation.tr("Other…"); onClicked: entry.type(choices.kind) }
                }
            }
            Column {
                id: more
                visible: entry.open
                x: 18
                y: head.height
                width: parent.width - 36
                spacing: 12
                Column {
                    visible: entry.info
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: entry.info && entry.device ? Hotspot.infoOf(entry.device).length : 0
                        Item {
                            id: fact
                            required property int index
                            readonly property var row: entry.device ? Hotspot.infoOf(entry.device)[fact.index] ?? null : null
                            property bool copied: false
                            width: parent.width
                            height: factLabel.height
                            Timer { id: told; interval: 1500; onTriggered: fact.copied = false }
                            TapHandler {
                                enabled: fact.row?.copy ?? false
                                onTapped: { Quickshell.clipboardText = fact.row.value; fact.copied = true; told.restart() }
                            }
                            StyledText { id: factLabel; text: fact.row?.label ?? ""; color: Appearance.colors.colSubtext }
                            StyledText {
                                anchors { left: factLabel.right; leftMargin: 12; right: parent.right }
                                horizontalAlignment: Text.AlignRight
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                text: fact.copied ? Translation.tr("Copied") : fact.row?.value ?? ""
                                color: fact.row?.copy ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                            }
                        }
                    }
                }
                Choices {
                    visible: !entry.shut && !entry.info
                    title: Translation.tr("Data")
                    kind: "data"
                    presets: Hotspot.dataChoices
                    current: entry.device?.limitBytes ?? 0
                    wordFor: Hotspot.amount
                    onPicked: value => entry.limit(value, entry.device.limitSeconds, entry.device.daily)
                }
                Flow {
                    visible: !entry.shut && !entry.info && entry.device?.limitBytes > 0
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: Hotspot.moreChoices
                        MobileButton {
                            required property real modelData
                            glyph: "add"
                            label: Hotspot.amount(modelData)
                            onClicked: Hotspot.addData(entry.device, modelData)
                        }
                    }
                }
                Choices {
                    visible: !entry.shut && !entry.info
                    title: Translation.tr("Time")
                    kind: "time"
                    presets: Hotspot.timeChoices
                    current: entry.device?.limitSeconds ?? 0
                    wordFor: Hotspot.span
                    onPicked: value => entry.limit(entry.device.limitBytes, value, entry.device.daily)
                }
                MobileLine {
                    id: field
                    visible: entry.typing.length > 0
                    width: parent.width
                    placeholder: entry.typing === "data" ? Translation.tr("Limit in MB") : entry.typing === "time" ? Translation.tr("Limit in minutes") : Translation.tr("Name")
                    onAccepted: entry.save()
                }
                Flow {
                    width: parent.width
                    spacing: 8
                    MobileButton { visible: entry.typing.length > 0; strong: entry.valid; enabled: entry.valid; glyph: "check"; label: Translation.tr("Save"); onClicked: entry.save() }
                    MobileButton { visible: entry.typing.length > 0; label: Translation.tr("Cancel"); onClicked: entry.typing = "" }
                    MobileButton {
                        readonly property bool back: entry.shut || (entry.device?.hold ?? false)
                        visible: entry.typing.length === 0
                        strong: back
                        glyph: back ? "play_arrow" : "pause"
                        label: entry.shut ? Translation.tr("Allow") : back ? Translation.tr("Resume") : Translation.tr("Hold")
                        onClicked: back ? Hotspot.allow(entry.modelData) : Hotspot.hold(entry.modelData, true)
                    }
                    MobileButton {
                        visible: entry.typing.length === 0 && !(entry.device?.blocked ?? false)
                        glyph: "block"
                        label: Translation.tr("Disconnect")
                        onClicked: Hotspot.disconnect(entry.modelData)
                    }
                    MobileButton { visible: entry.typing.length === 0 && !entry.shut; glyph: "restart_alt"; label: Translation.tr("Start over"); onClicked: Hotspot.startOver(entry.modelData) }
                    MobileButton {
                        visible: entry.typing.length === 0 && !entry.shut && (entry.device?.limitBytes > 0 || entry.device?.limitSeconds > 0)
                        glyph: entry.device?.daily ? "check" : "today"
                        strong: entry.device?.daily ?? false
                        label: Translation.tr("New every day")
                        onClicked: entry.limit(entry.device.limitBytes, entry.device.limitSeconds, !entry.device.daily)
                    }
                    MobileButton { visible: entry.typing.length === 0; glyph: "info"; strong: entry.info; label: Translation.tr("Info"); onClicked: entry.info = !entry.info }
                    MobileButton { visible: entry.typing.length === 0; glyph: "edit"; label: Translation.tr("Rename"); onClicked: entry.type("name") }
                }
            }
        }
    }
}
