pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// The mobile modem: signal, carrier, data on and off, carrier profiles and SIM slots, over ModemManager and
// NetworkManager. SIM and modem numbers are never read into the shell.
Singleton {
    id: root

    readonly property string helperPath: "/usr/local/libexec/inir-sim-slot"
    property bool helperInstalled: false
    readonly property string restartPath: "/usr/local/libexec/inir-modem-restart"
    property bool restartInstalled: false

    property bool present: false
    property bool radioOn: false
    property bool lost: false       // in the machine, but ModemManager no longer lists it
    property bool recovering: false
    property string state: ""       // ModemManager: disabled, searching, registered, connected, failed…
    property bool simMissing: false
    property bool simLocked: false
    property string carrier: ""     // network in use
    property string simCarrier: ""
    property string simCode: ""     // the SIM's own carrier code, "63402"
    property bool roaming: false
    property string technology: ""  // 5G, 4G, 3G, 2G
    property int signal: 0
    property int slot: 1
    property int slotCount: 0

    property string device: ""
    property string deviceState: ""
    property string activeProfile: "" // uuid
    property var profiles: []         // { uuid, name, code, apn }
    property real receivedBytes: 0    // since the modem's interface came up
    property real sentBytes: 0

    readonly property bool connected: root.deviceState === "connected"
    readonly property bool connecting: root.deviceState.startsWith("connecting")
    readonly property bool busy: actor.running || root._actions.length > 0
    readonly property bool slotsSelectable: root.helperInstalled && root.slotCount > 1
    property string error: ""

    readonly property string materialSymbol: !root.present || !root.radioOn ? "signal_cellular_off"
        : root.simMissing ? "signal_cellular_no_sim"
        : !root.connected ? "signal_cellular_nodata"
        : root.signal > 80 ? "signal_cellular_4_bar" : root.signal > 60 ? "signal_cellular_3_bar"
        : root.signal > 40 ? "signal_cellular_2_bar" : root.signal > 20 ? "signal_cellular_1_bar" : "signal_cellular_0_bar"
    readonly property string statusText: !root.present ? Translation.tr("No modem")
        : !root.radioOn ? Translation.tr("Off")
        : root.recovering ? Translation.tr("Restarting the modem…")
        : root.lost ? Translation.tr("Modem not responding")
        : root.simMissing ? Translation.tr("No SIM card")
        : root.simLocked ? Translation.tr("SIM locked with a PIN")
        : root.connecting ? Translation.tr("Connecting…")
        : root.connected ? Translation.tr("Connected")
        : root.carrier.length > 0 ? Translation.tr("Not connected") : Translation.tr("Searching…")

    // The bar on the focused screen opens its mobile data panel.
    signal panelRequested()

    // Panels that show it ask for faster updates while they are open.
    property int watchers: 0
    onWatchersChanged: if (root.watchers > 0) root.refresh()

    /// Mobile data: signal, carrier, on and off, carrier profiles and SIM slots.
    IpcHandler {
        target: "mobile"

        /// Print the carrier, technology, signal and connection
        function status(): string {
            if (!root.present || !root.radioOn || root.lost || root.simMissing) return root.statusText
            const profile = root.profiles.find(p => p.uuid === root.activeProfile)?.name ?? ""
            return `${root.carrier || root.simCarrier}${root.roaming ? " (roaming)" : ""}, ${root.technology || "?"}, signal ${root.signal}%, ${root.statusText}`
                + (profile && root.connected ? ` with ${profile}` : "") + `, SIM slot ${root.slot} of ${root.slotCount}`
        }
        /// Open or close the mobile data panel on the bar
        function panel(): void { root.panelRequested() }
        /// Turn the mobile radio `on`, `off` or `toggle`
        function radio(state: string): string {
            const s = String(state ?? "").trim().toLowerCase()
            if (!["on", "off", "toggle"].includes(s)) return "use on, off or toggle"
            const on = s === "toggle" ? !root.radioOn : s === "on"
            root.setRadio(on)
            return on ? "on" : "off"
        }
        /// Connect with a carrier profile by name; without a name, the one that fits the SIM
        function connect(profile: string): string {
            const name = String(profile ?? "").trim().toLowerCase()
            const p = name.length > 0 ? root.profiles.find(x => x.name.toLowerCase() === name) : root._fittingProfile()
            if (!p) return "profiles: " + root.profiles.map(x => x.name).join(", ")
            root.connectProfile(p.uuid)
            return `connecting with ${p.name}`
        }
        /// Disconnect mobile data, the radio stays on
        function disconnect(): string { root.disconnectData(); return "disconnecting" }
        /// Bring back a modem that stopped responding; this also happens by itself
        function recover(): string {
            if (!root.lost) return "the modem is responding"
            if (!root.restartInstalled) return "needs the modem helper setup installs"
            root.recover()
            return "restarting the modem"
        }
        /// Use a SIM slot by number, or `rescan` after changing the card
        function sim(slot: string): string {
            const s = String(slot ?? "").trim()
            if (!/^([1-9]|rescan)$/.test(s)) return "use a slot number or rescan"
            if (!root.slotsSelectable) return "needs a modem with two slots and the SIM helper setup installs"
            root.selectSlot(s)
            return s === "rescan" ? "looking for a SIM" : `switching to slot ${s}`
        }
    }

    // ─── Reading ───
    Component.onCompleted: root.refresh()
    function refresh(): void { if (!reader.running) reader.running = true }
    Timer {
        interval: root.watchers > 0 || root.busy ? 3000 : root.lost ? 10000 : root.present ? 20000 : 120000
        repeat: true
        running: true
        onTriggered: root.refresh()
    }
    Process {
        id: reader
        command: ["/bin/sh", "-c",
            "export LC_ALL=C; command -v mmcli >/dev/null && command -v nmcli >/dev/null || exit 0; [ -x \"$1\" ] && echo 'x.helper : yes'; " +
            "[ -x \"$2\" ] && grep -qs modem-restart /usr/share/polkit-1/actions/org.inir.network.policy && echo 'x.restart : yes'; " +
            "[ -n \"$(ls /sys/class/wwan /sys/class/usbmisc 2>/dev/null | grep -E 'wwan|cdc-wdm')\" ] || exit 0; echo 'x.hardware : yes'; " +
            "echo \"x.radio : $(nmcli radio wwan)\"; " +
            "m=$(timeout 10 mmcli -m any -K 2>/dev/null); " +
            "echo \"$m\" | grep -E '^modem\\.(generic\\.(state|state-failed-reason|unlock-required|signal-quality\\.value|access-technologies\\.value.*|primary-sim-slot|sim-slots\\.length)|3gpp\\.(operator-name|registration-state)) *:'; " +
            "timeout 10 mmcli -i any -K 2>/dev/null | grep -E '^sim\\.properties\\.operator-(code|name) *:'; " +
            "nmcli -t -f TYPE,DEVICE,STATE,CON-UUID device | sed -n 's/^gsm:/x.device : /p'; " +
            "i=$(echo \"$m\" | sed -n 's/^modem\\.generic\\.ports\\.value.*: \\([^ ]*\\) (net).*/\\1/p' | head -n 1); " +
            "[ -n \"$i\" ] && [ -d \"/sys/class/net/$i/statistics\" ] && echo \"x.bytes : $(cat \"/sys/class/net/$i/statistics/rx_bytes\") $(cat \"/sys/class/net/$i/statistics/tx_bytes\")\"; " +
            "nmcli -t -f UUID,TYPE connection show | sed -n 's/:gsm$//p' | while read -r u; do " +
            "echo \"x.profile : $u|$(nmcli -g gsm.sim-operator-id connection show \"$u\")|$(nmcli -g gsm.apn connection show \"$u\")|$(nmcli -g connection.id connection show \"$u\")\"; done; true",
            "mobile", root.helperPath, root.restartPath]
        stdout: StdioCollector { onStreamFinished: root._parse(String(text ?? "")) }
    }
    function _parse(text: string): void {
        const v = {}, tech = [], profiles = []
        for (const line of text.split("\n")) {
            const at = line.indexOf(":")
            if (at < 0) continue
            const key = line.slice(0, at).trim(), raw = line.slice(at + 1).trim(), value = raw === "--" ? "" : raw
            if (key === "x.profile") {
                const [uuid, code, apn, ...name] = value.split("|")
                profiles.push({ uuid: uuid, code: code, apn: apn, name: name.join("|") })
            } else if (key.startsWith("modem.generic.access-technologies.value")) tech.push(value)
            else v[key] = value
        }
        root.helperInstalled = v["x.helper"] === "yes"
        root.restartInstalled = v["x.restart"] === "yes"
        root.present = v["x.hardware"] === "yes"
        root.radioOn = v["x.radio"] === "enabled"
        root.state = v["modem.generic.state"] ?? ""
        root.simMissing = v["modem.generic.state-failed-reason"] === "sim-missing"
        root.simLocked = /^sim-(pin|puk)$/.test(v["modem.generic.unlock-required"] ?? "")
        root.signal = Number(v["modem.generic.signal-quality.value"] ?? 0) || 0
        root.slot = Number(v["modem.generic.primary-sim-slot"] ?? 1) || 1
        root.slotCount = Number(v["modem.generic.sim-slots.length"] ?? 0) || 0
        root.carrier = v["modem.3gpp.operator-name"] ?? ""
        root.roaming = v["modem.3gpp.registration-state"] === "roaming"
        root.simCarrier = v["sim.properties.operator-name"] ?? ""
        root.simCode = v["sim.properties.operator-code"] ?? ""
        const t = tech.join(",")
        root.technology = /5gnr/.test(t) ? "5G" : /lte/.test(t) ? "4G" : /umts|hs[dpu]/.test(t) ? "3G" : /gsm|gprs|edge/.test(t) ? "2G" : ""
        const [dev, state, uuid] = (v["x.device"] ?? "").split(":")
        root.device = dev ?? ""
        root.deviceState = state ?? ""
        root.activeProfile = uuid ?? ""
        const bytes = (v["x.bytes"] ?? "0 0").split(" ").map(Number)
        root.receivedBytes = bytes[0] || 0
        root.sentBytes = bytes[1] || 0
        if (JSON.stringify(profiles) !== JSON.stringify(root.profiles)) root.profiles = profiles
        root._followSim()
        root._watchModem()
    }

    // ─── A modem ModemManager lost ───
    // A suspend while the modem is being set up can leave it unlisted until ModemManager restarts. It also goes
    // missing for some seconds after a wake or a slot change, so only 40 s of readings in a row count.
    property real _lostSince: 0
    property real _lastRead: 0
    property real _lastRecovery: 0
    property int _recoveries: 0       // without success: gives up after three
    function _watchModem(): void {
        const now = Date.now(), gap = now - root._lastRead
        root._lastRead = now
        if (root.state.length > 0) root._recoveries = 0
        if (!root.present || !root.radioOn || root.state.length > 0 || root.connected || root.busy) {
            root._lostSince = 0
            root.lost = false
            return
        }
        if (root._lostSince === 0 || gap > 60000) root._lostSince = now
        root.lost = now - root._lostSince >= 20000
        if (now - root._lostSince < 40000 || !root.restartInstalled) return
        if (root._recoveries >= 3 || now - root._lastRecovery < 120000) return
        root.recover()
    }
    function recover(): void {
        if (root.recovering) return
        root._recoveries++
        root._lastRecovery = Date.now()
        console.info("[MobileData] the modem stopped responding, restarting ModemManager")
        root._run(["pkexec", root.restartPath])
    }

    // ─── The profile that fits the SIM ───
    function _fittingProfile(): var {
        return root.simCode.length > 0 ? root.profiles.find(p => p.code === root.simCode) ?? null : null
    }
    // NetworkManager can connect before it knows the SIM and take another carrier's profile, whose APN carries no
    // data. Corrected once per SIM and profile; a profile picked by hand stays.
    property string _picked: ""
    property string _corrected: ""
    function _followSim(): void {
        if (!root.connected || root.busy || root.activeProfile === root._picked) return
        const now = root.profiles.find(p => p.uuid === root.activeProfile)
        const fit = root._fittingProfile()
        if (!now || !fit || now.code.length === 0 || now.code === root.simCode) return
        const key = root.simCode + root.activeProfile
        if (root._corrected === key) return
        root._corrected = key
        root._run(["nmcli", "--wait", "45", "connection", "up", "uuid", fit.uuid])
    }

    // ─── Actions ───
    function setRadio(on: bool): void { root._run(["nmcli", "radio", "wwan", on ? "on" : "off"]) }
    function connectProfile(uuid: string): void {
        root._picked = uuid
        if (!root.radioOn) root.setRadio(true)
        root._run(["nmcli", "--wait", "45", "connection", "up", "uuid", uuid])
    }
    function disconnectData(): void { if (root.device.length > 0) root._run(["nmcli", "device", "disconnect", root.device]) }
    function selectSlot(slot: string): void {
        root._picked = ""
        root._corrected = ""
        root._run(["pkexec", root.helperPath, slot])
    }

    property var _actions: []
    function _run(command: var): void {
        root._actions = root._actions.concat([command])
        if (!actor.running) root._next()
    }
    function _next(): void {
        root.recovering = false
        if (root._actions.length === 0) { root.refresh(); return }
        root.error = ""
        actor.command = root._actions[0]
        root.recovering = actor.command[1] === root.restartPath
        root._actions = root._actions.slice(1)
        actor.running = true
    }
    Process {
        id: actor
        environment: ({ LC_ALL: "C" })
        stderr: StdioCollector { id: actorError }
        onExited: code => {
            if (code !== 0) {
                root.error = String(actorError.text ?? "").trim().split("\n").pop()
                console.warn(`[MobileData] ${actor.command.slice(0, 4).join(" ")} failed (exit ${code})`)
            }
            root._next()
        }
    }
}
