import QtQuick
import qs.services
import qs.modules.common
import qs.modules.nihil.style

// The head of an unfolded group: whose it is and how many. A tap folds it, the cross or a swipe lets them all go.
MouseArea {
    id: root

    required property var entry
    property int count: 0
    property string groupName: root.entry?.appName ?? ""
    signal folded()
    signal dropped()
    function drop(): void { root.dropped() }

    height: NihilStyle.s(36)
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    activeFocusOnTab: true
    Keys.onSpacePressed: root.folded()
    Keys.onReturnPressed: root.folded()
    Accessible.role: Accessible.Button
    Accessible.name: root.groupName
    onClicked: root.folded()

    opacity: swipe.fade
    transform: Translate { x: swipe.offset }
    // `swept`: the whole list goes at once after this, so the card only slides off.
    property bool swept: false
    function leave(swept: bool): void { root.swept = swept ?? false; swipe.leave() }
    NSwipe { id: swipe; onSwiped: if (!root.swept) root.drop() }

    NAppIcon {
        id: mark
        x: NihilStyle.s(12)
        anchors.verticalCenter: parent.verticalCenter
        appId: root.entry?.appIcon || root.entry?.appName || ""
        label: root.entry?.appName || root.entry?.appIcon || ""
        size: NihilStyle.s(20)
    }
    NText {
        anchors.left: mark.right
        anchors.leftMargin: NihilStyle.s(10)
        anchors.right: fold.left
        anchors.verticalCenter: parent.verticalCenter
        text: `${root.groupName}  ${root.count}`
        font.pixelSize: NihilStyle.textSmall
        font.weight: Font.DemiBold
        color: NihilStyle.textSecondary
    }
    NIcon {
        id: fold
        anchors.right: cross.left
        anchors.rightMargin: NihilStyle.s(8)
        anchors.verticalCenter: parent.verticalCenter
        text: "expand_less"
        size: NihilStyle.s(16)
        color: NihilStyle.textSecondary
    }
    NButton {
        id: cross
        anchors.right: parent.right
        anchors.rightMargin: NihilStyle.s(6)
        anchors.verticalCenter: parent.verticalCenter
        width: NihilStyle.s(26)
        height: width
        icon: "close"
        iconSize: NihilStyle.s(14)
        activeFocusOnTab: false
        Accessible.name: Translation.tr("Dismiss all")
        onClicked: root.leave(false)
    }
    NFocusRing { round: NihilStyle.radiusCard }
}
