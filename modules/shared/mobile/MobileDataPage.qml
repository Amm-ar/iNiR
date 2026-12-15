pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Mobile data: on and off, the network, a row for each carrier profile and the SIM slots.
Item {
    id: root

    function size(bytes: real): string {
        return bytes >= 1e9 ? `${(bytes / 1e9).toFixed(2)} GB` : bytes >= 1e6 ? `${(bytes / 1e6).toFixed(1)} MB` : `${Math.round(bytes / 1e3)} kB`
    }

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
                    text: MobileData.materialSymbol
                    iconSize: 30
                    color: MobileData.connected ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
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
                        text: MobileData.carrier || MobileData.simCarrier || Translation.tr("Mobile data")
                        font.pixelSize: Appearance.font.pixelSize.large
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    StyledText {
                        width: parent.width
                        text: [MobileData.statusText, MobileData.radioOn ? MobileData.technology : "",
                            MobileData.radioOn && MobileData.signal > 0 ? MobileData.signal + "%" : "",
                            MobileData.roaming ? Translation.tr("Roaming") : ""].filter(t => t.length > 0).join(" · ")
                        color: Appearance.colors.colSubtext
                        elide: Text.ElideRight
                    }
                }
                StyledSwitch {
                    id: power
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: !MobileData.busy
                    checked: MobileData.radioOn
                    Accessible.name: Translation.tr("Mobile data")
                    onClicked: {
                        MobileData.setRadio(power.checked)
                        power.checked = Qt.binding(() => MobileData.radioOn)
                    }
                }
            }

            Repeater {
                model: MobileData.radioOn ? MobileData.profiles : []
                RippleButton {
                    id: profile
                    required property var modelData
                    // NetworkManager refuses a profile made for another carrier's SIM.
                    readonly property bool fits: modelData.code.length === 0 || MobileData.simCode.length === 0 || modelData.code === MobileData.simCode
                    readonly property bool current: MobileData.connected && MobileData.activeProfile === modelData.uuid
                    width: content.width
                    implicitHeight: 50
                    buttonRadius: Appearance.rounding.small
                    colBackground: profile.current ? Appearance.colors.colSecondaryContainer : Appearance.colors.colLayer1
                    enabled: fits && !MobileData.busy
                    Accessible.name: modelData.name
                    onClicked: if (profile.current) MobileData.disconnectData(); else MobileData.connectProfile(modelData.uuid)
                    contentItem: Item {
                        StyledText {
                            x: 18
                            width: parent.width - note.width - 48
                            anchors.verticalCenter: parent.verticalCenter
                            text: profile.modelData.name
                            elide: Text.ElideRight
                            color: profile.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            id: note
                            anchors.right: parent.right
                            anchors.rightMargin: 18
                            anchors.verticalCenter: parent.verticalCenter
                            text: profile.current ? Translation.tr("Connected") : profile.fits ? Translation.tr("Tap to connect") : Translation.tr("Other SIM")
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
            }

            StyledText {
                visible: choices.visible
                text: Translation.tr("Network mode")
                color: Appearance.colors.colSubtext
            }
            Flow {
                id: choices
                width: parent.width
                visible: MobileData.radioOn && MobileData.modes.length > 1
                spacing: 8
                Repeater {
                    model: MobileData.modes
                    MobileButton {
                        required property var modelData
                        label: modelData.label
                        toggled: MobileData.mode === modelData.id
                        enabled: !MobileData.busy
                        onClicked: if (!toggled) MobileData.setMode(modelData.id)
                    }
                }
            }
            StyledText {
                visible: choices.visible
                width: parent.width
                wrapMode: Text.Wrap
                text: Translation.tr("Changing it interrupts mobile data for a moment.")
                color: Appearance.colors.colSubtext
            }

            Row {
                visible: MobileData.slotCount > 1
                spacing: 8
                Repeater {
                    model: MobileData.slotCount
                    MobileButton {
                        required property int index
                        label: Translation.tr("SIM %1").arg(index + 1)
                        toggled: MobileData.slot === index + 1
                        enabled: MobileData.slotsSelectable && !MobileData.busy
                        onClicked: if (!toggled) MobileData.selectSlot(String(index + 1))
                    }
                }
                MobileButton {
                    glyph: "sim_card"
                    label: Translation.tr("I changed the SIM card")
                    enabled: MobileData.slotsSelectable && !MobileData.busy
                    onClicked: MobileData.selectSlot("rescan")
                }
            }
            StyledText {
                width: parent.width
                wrapMode: Text.Wrap
                color: MobileData.error.length > 0 ? Appearance.colors.colError : Appearance.colors.colSubtext
                text: MobileData.error || Translation.tr("This session: %1 down, %2 up").arg(root.size(MobileData.receivedBytes)).arg(root.size(MobileData.sentBytes))
            }
        }
    }
}
