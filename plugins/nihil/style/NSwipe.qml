import QtQuick
import qs.modules.common
import qs.modules.nihil.style

// A sideways swipe, by finger or by a held pointer, that sends its card off and lets it go. Short of the way it springs
// back. The card wears `offset` and `fade`.
DragHandler {
    id: root

    property real offset: 0
    readonly property real span: Math.max(1, root.parent?.width ?? 1)
    readonly property real fade: Math.max(0, 1 - Math.abs(root.offset) / root.span)
    signal swiped()

    enabled: Config.options?.touch?.swipeNotifications ?? true
    target: null
    yAxis.enabled: false
    grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
    onActiveTranslationChanged: if (root.active) { settle.stop(); root.offset = root.activeTranslation.x }
    onActiveChanged: {
        if (root.active) return
        const speed = root.centroid.velocity.x
        const away = Math.abs(root.offset) > root.span * 0.35
            || (Math.abs(root.offset) > NihilStyle.s(30) && Math.abs(speed) > 600 && Math.sign(speed) === Math.sign(root.offset))
        settle.leaves = away
        settle.to = away ? Math.sign(root.offset) * root.span * 1.1 : 0
        settle.restart()
    }
    readonly property NumberAnimation settle: NumberAnimation {
        property bool leaves: false
        target: root
        property: "offset"
        duration: NihilStyle.durationMedium
        easing.type: Easing.OutCubic
        onFinished: if (leaves) root.swiped()
    }
}
