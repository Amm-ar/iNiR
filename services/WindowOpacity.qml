pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// See-through windows on Niri: scripts/niri/inir-window-opacity rewrites one window rule and Niri reloads it.
Singleton {
    id: root

    readonly property bool available: CompositorService.isNiri
    property bool on: false
    property real value: 0.9
    property string scope: "unfocused"

    function run(args: var): void {
        if (!root.available) return
        tool.command = [Quickshell.shellPath("scripts/niri/inir-window-opacity"), ...args]
        tool.running = true
    }
    Process {
        id: tool
        stdout: StdioCollector {
            onStreamFinished: {
                const [state, percent, scope] = text.trim().split(" ")
                if (!scope) return
                root.on = state === "on"
                root.value = parseInt(percent) / 100
                root.scope = scope
            }
        }
    }
    // The compositor is known a moment after start.
    Component.onCompleted: root.run(["status"])
    onAvailableChanged: root.run(["status"])

    IpcHandler {
        target: "opacity"
        /// How see-through windows are: on|off, how opaque, and for which windows
        function status(): string { return `${root.on ? "on" : "off"} ${Math.round(root.value * 100)}% ${root.scope}` }
        /// 5% more opaque
        function more(): void { root.run(["more"]) }
        /// 5% more see-through
        function less(): void { root.run(["less"]) }
        /// An exact opacity, 0.5 to 1 (or 50% to 100%)
        function set(value: string): void { root.run(["set", value]) }
        /// Turn see-through windows on or off, keeping the value
        function toggle(): void { root.run(["toggle"]) }
        /// Every window see-through, focused or not
        function all(): void { root.run(["all"]) }
        /// Only windows without focus see-through
        function unfocused(): void { root.run(["unfocused"]) }
    }
}
