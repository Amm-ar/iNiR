pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Services.Notifications
import qs.services
import qs.modules.common
import qs.modules.nihil.style

// One notification kept: the app's mark, the summary and when, the body under them. A tap or Enter opens it as its
// sender asks; the cross on the body's line, or Delete, lets it go.
MouseArea {
    id: root

    required property var entry
    // A folded group shows its newest and how many more it holds: a tap unfolds it, letting go takes them all.
    property int more: 0
    property string groupName: root.entry?.appName ?? ""
    signal unfolded()
    signal dropped()

    readonly property string body: String(root.entry?.body ?? "").replace(/<[^>]*>/g, "").replace(/\s+/g, " ").trim()
    readonly property bool critical: root.entry?.urgency === NotificationUrgency.Critical

    function when(time: real): string {
        const minutes = Math.floor((DateTime.clock.date.getTime() - time) / 60000)
        if (minutes < 1) return Translation.tr("Now")
        if (minutes < 60) return Translation.tr("%1 min").arg(minutes)
        const then = new Date(time)
        if (then.toDateString() === new Date().toDateString())
            return Qt.formatTime(then, Config.options?.time?.format ?? "hh:mm")
        return then.toLocaleDateString(Translation.locale, "d MMM")
    }

    readonly property real lip: root.more > 0 ? NihilStyle.s(6) : 0
    height: Math.max(NihilStyle.s(60), words.implicitHeight + NihilStyle.s(24)) + root.lip
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    // Enter opens it; Delete, which the list it sits in handles, lets it go.
    activeFocusOnTab: true
    Keys.onSpacePressed: root.clicked(null)
    Keys.onReturnPressed: root.clicked(null)
    Accessible.role: Accessible.Button
    Accessible.name: root.entry?.summary ?? ""
    Accessible.description: root.body
    onClicked: if (root.more > 0) root.unfolded(); else Notifications.open(root.entry.notificationId)
    function drop(): void {
        if (root.more > 0) root.dropped()
        else Notifications.discardNotification(root.entry.notificationId)
    }

    opacity: swipe.fade
    transform: Translate { x: swipe.offset }
    // `swept`: the whole list goes at once after this, so the card only slides off.
    property bool swept: false
    function leave(swept: bool): void { root.swept = swept ?? false; swipe.leave() }
    NSwipe { id: swipe; onSwiped: if (!root.swept) root.drop() }

    // The cards under a folded group: only the lip that looks out, since the glass would show the rest.
    Item {
        visible: root.more > 0
        x: NihilStyle.s(14)
        width: parent.width - x * 2
        anchors.bottom: parent.bottom
        height: Math.max(0, root.lip - NihilStyle.s(1))
        clip: true
        Rectangle {
            width: parent.width
            anchors.bottom: parent.bottom
            height: NihilStyle.s(40)
            radius: NihilStyle.radiusCard
            color: NihilStyle.fillHover
        }
    }
    Rectangle {
        anchors.fill: parent
        anchors.bottomMargin: root.lip
        radius: NihilStyle.radiusCard
        color: root.containsMouse || drop.containsMouse || root.activeFocus ? NihilStyle.fillHover : NihilStyle.fill
        Behavior on color { ColorAnimation { duration: NihilStyle.durationShort } }
    }
    NAppIcon {
        id: mark
        x: NihilStyle.s(12)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -root.lip / 2
        appId: root.entry?.appIcon || root.entry?.appName || ""
        label: root.entry?.appName || root.entry?.appIcon || ""
        size: NihilStyle.s(32)
    }
    Column {
        id: words
        x: mark.x + mark.width + NihilStyle.s(10)
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -root.lip / 2
        width: parent.width - x - NihilStyle.s(12)
        spacing: NihilStyle.s(1)
        Item {
            width: parent.width
            height: title.implicitHeight
            NText {
                id: title
                width: parent.width - time.implicitWidth - NihilStyle.spacing
                text: root.entry?.summary || root.entry?.appName || ""
                font.pixelSize: NihilStyle.textSmall
                font.weight: Font.DemiBold
                color: root.critical ? NihilStyle.danger : NihilStyle.text
            }
            NText {
                id: time
                anchors.right: parent.right
                text: root.when(root.entry?.time ?? Date.now())
                font.pixelSize: NihilStyle.textCaption
                color: NihilStyle.textTertiary
            }
        }
        NText {
            width: parent.width - NihilStyle.s(26)
            visible: text.length > 0
            text: root.body
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: root.more > 0 ? 1 : 2
            font.pixelSize: NihilStyle.textCaption
            color: NihilStyle.textSecondary
        }
        NText {
            width: parent.width - NihilStyle.s(26)
            visible: root.more > 0
            text: Translation.tr("%1 more from %2").arg(root.more).arg(root.groupName)
            font.pixelSize: NihilStyle.textCaption
            font.weight: Font.Medium
            color: NihilStyle.accent
        }
    }
    NButton {
        id: drop
        anchors.right: parent.right
        anchors.rightMargin: NihilStyle.s(6)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: NihilStyle.s(6) + root.lip
        width: NihilStyle.s(26)
        height: width
        radius: width / 2
        opacity: root.containsMouse || drop.containsMouse || root.activeFocus ? 1 : 0
        icon: "close"
        iconSize: NihilStyle.s(14)
        activeFocusOnTab: false
        Accessible.name: root.more > 0 ? Translation.tr("Dismiss all") : Translation.tr("Dismiss")
        onClicked: root.leave(false)
    }
    NFocusRing { round: NihilStyle.radiusCard }
}
