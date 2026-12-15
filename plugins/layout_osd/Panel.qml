pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common

// The new typing language, in the middle of the focused screen, for a moment after the layout switches.
Scope {
    id: root

    readonly property var names: NiriService.keyboardLayoutNames ?? []
    readonly property int index: NiriService.currentKeyboardLayoutIndex
    readonly property string name: String(root.names[root.index] ?? "")
    readonly property string mark: {
        const n = root.name.toLowerCase()
        if (n.startsWith("arabic")) return "ع"
        if (n.startsWith("english")) return "EN"
        return root.name.replace(/\(.*\)/, "").trim().slice(0, 2).toUpperCase()
    }

    property bool shown: false
    // The layout list arrives while the shell starts; nothing shows for that.
    property bool ready: false
    Timer { interval: 2000; running: true; onTriggered: root.ready = true }
    Timer { id: hide; interval: 900; onTriggered: root.shown = false }

    onIndexChanged: {
        if (!root.ready || !NiriService.hasMultipleKeyboardLayouts || GameMode.suppressNiriToast) return
        root.shown = true
        hide.restart()
    }

    PanelWindow {
        id: win
        screen: GlobalStates.focusedScreen
        visible: root.shown || card.opacity > 0
        color: "transparent"
        implicitWidth: 260
        implicitHeight: 200
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "inir:layout-osd"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        mask: Region {}

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: 200
            height: 160
            radius: 32
            color: Appearance.colors.colLayer1
            border.width: 1
            border.color: Qt.alpha(Appearance.colors.colOnLayer1, 0.08)
            opacity: root.shown ? 1 : 0
            scale: root.shown ? 1 : 0.9
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }

            Column {
                anchors.centerIn: parent
                spacing: 6
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.mark
                    color: Appearance.colors.colPrimary
                    font.family: Appearance.font.family.title
                    font.pixelSize: 64
                    font.weight: Font.DemiBold
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.name
                    color: Appearance.colors.colOnLayer1
                    font.family: Appearance.font.family.main
                    font.pixelSize: 15
                }
            }
        }
    }
}
