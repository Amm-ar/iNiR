pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io

// Finding, pairing and connecting Bluetooth devices from a page of the shell (scripts/bluetooth/inir-bluetooth). It
// answers pairing questions only while such a page is open or a pairing is under way; Blueman does the rest of the time.
Singleton {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool enabled: root.adapter?.enabled ?? false
    readonly property var paired: [...(Bluetooth.devices?.values ?? [])].filter(d => d && (d.paired || d.connected))
        .sort((a, b) => (b.connected - a.connected) || root.nameOf(a).localeCompare(root.nameOf(b)))
    // In the order they were found, so a row never moves under the finger. One with no name of its own is noise.
    readonly property var nearby: [...(Bluetooth.devices?.values ?? [])].filter(d => d && !d.paired && !d.connected && (d.deviceName ?? "").length > 0)

    property string working: ""   // path of the device being worked on
    property string verb: ""
    property string error: ""
    property string failed: ""    // path of the device the error is about
    property var ask: null        // { kind: confirm|pin|passkey|allow|service|show, device, code, entered }
    readonly property bool busy: root.working.length > 0

    function deviceAt(path: string): var { return (Bluetooth.devices?.values ?? []).find(d => d?.dbusPath === path) ?? null }
    function nameOf(device: var): string { return device?.name || device?.deviceName || device?.address || Translation.tr("Unknown device") }

    // ─── Looking for devices: half a minute at a time, as it slows down what is connected ───
    property int watchers: 0
    property bool _searching: false
    onWatchersChanged: if (root.watchers > 0) root.search(); else root.stopSearch()
    onEnabledChanged: if (root.enabled && root.watchers > 0) settle.restart()
    Timer { id: settle; interval: 800; onTriggered: root.search() }
    Timer { id: searchEnd; interval: 30000; onTriggered: root.stopSearch() }
    readonly property bool searching: root._searching && (root.adapter?.discovering ?? false)
    function search(): void {
        if (!root.enabled || root.busy || root.watchers === 0) return
        root._searching = true
        root.adapter.discovering = true
        searchEnd.restart()
    }
    function stopSearch(): void {
        searchEnd.stop()
        if (!root._searching) return
        root._searching = false
        if (root.adapter) root.adapter.discovering = false
    }

    // ─── Actions ───
    function pair(device: var): void { root._act("pair", device) }
    function connect(device: var): void { root._act("connect", device) }
    function disconnect(device: var): void { root._act("disconnect", device) }
    function forget(device: var): void { root._act("forget", device) }
    function cancel(): void { if (root.verb === "pair") root._send({ do: "cancel", device: root.working }) }
    function answer(yes: bool, value: string): void {
        if (!root.ask) return
        if (root.ask.kind === "show") { if (!yes) root.cancel(); return }
        root._send({ do: "answer", yes: yes, value: value })
        root.ask = null
    }
    function _act(verb: string, device: var): void {
        if (root.busy || !device?.dbusPath) return
        root.stopSearch()
        root.error = ""
        root.failed = ""
        root.verb = verb
        root.working = device.dbusPath
        root._send({ do: verb, device: device.dbusPath })
    }

    property var _waiting: []
    function _send(command: var): void {
        if (helper.ready) helper.write(JSON.stringify(command) + "\n")
        else root._waiting = root._waiting.concat([command])
    }
    function _words(why: string): string {
        switch (why) {
        case "": case "canceled": return ""
        case "refused": return Translation.tr("Refused, or the code was wrong")
        case "silent": return Translation.tr("No answer. Is it on, close by and ready to pair?")
        case "gone": return Translation.tr("It is no longer in range")
        case "nothing": return Translation.tr("It has nothing this computer can connect to")
        case "off": return Translation.tr("Bluetooth is off")
        case "busy": return Translation.tr("It is busy, try again in a moment")
        }
        return Translation.tr("It did not work")
    }

    Process {
        id: helper
        property bool ready: false
        command: [Quickshell.shellPath("scripts/bluetooth/inir-bluetooth")]
        running: root.watchers > 0 || root.busy || root.ask !== null
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                let e
                try { e = JSON.parse(line) } catch (_) { return }
                if (e.ready) {
                    helper.ready = true
                    const waiting = root._waiting
                    root._waiting = []
                    for (const command of waiting) root._send(command)
                } else if (e.ask) {
                    root.ask = { kind: e.ask, device: e.device, code: e.code, entered: e.entered }
                } else if (e.over) {
                    root.ask = null
                } else if (e.done) {
                    root.ask = null
                    root.error = root._words(e.error)
                    if (root.error.length > 0) {
                        root.failed = e.device
                        console.warn(`[BluetoothPairing] ${e.done} failed: ${e.detail}`)
                    }
                    root.working = ""
                    root.verb = ""
                }
            }
        }
        onExited: {
            helper.ready = false
            root._waiting = []
            root.ask = null
            if (root.busy) { root.error = root._words("failed"); root.failed = root.working; root.working = "" }
        }
    }
}
