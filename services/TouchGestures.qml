pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common

// Swipes on a touchscreen, read by lisgd: several fingers anywhere, or one finger in from a screen edge (config
// touch.gestures). Pinches of three fingers or more are read by scripts/touch/inir-pinch. Niri's own gestures cover the
// touchpad only.
Singleton {
    id: root

    property string device: "" // the touchscreen's event node, empty without one
    property bool installed: false
    readonly property bool available: root.device.length > 0
    readonly property var options: Config.options?.touch?.gestures
    readonly property bool running: daemon.running
    property string lastAction: ""

    // Finger direction for lisgd, the edge it starts from, and the config key holding its action.
    readonly property var swipes: [
        { key: "swipeLeft", way: "RL", edge: "*" }, { key: "swipeRight", way: "LR", edge: "*" },
        { key: "swipeUp", way: "DU", edge: "*" }, { key: "swipeDown", way: "UD", edge: "*" },
        { key: "edgeTop", way: "UD", edge: "T", keys: root.topKeys }, { key: "edgeBottom", way: "DU", edge: "B" },
        { key: "edgeLeft", way: "LR", edge: "L" }, { key: "edgeRight", way: "RL", edge: "R" }
    ]
    // The top edge has three parts. lisgd does not say where along it a finger came in: the pinch reader does.
    readonly property var topKeys: ["edgeTopLeft", "edgeTop", "edgeTopRight"]
    property int _topPart: 1
    function _acts(key: string): bool { return Object.keys(root.actions).includes(String(root.options?.[key] ?? "none")) }
    readonly property var actions: ({
        windowNext: () => NiriService.focusColumnRight(),
        windowPrevious: () => NiriService.focusColumnLeft(),
        workspaceNext: () => NiriService.focusWorkspaceDown(),
        workspacePrevious: () => NiriService.focusWorkspaceUp(),
        // A family's hot edge may have toggled it as the finger came down: then the swipe leaves it be.
        overview: () => {
            if (!root._pinched && Date.now() - root._overviewAt <= 1500) return
            GlobalStates.allWindowsOpen = false
            root._toggledAt = Date.now()
            root._shell(["taskview", "toggle"])
        },
        allWindows: () => GlobalStates.allWindowsOpen = !GlobalStates.allWindowsOpen,
        launcher: () => root._shell(["overview", "toggle"]),
        dashboard: () => root._shell(["dashboard", "toggle"]),
        controls: () => root._shell(["controlPanel", "toggle"]),
        keyboard: () => root._shell(["osk", "toggle"])
    })
    property real _overviewAt: 0
    property real _toggledAt: 0
    Connections {
        target: NiriService
        function onInOverviewChanged(): void { if (Date.now() - root._toggledAt > 1000) root._overviewAt = Date.now() }
    }
    function _shell(command: var): void {
        Quickshell.execDetached([Quickshell.shellPath("scripts/inir")].concat(command))
    }
    function run(action: string): void {
        if (!Object.keys(root.actions).includes(action)) return
        root.lastAction = action
        root.actions[action]()
    }

    readonly property var command: {
        const o = root.options, screen = Quickshell.screens.find(s => s.name.startsWith("eDP")) ?? Quickshell.screens[0]
        if (!root.available || !root.installed || !(o?.enable ?? true) || !Config.ready || !screen) return []
        const reach = ({ short: 60, medium: 110, long: 190 })[o?.distance] ?? 110
        const args = ["lisgd", "-d", root.device, "-w", String(screen.width), "-h", String(screen.height), "-t", String(reach), "-r", "30"]
        let any = false
        for (const s of root.swipes) {
            if (!(s.keys ?? [s.key]).some(key => root._acts(key))) continue
            any = true
            args.push("-g", `${s.edge === "*" ? o?.fingers ?? 3 : 1},${s.way},${s.edge},*,R,echo ${s.key}`)
        }
        return any ? args : []
    }
    onCommandChanged: { daemon.running = false; start.restart() }
    Timer {
        id: start
        interval: 400
        onTriggered: {
            if (root.command.length === 0) return
            daemon.command = root.command
            daemon.running = true
        }
    }
    function _swipe(key: string): void {
        root.run(String(root.options?.[key === "edgeTop" ? root.topKeys[root._topPart] : key] ?? "none"))
    }
    Process {
        id: daemon
        // A pinch can look like a swipe of some of its fingers: it has been answered already.
        stdout: SplitParser { onRead: line => { if (!root._pinched && Date.now() - root._pinchedAt > 300) root._swipe(String(line).trim()) } }
        // The screen left (undocked, suspended) or lisgd failed: look for it again, not in a hurry.
        onExited: if (root.command.length > 0 && !start.running) again.restart()
    }
    Timer { id: again; interval: 5000; onTriggered: root.detect() }

    // ─── Pinches ───
    property bool _pinched: false // from the moment one is recognised until its fingers are lifted
    property real _pinchedAt: 0
    readonly property var pinchCommand: {
        const o = root.options
        if (!root.available || !(o?.enable ?? true) || !Config.ready) return []
        if (!["pinch3", "pinch4", "pinch5", "spread"].concat(root.topKeys).some(key => root._acts(key))) return []
        return [Quickshell.shellPath("scripts/touch/inir-pinch"), root.device, o?.distance ?? "medium"]
    }
    onPinchCommandChanged: { pincher.running = false; startPinch.restart() }
    Timer {
        id: startPinch
        interval: 400
        onTriggered: {
            if (root.pinchCommand.length === 0) return
            pincher.command = root.pinchCommand
            pincher.running = true
        }
    }
    function _pinch(line: string): void {
        const [way, count] = line.split(" ")
        if (way === "top") { root._topPart = Math.max(0, Math.min(2, Math.floor(Number(count) * 3 / 100))); return }
        if (way === "end") { root._pinched = false; root._pinchedAt = Date.now(); return }
        root._pinched = true
        root.run(String((way === "out" ? root.options?.spread : root.options?.[`pinch${Math.min(5, Number(count))}`]) ?? "none"))
    }
    Process {
        id: pincher
        stdout: SplitParser { onRead: line => root._pinch(String(line).trim()) }
        onExited: {
            root._pinched = false
            if (root.pinchCommand.length > 0 && !startPinch.running) again.restart()
        }
    }

    Component.onCompleted: root.detect()
    function detect(): void { finder.running = true }
    Process {
        id: finder
        command: ["sh", "-c", "command -v lisgd >/dev/null && echo lisgd; for d in /dev/input/event*; do "
            + "udevadm info -q property -n \"$d\" 2>/dev/null | grep -q '^ID_INPUT_TOUCHSCREEN=1' && [ -r \"$d\" ] && echo \"$d\" && break; done; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = String(text ?? "").split("\n")
                root.installed = lines.includes("lisgd")
                root.device = lines.find(l => l.startsWith("/dev/")) ?? ""
                if (root.command.length > 0 && !daemon.running) start.restart()
                if (root.pinchCommand.length > 0 && !pincher.running) startPinch.restart()
            }
        }
    }

    /// Touchscreen swipes and pinches: several fingers anywhere, one finger from an edge.
    IpcHandler {
        target: "touch"

        /// Print the touchscreen, whether swipes are read and the last action
        function status(): string {
            if (!root.available) return "no touchscreen"
            return `touchscreen ${root.device}, swipes ${!root.installed ? "need lisgd" : daemon.running ? "on" : "off"}, pinches ${pincher.running ? "on" : "off"}` + (root.lastAction ? `, last ${root.lastAction}` : "")
        }
        /// Look for a touchscreen again
        function rescan(): void { root.detect() }
    }
}
