pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// CPU and SSD temperature and fan speed, and a quiet or stopped fan on ThinkPads (thermals.fan). A fixed level is set
// only through the power helper with the thinkpad_acpi watchdog armed, renewed here; if the shell stops, the firmware
// takes the fan back. At hotC it goes back to auto until the CPU is below coolC.
Singleton {
    id: root

    readonly property string helperPath: "/usr/local/libexec/inir-power-limits"
    readonly property int hotC: root.mode === "off" ? 60 : 75
    readonly property int coolC: root.mode === "off" ? 50 : 65

    property bool helperInstalled: false
    property bool fanControl: false // thinkpad_acpi loaded with fan_control=1
    property string _cpuPath: ""
    property string _ssdPath: ""
    property string _fanPath: ""

    property real cpuC: -1
    property real ssdC: -1
    property int fanRpm: -1
    property string fanLevel: ""

    readonly property var modes: ["auto", "quiet", "off"]
    readonly property string mode: {
        const m = Config.options?.thermals?.fan ?? "auto"
        return root.modes.includes(m) ? m : "auto"
    }
    readonly property bool fanAvailable: root.helperInstalled && root.fanControl
    property string applied: "auto"
    property bool hot: false

    // Panels that show the readings ask for faster updates while they are open.
    property int watchers: 0

    /// Temperatures and fan; a quiet or stopped fan on ThinkPads with thinkpad_acpi fan_control=1.
    IpcHandler {
        target: "thermals"

        /// Print the CPU and SSD temperature, the fan speed and the fan mode
        function status(): string {
            const t = v => v >= 0 ? `${Math.round(v)}°C` : "?"
            const mode = root.mode === "auto" ? "auto"
                : !root.fanAvailable ? `${root.mode} unavailable: needs the power helper and fan_control=1`
                : root.hot ? `${root.mode}, on auto until below ${root.coolC}°C` : root.mode
            return `cpu ${t(root.cpuC)}, ssd ${t(root.ssdC)}, fan ${root.fanRpm >= 0 ? root.fanRpm + " rpm" : "?"} (${mode})`
        }
        /// Set the fan to `auto`, `quiet` (a low fixed speed) or `off`; the last two go back to auto when the CPU is hot
        function fan(mode: string): string {
            const m = String(mode ?? "").trim().toLowerCase()
            if (!root.modes.includes(m)) return "use auto, quiet or off"
            Config.setNestedValue("thermals.fan", m)
            return m === "auto" || root.fanAvailable ? m : `${m}, but unavailable: needs the power helper and fan_control=1`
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
        interval: root.watchers > 0 ? 3000 : root.mode !== "auto" ? 5000 : 60000
        repeat: true
        running: root._cpuPath.length > 0 || root._fanPath.length > 0
        onTriggered: root.read()
    }

    // ─── Fan ───
    onModeChanged: {
        root.hot = root.cpuC >= root.hotC
        root._applyFan()
    }
    onFanAvailableChanged: root._applyFan()

    function _checkHeat(): void {
        if (root.cpuC >= root.hotC) root.hot = true
        else if (root.cpuC < root.coolC) root.hot = false
        root._applyFan()
    }
    function _applyFan(): void {
        const target = root.fanAvailable && root.cpuC >= 0 && !root.hot ? root.mode : "auto"
        if (target === root.applied) return
        root.applied = target
        root._setFan(target)
    }
    // Sets the level again as well as the watchdog (60 s for off): a resume from sleep puts the fan on auto.
    Timer {
        interval: 25000
        repeat: true
        running: root.applied !== "auto"
        onTriggered: root._setFan(root.applied)
    }

    property string _next: ""
    function _setFan(level: string): void {
        if (fanWriter.running) { root._next = level; return }
        fanWriter.command = ["pkexec", root.helperPath, "fan", level]
        fanWriter.running = true
    }
    Process {
        id: fanWriter
        onExited: code => {
            // 3: the helper found the CPU too hot to stop the fan and left it on auto.
            if (code === 3) { root.hot = true; root.applied = "auto" }
            else if (code !== 0) console.warn(`[Thermals] fan ${fanWriter.command[3]} failed (exit ${code})`)
            const next = root._next
            root._next = ""
            if (next.length > 0) root._setFan(next)
            else root.read()
        }
    }
}
