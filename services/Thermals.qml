pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// CPU and SSD temperature and fan speed, and a quiet fan on ThinkPads (thermals.quietFan). The fixed fan level is
// set only through the power helper with the thinkpad_acpi watchdog armed, renewed here; if the shell stops, the
// firmware takes the fan back. Above hotC it goes back to auto until the CPU is below coolC.
Singleton {
    id: root

    readonly property string helperPath: "/usr/local/libexec/inir-power-limits"
    readonly property int hotC: 75
    readonly property int coolC: 65

    property bool helperInstalled: false
    property bool fanControl: false // thinkpad_acpi loaded with fan_control=1
    property string _cpuPath: ""
    property string _ssdPath: ""
    property string _fanPath: ""

    property real cpuC: -1
    property real ssdC: -1
    property int fanRpm: -1
    property string fanLevel: ""

    readonly property bool quietWanted: Config.options?.thermals?.quietFan ?? false
    readonly property bool quietAvailable: root.helperInstalled && root.fanControl
    property bool quietApplied: false
    property bool hot: false

    // Panels that show the readings ask for faster updates while they are open.
    property int watchers: 0

    /// Temperatures and fan; a quiet fan on ThinkPads with thinkpad_acpi fan_control=1.
    IpcHandler {
        target: "thermals"

        /// Print the CPU and SSD temperature, the fan speed and whether the quiet fan is on
        function status(): string {
            const t = v => v >= 0 ? `${Math.round(v)}°C` : "?"
            const mode = !root.quietWanted ? "auto"
                : !root.quietAvailable ? "quiet unavailable (needs the power helper and fan_control=1)"
                : root.hot ? "quiet, on auto while hot" : "quiet"
            return `cpu ${t(root.cpuC)}, ssd ${t(root.ssdC)}, fan ${root.fanRpm >= 0 ? root.fanRpm + " rpm" : "?"} (${mode})`
        }
        /// Quiet fan: `on`, `off` or `toggle`
        function quiet(state: string): string {
            const s = String(state ?? "").trim().toLowerCase()
            const want = s === "toggle" ? !root.quietWanted : s === "on" ? true : s === "off" ? false : null
            if (want === null) return "use on, off or toggle"
            Config.setNestedValue("thermals.quietFan", want)
            return want ? (root.quietAvailable ? "quiet" : "on, but unavailable: needs the power helper and fan_control=1") : "auto"
        }
    }

    Component.onCompleted: detector.running = true
    Process {
        id: detector
        command: ["/bin/sh", "-c",
            "[ -x \"$1\" ] && echo helper; grep -q '^commands:.*level' /proc/acpi/ibm/fan 2>/dev/null && echo control; " +
            "for h in /sys/class/hwmon/hwmon*; do case \"$(cat \"$h/name\" 2>/dev/null)\" in " +
            "coretemp|k10temp|zenpower) for l in \"$h\"/temp*_label; do case \"$(cat \"$l\")\" in 'Package id 0'|Tctl|Tdie) echo \"cpu=${l%_label}_input\"; break;; esac; done;; " +
            "nvme) [ -f \"$h/temp1_input\" ] && echo \"ssd=$h/temp1_input\";; " +
            "thinkpad) [ -f \"$h/fan1_input\" ] && echo \"fan=$h/fan1_input\";; esac; done; true",
            "thermals", root.helperPath]
        stdout: SplitParser {
            onRead: data => {
                const line = data.trim()
                if (line === "helper") root.helperInstalled = true
                else if (line === "control") root.fanControl = true
                else if (line.startsWith("cpu=") && !root._cpuPath) root._cpuPath = line.slice(4)
                else if (line.startsWith("ssd=") && !root._ssdPath) root._ssdPath = line.slice(4)
                else if (line.startsWith("fan=")) root._fanPath = line.slice(4)
            }
        }
        onExited: {
            root.read()
            root._applyQuiet()
        }
    }

    // ─── Readings ───
    function read(): void {
        if (reader.running) return
        reader.command = ["/bin/sh", "-c",
            "[ -n \"$1\" ] && echo \"cpu=$(cat \"$1\")\"; [ -n \"$2\" ] && echo \"ssd=$(cat \"$2\")\"; " +
            "[ -n \"$3\" ] && echo \"rpm=$(cat \"$3\")\"; [ -r /proc/acpi/ibm/fan ] && sed -n 's/^level:[[:space:]]*/level=/p' /proc/acpi/ibm/fan; true",
            "thermals", root._cpuPath, root._ssdPath, root._fanPath]
        reader.running = true
    }
    Process {
        id: reader
        stdout: SplitParser {
            onRead: data => {
                const [key, value] = data.trim().split("=")
                if (value === undefined || value.length === 0) return
                switch (key) {
                case "cpu": root.cpuC = Number(value) / 1000; break
                case "ssd": root.ssdC = Number(value) / 1000; break
                case "rpm": root.fanRpm = Number(value); break
                case "level": root.fanLevel = value; break
                }
            }
        }
        onExited: root._checkHeat()
    }
    Timer {
        interval: root.watchers > 0 ? 3000 : root.quietApplied || root.hot ? 10000 : 60000
        repeat: true
        running: root._cpuPath.length > 0 || root._fanPath.length > 0
        onTriggered: root.read()
    }

    // ─── Quiet fan ───
    onQuietWantedChanged: root._applyQuiet()
    onQuietAvailableChanged: root._applyQuiet()

    function _applyQuiet(): void {
        if (detector.running) return
        const want = root.quietWanted && root.quietAvailable && !root.hot
        if (want && !root.quietApplied) { root.quietApplied = true; root._fan("quiet") }
        else if (!want && root.quietApplied) { root.quietApplied = false; root._fan("auto") }
        if (!root.quietWanted) root.hot = false
    }
    function _checkHeat(): void {
        if (!root.quietWanted || root.cpuC < 0) return
        if (!root.hot && root.cpuC >= root.hotC) { root.hot = true; root._applyQuiet() }
        else if (root.hot && root.cpuC < root.coolC) { root.hot = false; root._applyQuiet() }
    }
    // The watchdog runs out after 120 s.
    Timer {
        interval: 60000
        repeat: true
        running: root.quietApplied
        onTriggered: root._fan("keep")
    }

    property var _queue: []
    function _fan(mode: string): void {
        root._queue = root._queue.concat([mode])
        if (!fanWriter.running) root._next()
    }
    function _next(): void {
        if (root._queue.length === 0) return
        fanWriter.command = ["pkexec", root.helperPath, "fan", root._queue[0]]
        root._queue = root._queue.slice(1)
        fanWriter.running = true
    }
    Process {
        id: fanWriter
        onExited: code => {
            if (code !== 0) console.warn(`[Thermals] fan ${fanWriter.command[3]} failed (exit ${code})`)
            root.read()
            root._next()
        }
    }
}
