pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The hotspot: on and off, what it shares, its name and password, and the code a phone's camera joins with.
Item {
    id: root

    property bool editing: false
    property bool shown: false
    readonly property bool valid: name.text.trim().length > 0 && name.text.trim().length <= 32 && /^[ -~]{8,63}$/.test(word.text)
    readonly property bool watching: root.visible && MobileMessages.windowOpen
    onWatchingChanged: Hotspot.watchers += root.watching ? 1 : -1
    Component.onDestruction: if (root.watching) Hotspot.watchers--

    StyledFlickable {
        anchors.fill: parent
        contentHeight: content.height
        clip: true

        Column {
            id: content
            width: Math.min(560, parent.width)
            x: (parent.width - width) / 2
            spacing: 12

            Rectangle {
                width: parent.width
                height: 76
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer1
                MaterialSymbol {
                    id: mark
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "wifi_tethering"
                    iconSize: 30
                    color: Hotspot.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                }
                Column {
                    anchors.left: mark.right
                    anchors.leftMargin: 16
                    anchors.right: power.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    StyledText {
                        width: parent.width
                        text: Hotspot.ssid
                        font.pixelSize: Appearance.font.pixelSize.large
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    StyledText {
                        width: parent.width
                        text: !Hotspot.available ? Translation.tr("This Wi-Fi card cannot make a hotspot")
                            : Hotspot.statusText + (Hotspot.on ? " · " + (Hotspot.source.length > 0 ? Translation.tr("Sharing %1").arg(Hotspot.source) : Translation.tr("No internet to share")) : "")
                        color: Appearance.colors.colSubtext
                        elide: Text.ElideRight
                    }
                }
                StyledSwitch {
                    id: power
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: Hotspot.available && !Hotspot.busy
                    checked: Hotspot.on
                    Accessible.name: Translation.tr("Hotspot")
                    onClicked: {
                        Hotspot.toggle()
                        power.checked = Qt.binding(() => Hotspot.on)
                    }
                }
            }
            StyledText {
                width: parent.width
                visible: text.length > 0
                wrapMode: Text.Wrap
                color: Hotspot.error.length > 0 ? Appearance.colors.colError : Appearance.colors.colSubtext
                text: Hotspot.error || (Hotspot.on || Hotspot.wifi.length === 0 ? ""
                    : Hotspot.overWifi ? Translation.tr("Your internet comes over %1. The hotspot needs the Wi-Fi card for itself, so there would be nothing to share.").arg(Hotspot.wifi)
                    : Translation.tr("Turning it on disconnects this computer from %1.").arg(Hotspot.wifi))
            }

            MobileHotspotDevices { width: parent.width; visible: Hotspot.on }

            Rectangle {
                width: parent.width
                height: details.height + 32
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer1
                Column {
                    id: details
                    x: 18
                    y: 16
                    width: parent.width - 36
                    spacing: 10
                    StyledText { text: Translation.tr("Name"); color: Appearance.colors.colSubtext }
                    StyledText { visible: !root.editing; text: Hotspot.ssid; width: parent.width; elide: Text.ElideRight }
                    MobileLine { id: name; visible: root.editing; width: parent.width; placeholder: Translation.tr("Name"); onAccepted: word.take() }
                    StyledText { text: Translation.tr("Password"); color: Appearance.colors.colSubtext }
                    StyledText {
                        visible: !root.editing
                        width: parent.width
                        text: Hotspot.password.length === 0 ? Translation.tr("Made when you first turn it on") : root.shown ? Hotspot.password : "••••••••"
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                    }
                    MobileLine { id: word; visible: root.editing; width: parent.width; placeholder: Translation.tr("At least 8 characters"); onAccepted: save.clicked() }
                    Row {
                        spacing: 8
                        MobileButton {
                            visible: !root.editing && Hotspot.password.length > 0
                            glyph: root.shown ? "visibility_off" : "visibility"
                            label: root.shown ? Translation.tr("Hide") : Translation.tr("Show password and code")
                            onClicked: root.shown = !root.shown
                        }
                        MobileButton {
                            id: save
                            glyph: root.editing ? "check" : "edit"
                            label: root.editing ? Translation.tr("Save") : Translation.tr("Change")
                            strong: root.editing
                            enabled: !Hotspot.busy && (!root.editing || root.valid)
                            onClicked: {
                                if (root.editing) {
                                    if (!root.valid) return
                                    Hotspot.rename(name.text.trim(), word.text)
                                } else {
                                    name.text = Hotspot.ssid
                                    word.text = Hotspot.password
                                }
                                root.editing = !root.editing
                            }
                        }
                        MobileButton {
                            visible: root.editing
                            label: Translation.tr("Cancel")
                            onClicked: root.editing = false
                        }
                    }
                }
            }

            // Dark on white whatever the style: cameras read it best.
            Rectangle {
                visible: root.shown && !root.editing && Hotspot.code.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                width: 232
                height: 232
                radius: Appearance.rounding.small
                color: "#ffffff"
                Canvas {
                    id: picture
                    readonly property var rows: Hotspot.code
                    readonly property int step: Math.floor(200 / Math.max(1, rows.length))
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
            StyledText {
                visible: root.shown && !root.editing && Hotspot.code.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                text: Translation.tr("Point a phone's camera here to join")
                color: Appearance.colors.colSubtext
            }
        }
    }
}
