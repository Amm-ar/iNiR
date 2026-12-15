pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// The networks NetworkManager has saved, Wi-Fi and cable (scripts/network/inir-profiles): connect, disconnect, forget,
// connect by itself, a fixed address, and joining a network that hides its name. What is in range is in Network.
Singleton {
    id: root

    property var profiles: []   // { uuid, kind, name, ssid, auto, used, active, device, manual, address, gateway, dns }
    property var devices: []    // { name, kind, state, address, gateway, dns }
    readonly property var wifi: root.profiles.filter(p => p.kind === "wifi")
    readonly property var cables: root.profiles.filter(p => p.kind === "ethernet")
    readonly property var cableDevices: root.devices.filter(d => d.kind === "ethernet")
    readonly property bool busy: actor.running
    property string working: ""  // uuid of the profile being changed, "join" for a new one
    property string error: ""
    property string failed: ""   // whose error it is, as in working
    signal done(string what)

    function savedFor(ssid: string): var { return root.wifi.find(p => p.ssid === ssid) ?? null }
    function deviceOf(profile: var): var { return profile?.active ? root.devices.find(d => d.name === profile.device) ?? null : null }

    property int watchers: 0
    onWatchersChanged: if (root.watchers > 0) root.refresh()
    function refresh(): void { if (!reader.running) reader.running = true }
    Component.onCompleted: root.refresh()
    Timer { interval: 5000; repeat: true; running: root.watchers > 0; onTriggered: root.refresh() }
    Connections {
        target: Network
        enabled: root.watchers > 0
        function onNetworkChanged(): void { root.refresh() }
    }

    readonly property string _helper: Quickshell.shellPath("scripts/network/inir-profiles")
    Process {
        id: reader
        command: [root._helper, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                let s
                try { s = JSON.parse(String(text ?? "")) } catch (_) { return }
                // The same list again must not rebuild the rows: a field being typed in would go.
                if (JSON.stringify(s.profiles) !== JSON.stringify(root.profiles)) root.profiles = s.profiles
                if (JSON.stringify(s.devices) !== JSON.stringify(root.devices)) root.devices = s.devices
            }
        }
    }

    function up(uuid: string): void { root._act(uuid, ["up", uuid], null) }
    function down(uuid: string): void { root._act(uuid, ["down", uuid], null) }
    function forget(uuid: string): void { root._act(uuid, ["forget", uuid], null) }
    function setAuto(uuid: string, on: bool): void { root._act(uuid, ["auto", uuid, on ? "yes" : "no"], null) }
    function setAddress(uuid: string, wish: var): void { root._act(uuid, ["address", uuid], wish) }
    function join(ssid: string, password: string): void { root._act("join", ["join"], { ssid: ssid, password: password }) }

    property string _input: ""
    function _act(what: string, args: var, input: var): void {
        if (root.busy) return
        root.error = ""
        root.failed = ""
        root.working = what
        root._input = input ? JSON.stringify(input) : ""
        actor.command = [root._helper].concat(args)
        actor.running = true
    }
    Process {
        id: actor
        stdinEnabled: true
        onStarted: { if (root._input.length > 0) actor.write(root._input); root._input = ""; actor.stdinEnabled = false }
        stderr: StdioCollector { id: actorError }
        onExited: code => {
            actor.stdinEnabled = true
            const what = root.working
            root.working = ""
            if (code !== 0) {
                root.failed = what
                root.error = String(actorError.text ?? "").trim().split("\n").pop()
                console.warn(`[NetworkProfiles] ${actor.command[1]} failed: ${root.error}`)
            } else root.done(what)
            root.refresh()
            Network.refreshActiveNetworkDetails()
        }
    }
}
