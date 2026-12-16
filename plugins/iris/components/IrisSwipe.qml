import QtQuick
import qs.modules.common
import qs.modules.iris.style

// A sideways swipe, by finger or by a held pointer, that sends its row off and lets it go. Short of the way it springs
// back. The row wears `offset` and `fade`.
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
    onActiveTranslationChanged: if (root.active && !(settle.running && settle.leaves)) root.offset = root.activeTranslation.x
    onActiveChanged: {
        if (settle.running && settle.leaves) return
        if (root.active) { settle.stop(); return }
        const speed = root.centroid.velocity.x
        settle.leaves = Math.abs(root.offset) > root.span * 0.35
            || (Math.abs(root.offset) > 30 * IrisStyle.density && Math.abs(speed) > 600 && Math.sign(speed) === Math.sign(root.offset))
        settle.to = settle.leaves ? Math.sign(root.offset) * root.span * 1.1 : 0
        settle.restart()
    }
    readonly property NumberAnimation settle: NumberAnimation {
        property bool leaves: false
        target: root
        property: "offset"
        duration: IrisStyle.duration(180)
        easing.type: Easing.OutCubic
        onFinished: if (leaves) root.swiped()
    }
}
