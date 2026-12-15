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
    // On its way out: a key or the cross sends it off as a swipe would, and nothing calls it back.
    readonly property bool leaving: settle.running && settle.leaves
    function leave(): void {
        if (root.leaving) return
        settle.leaves = true
        settle.to = (root.offset < 0 ? -1 : 1) * root.span * 1.1
        settle.restart()
    }

    enabled: Config.options?.touch?.swipeNotifications ?? true
    target: null
    yAxis.enabled: false
    grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
    onActiveTranslationChanged: if (root.active && !root.leaving) { root.offset = root.activeTranslation.x }
    onActiveChanged: {
        if (root.active) { if (!root.leaving) settle.stop(); return }
        if (root.leaving) return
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
        duration: settle.leaves ? Math.round(NihilStyle.durationMedium * 0.7) : NihilStyle.durationMedium
        easing.type: Easing.OutCubic
        onFinished: if (leaves) root.swiped()
    }
}
