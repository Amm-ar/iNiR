pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The conversations and the open one beside them; a narrow window shows one at a time.
Item {
    id: root

    readonly property bool wide: root.width >= 620
    readonly property var thread: MobileMessages.thread(MobileMessages.openThread)
    property bool composing: false
    readonly property bool reading: root.composing || root.thread !== null
    readonly property string number: root.composing ? to.text.trim() : root.thread?.number ?? ""
    property bool confirming: false

    function show(id: string): void {
        root.composing = false
        root.confirming = false
        MobileMessages.openThread = id
    }
    function when(time: string): string {
        const then = new Date(time), now = new Date()
        return then.toDateString() === now.toDateString() ? Qt.locale().toString(then, "HH:mm")
            : Qt.locale().toString(then, then.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy")
    }
    function see(): void { if (root.visible && MobileMessages.windowFocused && root.thread && !root.composing) MobileMessages.markRead(root.thread.id) }
    onThreadChanged: root.see()
    onVisibleChanged: root.see()
    Connections { target: MobileMessages; function onWindowFocusedChanged(): void { root.see() } }

    Item {
        id: side
        visible: root.wide || !root.reading
        width: root.wide ? Math.min(300, root.width * 0.38) : root.width
        height: parent.height

        MobileButton {
            id: compose
            width: parent.width
            glyph: "edit_square"
            label: Translation.tr("New message")
            strong: true
            enabled: MobileMessages.modemReady
            onClicked: { root.composing = true; to.text = ""; to.take() }
        }
        StyledListView {
            anchors.top: compose.bottom
            anchors.topMargin: 10
            anchors.bottom: parent.bottom
            width: parent.width
            clip: true
            spacing: 4
            animateAppearance: false
            model: MobileMessages.threads
            delegate: RippleButton {
                id: row
                required property var modelData
                readonly property bool current: !root.composing && MobileMessages.openThread === modelData.id
                width: ListView.view.width
                implicitHeight: 62
                buttonRadius: Appearance.rounding.small
                colBackground: row.current ? Appearance.colors.colSecondaryContainer : "transparent"
                colBackgroundHover: row.current ? Appearance.colors.colSecondaryContainer : Appearance.colors.colLayer1Hover
                Accessible.name: modelData.number
                onClicked: root.show(modelData.id)
                contentItem: Item {
                    StyledText {
                        id: who
                        x: 14
                        y: 11
                        width: parent.width - stamp.width - 38
                        text: row.modelData.number
                        elide: Text.ElideRight
                        font.weight: row.modelData.unread > 0 ? Font.Bold : Font.Medium
                        color: row.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        id: stamp
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.baseline: who.baseline
                        text: root.when(row.modelData.last.time)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                    StyledText {
                        anchors.left: who.left
                        anchors.top: who.bottom
                        anchors.topMargin: 3
                        width: parent.width - 28 - (dot.visible ? 20 : 0)
                        text: row.modelData.last.text.replace(/\s+/g, " ") || Translation.tr("Message without text")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                    Rectangle {
                        id: dot
                        visible: row.modelData.unread > 0
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        y: 39
                        width: 10
                        height: 10
                        radius: 5
                        color: Appearance.colors.colPrimary
                    }
                }
            }
        }
        StyledText {
            anchors.centerIn: parent
            visible: MobileMessages.threads.length === 0
            text: Translation.tr("No messages yet")
            color: Appearance.colors.colSubtext
        }
    }

    Rectangle {
        id: pane
        visible: root.wide || root.reading
        x: root.wide ? side.width + 14 : 0
        width: parent.width - x
        height: parent.height
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer1

        StyledText {
            anchors.centerIn: parent
            visible: !root.reading
            text: Translation.tr("Choose a conversation")
            color: Appearance.colors.colSubtext
        }

        Item {
            id: title
            visible: root.reading
            x: 12
            y: 10
            width: parent.width - 24
            height: 42
            MobileButton {
                id: back
                visible: !root.wide
                anchors.verticalCenter: parent.verticalCenter
                glyph: "arrow_back"
                onClicked: root.show("")
            }
            StyledText {
                visible: !root.composing
                anchors.left: back.visible ? back.right : parent.left
                anchors.leftMargin: 8
                anchors.right: bin.left
                anchors.verticalCenter: parent.verticalCenter
                text: root.number
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.large
                font.weight: Font.Medium
            }
            MobileLine {
                id: to
                visible: root.composing
                anchors.left: back.visible ? back.right : parent.left
                anchors.leftMargin: back.visible ? 8 : 0
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                placeholder: Translation.tr("Phone number")
                inputMethodHints: Qt.ImhDialableCharactersOnly
                onAccepted: body.forceActiveFocus()
            }
            MobileButton {
                id: bin
                visible: !root.composing
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                glyph: "delete"
                label: root.confirming ? Translation.tr("Delete all?") : ""
                onClicked: {
                    if (!root.confirming) { root.confirming = true; return }
                    const keys = root.thread.messages.map(m => m.key)
                    root.show("")
                    MobileMessages.remove(keys)
                }
            }
        }

        StyledListView {
            id: talk
            anchors.top: title.bottom
            anchors.topMargin: 6
            anchors.bottom: writer.top
            anchors.bottomMargin: 8
            x: 12
            width: parent.width - 24
            clip: true
            spacing: 6
            animateAppearance: false
            verticalLayoutDirection: ListView.BottomToTop
            model: root.composing ? [] : (root.thread?.messages ?? []).slice().reverse()
            delegate: Item {
                id: bubble
                required property var modelData
                readonly property bool mine: modelData.out
                readonly property bool failed: modelData.state === "failed"
                width: ListView.view.width
                height: face.height + foot.height + 3
                Rectangle {
                    id: face
                    anchors.right: bubble.mine ? parent.right : undefined
                    width: Math.min(words.implicitWidth, words.width) + 26
                    height: words.implicitHeight + 18
                    radius: Appearance.rounding.normal
                    color: bubble.mine ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
                    TextEdit {
                        id: words
                        x: 13
                        y: 9
                        width: Math.min(implicitWidth, bubble.width * 0.78 - 26)
                        text: bubble.modelData.text || Translation.tr("Message without text")
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.Wrap
                        readOnly: true
                        selectByMouse: true
                        color: bubble.mine ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                        selectionColor: Appearance.colors.colSecondaryContainer
                        selectedTextColor: Appearance.colors.colOnSecondaryContainer
                        font.family: Appearance.font.family.main
                        font.pixelSize: Appearance.font.pixelSize.small
                    }
                }
                Row {
                    id: foot
                    anchors.top: face.bottom
                    anchors.topMargin: 2
                    anchors.right: bubble.mine ? parent.right : undefined
                    spacing: 8
                    StyledText {
                        text: root.when(bubble.modelData.time) + (bubble.modelData.state === "sending" ? " · " + Translation.tr("Sending…")
                            : bubble.failed ? " · " + Translation.tr("Not sent") + (bubble.modelData.error ? ": " + bubble.modelData.error : "") : "")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: bubble.failed ? Appearance.colors.colError : Appearance.colors.colSubtext
                    }
                    StyledText {
                        visible: bubble.failed
                        text: Translation.tr("Try again")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colPrimary
                        TapHandler {
                            onTapped: {
                                const m = bubble.modelData
                                MobileMessages.remove([m.key])
                                MobileMessages.send(m.number, m.text)
                            }
                        }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                    }
                    StyledText {
                        visible: over.hovered
                        text: Translation.tr("Delete")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colSubtext
                        TapHandler { onTapped: MobileMessages.remove([bubble.modelData.key]) }
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                    }
                }
                HoverHandler { id: over }
            }
        }

        Item {
            id: writer
            readonly property bool possible: root.composing || MobileMessages.canReply(root.number)
            readonly property bool ready: body.text.trim().length > 0 && MobileMessages.canReply(root.number) && MobileMessages.modemReady
            visible: root.reading
            x: 12
            width: parent.width - 24
            height: writer.possible ? field.height + 20 : 24
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            function go(): void {
                if (!writer.ready) return
                const number = root.number
                MobileMessages.send(number, body.text)
                body.text = ""
                root.show(MobileMessages.threadId(number))
            }
            StyledText {
                visible: !writer.possible
                anchors.centerIn: parent
                text: Translation.tr("This sender takes no replies")
                color: Appearance.colors.colSubtext
            }
            Rectangle {
                id: field
                visible: writer.possible
                width: parent.width - send.width - 8
                height: Math.min(130, Math.max(42, body.implicitHeight))
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer2
                border.width: body.activeFocus ? 2 : 0
                border.color: Appearance.colors.colPrimary
                StyledFlickable {
                    anchors.fill: parent
                    contentHeight: body.implicitHeight
                    clip: true
                    StyledTextArea {
                        id: body
                        width: field.width
                        leftPadding: 14
                        rightPadding: 14
                        topPadding: 11
                        bottomPadding: 11
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        color: Appearance.colors.colOnLayer2
                        background: null
                        placeholderText: Translation.tr("Text message")
                        // Enter sends, Shift+Enter starts a line.
                        Keys.onPressed: event => {
                            if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                                event.accepted = true
                                writer.go()
                            }
                        }
                    }
                }
            }
            MobileButton {
                id: send
                visible: writer.possible
                anchors.right: parent.right
                anchors.bottom: field.bottom
                implicitHeight: 42
                implicitWidth: 42
                glyph: "send"
                strong: true
                enabled: writer.ready
                onClicked: writer.go()
            }
            StyledText {
                readonly property var parts: MobileMessages.parts(body.text)
                visible: writer.possible && text.length > 0
                anchors.left: field.left
                anchors.leftMargin: 4
                anchors.top: field.bottom
                anchors.topMargin: 3
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: MobileMessages.error.length > 0 ? Appearance.colors.colError : Appearance.colors.colSubtext
                text: MobileMessages.error || (!MobileMessages.modemReady ? Translation.tr("The modem is not ready")
                    : body.text.length === 0 ? "" : parts.count === 1 ? Translation.tr("1 message, %1 characters left").arg(parts.left)
                    : Translation.tr("Billed as %1 messages, %2 characters left").arg(parts.count).arg(parts.left))
            }
        }
    }
}
