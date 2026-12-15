pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Shares this computer's internet over Wi-Fi (scripts/network/inir-hotspot). Name, password and band are the ones the
// quick toggles of the other styles use: config hotspot.*.
Singleton {
    id: root

    property bool available: false
    property bool on: false
    property int clients: 0
    property string source: ""        // the connection being shared
    property string wifi: ""          // the Wi-Fi network in use, left when the hotspot starts
    property bool overWifi: false     // the internet comes over that network, so there would be nothing to share
    property string error: ""
    readonly property bool busy: actor.running
    readonly property string ssid: Config.options?.hotspot?.ssid ?? "iNiR Hotspot"
    readonly property string password: Config.options?.hotspot?.password ?? ""
    readonly property string statusText: root.busy ? (root._starting ? Translation.tr("Starting…") : Translation.tr("Stopping…"))
        : !root.on ? Translation.tr("Off")
        : root.clients === 0 ? Translation.tr("On") : root.clients === 1 ? Translation.tr("1 device") : Translation.tr("%1 devices").arg(root.clients)

    property int watchers: 0
    onWatchersChanged: if (root.watchers > 0) root.refresh()
    function refresh(): void { if (!reader.running) reader.running = true }
    Component.onCompleted: root.refresh()
    Timer {
        interval: root.watchers > 0 ? 4000 : root.on ? 15000 : 60000
        repeat: true
        running: true
        onTriggered: root.refresh()
    }

    readonly property string _helper: Quickshell.shellPath("scripts/network/inir-hotspot")
    Process {
        id: reader
        command: [root._helper, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                let s
                try { s = JSON.parse(String(text ?? "")) } catch (_) { return }
                root.available = s.available
                root.on = s.on
                root.clients = s.clients
                root.source = s.source
                root.wifi = s.wifi
                root.overWifi = s.overWifi
            }
        }
    }

    property bool _starting: false
    property string _wish: ""
    function _passphrase(): string {
        const letters = "abcdefghijkmnopqrstuvwxyz23456789"
        return Array.from({ length: 12 }, () => letters[Math.floor(Math.random() * letters.length)]).join("")
    }
    function start(): void {
        if (root.busy || !root.available) return
        if (root.password.length === 0) Config.setNestedValue("hotspot.password", root._passphrase())
        root._act(true)
    }
    function stop(): void { if (!root.busy) root._act(false) }
    function toggle(): void { if (root.on) root.stop(); else root.start() }
    function _act(on: bool): void {
        root.error = ""
        root._starting = on
        root._wish = JSON.stringify({ ssid: root.ssid, password: root.password, band: Config.options?.hotspot?.band ?? "bg" })
        actor.command = [root._helper, on ? "start" : "stop"]
        actor.running = true
    }
    // New name and password; a hotspot that is on starts again with them.
    function rename(ssid: string, password: string): void {
        Config.setNestedValue("hotspot.ssid", ssid)
        Config.setNestedValue("hotspot.password", password)
        if (root.on) root._act(true)
    }
    Process {
        id: actor
        stdinEnabled: true
        onStarted: { if (root._starting) actor.write(root._wish); actor.stdinEnabled = false }
        stderr: StdioCollector { id: actorError }
        onExited: code => {
            actor.stdinEnabled = true
            if (code !== 0) {
                root.error = String(actorError.text ?? "").trim().split("\n").pop()
                console.warn("[Hotspot] " + root.error)
            }
            root.refresh()
        }
    }

    // ─── The code a phone's camera reads ───
    property var code: []             // rows of "0110…", empty without libqrencode
    readonly property string _coded: root.watchers > 0 && root.password.length > 0 ? JSON.stringify({ ssid: root.ssid, password: root.password }) : ""
    on_CodedChanged: if (root._coded.length > 0) { drawer.running = false; draw.restart() }
    Timer { id: draw; interval: 200; onTriggered: drawer.running = true }
    Process {
        id: drawer
        command: [root._helper, "qr"]
        stdinEnabled: true
        onStarted: { drawer.write(root._coded); drawer.stdinEnabled = false }
        onExited: drawer.stdinEnabled = true
        stdout: StdioCollector { onStreamFinished: root.code = String(text ?? "").split("\n").filter(row => row.length > 0) }
    }

    /// Share this computer's internet over Wi-Fi.
    IpcHandler {
        target: "hotspot"

        /// Turn the hotspot on or off
        function toggle(): string {
            if (!root.available) return "this Wi-Fi card cannot make a hotspot"
            const on = !root.on
            root.toggle()
            return on ? "starting" : "stopping"
        }
        /// Open its page: name, password and the code to join
        function open(): void { MobileMessages.open("hotspot") }
        /// Print whether it is on, its name and how many devices joined
        function status(): string {
            return !root.available ? "this Wi-Fi card cannot make a hotspot"
                : root.on ? `on, ${root.ssid}, ${root.clients} devices, sharing ${root.source || "no internet"}` : "off"
        }
    }
}
