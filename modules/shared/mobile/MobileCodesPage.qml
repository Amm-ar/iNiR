pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The USSD dialer: a code, the network's answer and, when it asks, a reply; codes kept by name.
Item {
    id: root

    readonly property bool wide: root.width >= 620
    readonly property string state_: MobileMessages.ussdState
    readonly property bool busy: root.state_ === "waiting"
    readonly property bool asking: root.state_ === "reply"
    property bool naming: false

    function dial(code: string): void {
        line.text = code
        MobileMessages.dial(code)
    }
    function press(key: string): void {
        if (root.asking) reply.text += key
        else line.text += key
    }

    StyledFlickable {
        anchors.fill: parent
        contentHeight: content.height
        clip: true

        Grid {
            id: content
            columns: root.wide ? 2 : 1
            columnSpacing: 20
            rowSpacing: 16
            width: parent.width

            Column {
                id: pad
                width: root.wide ? 280 : content.width
                spacing: 10
                Row {
                    width: parent.width
                    spacing: 8
                    MobileLine {
                        id: line
                        width: parent.width - 50
                        placeholder: Translation.tr("Code, such as *100#")
                        inputMethodHints: Qt.ImhDialableCharactersOnly
                        onAccepted: root.dial(text.trim())
                    }
                    MobileButton {
                        implicitHeight: 42
                        implicitWidth: 42
                        glyph: "backspace"
                        enabled: line.text.length > 0
                        onClicked: line.text = line.text.slice(0, -1)
                    }
                }
                Grid {
                    columns: 3
                    spacing: 8
                    width: parent.width
                    Repeater {
                        model: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#"]
                        MobileButton {
                            required property string modelData
                            width: (pad.width - 16) / 3
                            implicitHeight: 48
                            buttonRadius: Appearance.rounding.small
                            label: modelData
                            onClicked: root.press(modelData)
                        }
                    }
                }
                MobileButton {
                    width: parent.width
                    implicitHeight: 46
                    glyph: "call"
                    label: root.busy ? Translation.tr("Waiting for the network…") : Translation.tr("Dial")
                    strong: true
                    enabled: !root.busy && MobileMessages.modemReady && MobileMessages.validCode(line.text.trim())
                    onClicked: root.dial(line.text.trim())
                }
            }

            Column {
                width: root.wide ? content.width - pad.width - content.columnSpacing : content.width
                spacing: 12

                Rectangle {
                    width: parent.width
                    height: answer.height + 32
                    radius: Appearance.rounding.normal
                    color: Appearance.colors.colLayer1
                    Column {
                        id: answer
                        x: 16
                        y: 16
                        width: parent.width - 32
                        spacing: 12
                        // The way here: the code, then each choice.
                        StyledText {
                            width: parent.width
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                            text: MobileMessages.ussdCode.length > 0 ? [MobileMessages.ussdCode].concat(MobileMessages.ussdPath).join("  ›  ") : Translation.tr("Answer")
                            font.weight: Font.Medium
                            color: Appearance.colors.colSubtext
                        }
                        StyledText {
                            width: parent.width
                            visible: text.length > 0
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                            color: root.state_ === "error" ? Appearance.colors.colError : Appearance.colors.colOnLayer1
                            text: MobileMessages.switching ? Translation.tr("Switching to 3G…") : root.busy ? Translation.tr("Waiting for the network…")
                                : !MobileMessages.modemReady ? Translation.tr("The modem is not ready")
                                : root.state_ === "idle" ? (MobileMessages.ussdEnded ? Translation.tr("You ended the session.") : Translation.tr("What the network answers shows here."))
                                : root.asking ? MobileMessages.ussdMenu.intro
                                : MobileMessages.ussdText || Translation.tr("The network sent an empty answer.")
                        }
                        Column {
                            visible: root.asking && MobileMessages.ussdMenu.options.length > 0
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: root.asking ? MobileMessages.ussdMenu.options : []
                                RippleButton {
                                    id: choice
                                    required property var modelData
                                    width: answer.width
                                    implicitHeight: Math.max(44, word.implicitHeight + 20)
                                    buttonRadius: Appearance.rounding.small
                                    colBackground: Appearance.colors.colLayer2
                                    colBackgroundHover: Appearance.colors.colLayer2Hover
                                    Accessible.name: `${modelData.key} ${modelData.label}`
                                    onClicked: MobileMessages.answer(modelData.key)
                                    contentItem: Item {
                                        StyledText {
                                            id: number
                                            x: 8
                                            width: 26
                                            anchors.verticalCenter: parent.verticalCenter
                                            horizontalAlignment: Text.AlignHCenter
                                            text: choice.modelData.key
                                            font.weight: Font.Medium
                                            color: Appearance.colors.colPrimary
                                        }
                                        StyledText {
                                            id: word
                                            x: 44
                                            width: parent.width - 56
                                            anchors.verticalCenter: parent.verticalCenter
                                            horizontalAlignment: Text.AlignLeft
                                            wrapMode: Text.Wrap
                                            textFormat: Text.PlainText
                                            text: choice.modelData.label
                                        }
                                    }
                                }
                            }
                        }
                        MobileButton {
                            visible: MobileMessages.ussdEnded && !root.busy && !root.asking
                            glyph: "replay"
                            label: Translation.tr("Dial %1 again").arg(MobileMessages.ussdCode)
                            onClicked: root.dial(MobileMessages.ussdCode)
                        }
                        MobileButton {
                            visible: MobileMessages.offeredMode.length > 0
                            glyph: "swap_vert"
                            label: Translation.tr("Switch to 3G for this code")
                            strong: true
                            onClicked: MobileMessages.acceptOffer()
                        }
                        Row {
                            visible: root.asking
                            width: parent.width
                            spacing: 8
                            MobileLine {
                                id: reply
                                width: parent.width - 100
                                placeholder: MobileMessages.ussdMenu.options.length > 0 ? Translation.tr("Or type an answer") : Translation.tr("Your answer")
                                onAccepted: answerKey.clicked()
                                onVisibleChanged: if (visible) { text = ""; take() }
                            }
                            MobileButton {
                                id: answerKey
                                implicitHeight: 42
                                implicitWidth: 42
                                glyph: "send"
                                strong: true
                                enabled: reply.text.trim().length > 0
                                onClicked: { if (reply.text.trim().length === 0) return; MobileMessages.answer(reply.text.trim()); reply.text = "" }
                            }
                            MobileButton {
                                implicitHeight: 42
                                implicitWidth: 42
                                glyph: "call_end"
                                Accessible.name: Translation.tr("End the session")
                                onClicked: MobileMessages.hangUp()
                            }
                        }
                    }
                }

                Row {
                    width: parent.width
                    spacing: 8
                    MobileLine {
                        id: name
                        visible: root.naming
                        width: parent.width - keep.width - 8
                        placeholder: Translation.tr("Name for %1").arg(line.text.trim())
                        onAccepted: keep.clicked()
                    }
                    MobileButton {
                        id: keep
                        implicitHeight: 42
                        glyph: "bookmark_add"
                        label: root.naming ? Translation.tr("Save") : Translation.tr("Save this code")
                        enabled: MobileMessages.validCode(line.text.trim())
                        onClicked: {
                            if (root.naming) { MobileMessages.saveCode(name.text, line.text.trim()); name.text = "" }
                            root.naming = !root.naming
                            if (root.naming) name.take()
                        }
                    }
                }
                Repeater {
                    model: MobileMessages.savedCodes
                    Item {
                        id: saved
                        required property var modelData
                        width: parent.width
                        height: 48
                        RippleButton {
                            width: parent.width - 48
                            height: parent.height
                            buttonRadius: Appearance.rounding.small
                            colBackground: Appearance.colors.colLayer1
                            enabled: !root.busy && MobileMessages.modemReady
                            Accessible.name: saved.modelData.name
                            onClicked: root.dial(saved.modelData.code)
                            contentItem: Item {
                                StyledText {
                                    x: 14
                                    width: parent.width - code.width - 42
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: saved.modelData.name
                                    elide: Text.ElideRight
                                }
                                StyledText {
                                    id: code
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: saved.modelData.code
                                    color: Appearance.colors.colSubtext
                                }
                            }
                        }
                        MobileButton {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: "delete"
                            onClicked: MobileMessages.forgetCode(saved.modelData.code)
                        }
                    }
                }
            }
        }
    }
}
