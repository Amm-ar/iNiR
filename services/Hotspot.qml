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
                root.links = s.links
                root.channel = s.channel
                root.guardInstalled = s.guard
                if (!root.managed) root.clients = s.clients
                root.source = s.source
                root.wifi = s.wifi
                root.overWifi = s.overWifi
                root._watch()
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

    // ─── The devices on it ───
    // scripts/network/inir-hotspot-guard, as root, counts what each one uses and keeps the limits. A device is its Wi-Fi
    // address: phones make one up per network and keep it, so askFirst covers the ones that come back with another.
    readonly property string guardPath: "/usr/local/libexec/inir-hotspot-guard"
    property bool guardInstalled: false
    property bool managed: false
    property bool paused: false       // everyone stays joined without internet
    property bool askFirst: false     // a device not seen before waits for a yes
    property var links: ({})          // address → how it is connected, from the last status
    property string channel: ""
    property var devices: []          // joined, or with a rule of their own
    readonly property var macs: root.devices.map(d => d.mac)
    readonly property var dataChoices: [0, 100e6, 500e6, 1e9, 2e9, 5e9]
    readonly property var moreChoices: [100e6, 500e6, 1e9]   // to add to a limit in one tap
    readonly property var timeChoices: [0, 900, 1800, 3600, 7200, 14400]

    function device(which: string): var {
        const w = which.trim().toLowerCase()
        return root.devices.find(d => d.mac === w) ?? root.devices.find(d => root.nameOf(d).toLowerCase() === w) ?? null
    }
    function nameOf(d: var): string { return d?.name || d?.host || Translation.tr("Device %1").arg(String(d?.mac ?? "").slice(-5).toUpperCase()) }
    function amount(bytes: real): string {
        return bytes >= 1e9 ? Translation.tr("%1 GB").arg(Number((bytes / 1e9).toFixed(bytes % 1e9 === 0 ? 0 : 2)))
            : Translation.tr("%1 MB").arg(Number((bytes / 1e6).toFixed(bytes > 0 && bytes < 10e6 ? 1 : 0)))
    }
    function span(seconds: real): string {
        const m = Math.floor(seconds / 60), h = Math.floor(m / 60)
        return h === 0 ? Translation.tr("%1 min").arg(m) : m % 60 === 0 ? Translation.tr("%1 h").arg(h) : Translation.tr("%1 h %2 min").arg(h).arg(m % 60)
    }
    function usageOf(d: var): string {
        const data = root.amount(d.up + d.down), time = root.span(d.seconds)
        return (d.limitBytes > 0 ? Translation.tr("%1 of %2").arg(data).arg(root.amount(d.limitBytes)) : data) + " · "
            + (d.limitSeconds > 0 ? Translation.tr("%1 of %2").arg(time).arg(root.span(d.limitSeconds)) : time)
    }
    // Why it has no internet, or "" when it has.
    function stateOf(d: var): string {
        return d.blocked ? Translation.tr("Kept out") : d.waiting ? Translation.tr("Waiting for your yes") : d.hold ? Translation.tr("On hold")
            : d.over === "data" ? Translation.tr("Data used up") : d.over === "time" ? Translation.tr("Time used up")
            : root.paused ? Translation.tr("Paused") : d.joined ? "" : Translation.tr("Not here")
    }
    function glyphOf(d: var): string {
        return d.blocked ? "block" : d.waiting ? "front_hand" : d.over ? "hourglass_disabled" : d.hold || root.paused ? "pause_circle" : "devices"
    }

    // All there is to know about one, as rows: what it is, its value, and whether it is worth copying.
    function infoOf(d: var): var {
        const link = root.links[d.mac] ?? null, signal = link?.signal || d.signal
        // The second lowest bit of the first byte marks an address the device made up.
        const made = (parseInt(d.mac.slice(0, 2), 16) & 2) !== 0
        return [
            { label: Translation.tr("Status"), value: root.stateOf(d) || Translation.tr("Online") },
            { label: Translation.tr("IP address"), value: d.ip || link?.ip || "", copy: true },
            { label: Translation.tr("MAC address"), value: d.mac.toUpperCase(), copy: true },
            { label: Translation.tr("Address type"), value: made ? Translation.tr("Private, made for this network") : Translation.tr("The device's own") },
            { label: Translation.tr("Name it sent"), value: d.host || Translation.tr("None") },
            { label: Translation.tr("Downloaded"), value: root.amount(d.down) },
            { label: Translation.tr("Uploaded"), value: root.amount(d.up) },
            { label: Translation.tr("Data"), value: root.amount(d.up + d.down) + (d.limitBytes > 0 ? " / " + root.amount(d.limitBytes) : "") },
            { label: Translation.tr("Time online"), value: root.span(d.seconds) + (d.limitSeconds > 0 ? " / " + root.span(d.limitSeconds) : "") },
            { label: Translation.tr("Joined"), value: d.joined && link ? Translation.tr("%1 ago").arg(root.span(link.since)) : "" },
            { label: Translation.tr("Signal"), value: d.joined && signal < 0 ? `${signal >= -60 ? Translation.tr("Strong") : signal >= -72 ? Translation.tr("Good") : Translation.tr("Weak")} (${signal} dBm)` : "" },
            { label: Translation.tr("Link speed"), value: d.joined && link?.speed > 0 ? Translation.tr("%1 Mbit/s").arg(Math.round(link.speed)) : "" },
            { label: Translation.tr("Channel"), value: d.joined ? root.channel : "" }
        ].filter(row => row.value.length > 0)
    }

    function pause(on: bool): void { root._order({ do: "pause", on: on }) }
    function ask(on: bool): void { root._order({ do: "ask", on: on }) }
    function hold(mac: string, on: bool): void { root._order({ do: "hold", mac: mac, on: on }) }
    // A phone joins again by itself within seconds, so a disconnected one is kept out until allow().
    function disconnect(mac: string): void { root._order({ do: "block", mac: mac, on: true }) }
    function allow(mac: string): void { root._order({ do: "allow", mac: mac }) }
    function limit(mac: string, bytes: real, seconds: real, daily: bool): void {
        root._order({ do: "limit", mac: mac, bytes: Math.round(bytes), seconds: Math.round(seconds), daily: daily })
    }
    function addData(d: var, bytes: real): void { if (d.limitBytes > 0) root.limit(d.mac, d.limitBytes + bytes, d.limitSeconds, d.daily) }
    function startOver(mac: string): void { root._order({ do: "reset", mac: mac }) }
    function nickname(mac: string, name: string): void { root._order({ do: "rename", mac: mac, name: name }) }
    function _order(order: var): void { if (guard.running) guard.write(JSON.stringify(order) + "\n") }

    property int _tries: 0
    onOnChanged: root._tries = 0
    function _watch(): void {
        if (!root.on || !root.guardInstalled || guard.running || again.running || root._tries >= 5) return
        root._tries++
        guard.running = true
    }
    Timer { id: again; interval: 5000; onTriggered: root.refresh() }
    // It belongs to root, so it is never stopped from here: it leaves when the hotspot does or its input closes.
    Process {
        id: guard
        command: ["pkexec", root.guardPath]
        stdinEnabled: true
        stdout: SplitParser { onRead: line => root._heard(line) }
        stderr: StdioCollector { id: guardError }
        onExited: code => {
            root.managed = false
            root.paused = false
            root.devices = []
            if (code !== 0) console.warn("[Hotspot] " + String(guardError.text ?? "").trim().split("\n").pop())
            again.restart()
        }
    }
    function _heard(line: string): void {
        let s
        try { s = JSON.parse(line) } catch (_) { return }
        const before = {}, first = !root.managed
        for (const d of root.devices) before[d.mac] = d
        s.devices.sort((a, b) => b.joined - a.joined || root.nameOf(a).localeCompare(root.nameOf(b)))
        root.paused = s.paused
        root.askFirst = s.ask
        root.devices = s.devices
        root.clients = s.devices.filter(d => d.joined).length
        root.managed = true
        root._tries = 0
        if (first) return
        for (const d of s.devices) {
            if (d.joined && d.over && before[d.mac] && !before[d.mac].over) {
                const again = [Translation.tr("Start over"), "again", ""]
                root._tell(d, Translation.tr("Used up its %1").arg(d.over === "data" ? root.amount(d.limitBytes) : root.span(d.limitSeconds)),
                    d.over === "data" ? [["+" + root.amount(root.moreChoices[0]), "add", String(root.moreChoices[0] / 1e6)], again] : [again])
            }
            if (d.joined && d.waiting && !before[d.mac]?.waiting)
                root._tell(d, Translation.tr("Wants to use your hotspot"), [[Translation.tr("Allow"), "allow", ""]])
        }
    }
    // choices: [[what the button says, the hotspot command it runs, its argument]], one or two.
    function _tell(d: var, text: string, choices: var): void {
        const [one, two] = [choices[0], choices[1] ?? ["", "", ""]]
        // Waits for the click, so it lives outside the shell; the name is an argument, never shell text.
        Quickshell.execDetached(["sh", "-c",
            "app=$1 name=$2 text=$3 inir=$4 mac=$5; shift 5; one=$1 two=$4; "
            + "a=$(notify-send -a \"$app\" -i network-wireless-hotspot -A one=\"$one\" ${two:+-A two=\"$two\"} -- \"$name\" \"$text\"); "
            + "case $a in one) exec \"$inir\" hotspot \"$2\" \"$mac\" ${3:+\"$3\"} ;; two) exec \"$inir\" hotspot \"$5\" \"$mac\" ${6:+\"$6\"} ;; esac",
            "hotspot", Translation.tr("Hotspot"), root.nameOf(d), text, Quickshell.shellPath("scripts/inir"), d.mac, ...one, ...two])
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

    function _each(which: string, act: var): string {
        if (!root.managed) return !root.on ? "the hotspot is off" : root.guardInstalled ? "not ready yet" : "devices are not managed: run ./setup install"
        const d = root.device(which)
        if (!d) return "no such device; see: inir hotspot devices"
        act(d)
        return "ok"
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
                : root.on ? `on, ${root.ssid}, ${root.clients} devices, sharing ${root.source || "no internet"}${root.paused ? ", paused" : ""}` : "off"
        }
        /// List the devices: address, name, use and state
        function devices(): string {
            return root.managed ? root.devices.map(d => `${d.mac}  ${root.nameOf(d)}  ${root.usageOf(d)}  ${root.stateOf(d) || "online"}`).join("\n") || "no devices" : root._each("", () => {})
        }
        /// Everything about one device: addresses, data, time, signal and speed
        function info(device: string): string {
            let out = ""
            const said = root._each(device, d => { out = root.infoOf(d).map(row => `${row.label}: ${row.value}`).join("\n") })
            return out || said
        }
        /// Pause the internet for everyone, who stay joined; again to resume
        function pause(): string {
            if (!root.managed) return root._each("", () => {})
            const on = !root.paused
            root.pause(on)
            return on ? "paused" : "resumed"
        }
        /// Take the internet from one device, by name or address; it stays joined
        function hold(device: string): string { return root._each(device, d => root.hold(d.mac, true)) }
        /// Disconnect a device and keep it out
        function disconnect(device: string): string { return root._each(device, d => root.disconnect(d.mac)) }
        /// Let a held, waiting or kept out device back
        function allow(device: string): string { return root._each(device, d => root.allow(d.mac)) }
        /// Limit a device to an amount of MB and minutes, 0 for none
        function limit(device: string, mb: int, minutes: int): string { return root._each(device, d => root.limit(d.mac, mb * 1e6, minutes * 60, d.daily)) }
        /// Add MB to a device's data limit
        function add(device: string, mb: int): string {
            let limited = true
            const said = root._each(device, d => { limited = d.limitBytes > 0; root.addData(d, Math.max(0, mb) * 1e6) })
            return limited ? said : "it has no data limit"
        }
        /// Count a device's data and time from zero again
        function again(device: string): string { return root._each(device, d => root.startOver(d.mac)) }
    }
}
