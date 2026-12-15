pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions
import "ussdMenu.js" as UssdMenu

// Text messages and USSD codes of the mobile modem, and its tray icon in the styles that have no mobile button.
// scripts/network/inir-mobile-bus talks to ModemManager and keeps the messages; the window is modules/shared/mobile.
Singleton {
    id: root

    readonly property bool available: MobileData.present
    property bool modemReady: false
    property var messages: []         // { key, number, text, time, out, state, read, data, error }, oldest first
    property string error: ""

    // ─── Conversations ───
    // 0912…, +249912… and 00249912… are one person; a name or a short code stands for itself.
    function threadId(number: string): string {
        const digits = number.replace(/[^0-9]/g, "")
        return /[a-z]/i.test(number) || digits.length < 9 ? number.toLowerCase() : digits.slice(-9)
    }
    readonly property var threads: {
        const byId = {}
        for (const m of root.messages) {
            const id = root.threadId(m.number)
            const t = byId[id] ?? (byId[id] = { id: id, number: m.number, last: m, unread: 0, messages: [] })
            t.messages.push(m)
            t.last = m
            if (m.number.startsWith("+")) t.number = m.number
            if (!m.read) t.unread++
        }
        return Object.values(byId).sort((a, b) => Date.parse(b.last.time) - Date.parse(a.last.time))
    }
    readonly property int unread: root.messages.filter(m => !m.read).length
    function thread(id: string): var { return root.threads.find(t => t.id === id) ?? null }
    function canReply(number: string): bool { return /^\+?[0-9]{2,15}$/.test(number.replace(/[\s()-]/g, "")) }
    // What the network bills: one part holds 160 plain characters, or 70 once any is outside the GSM alphabet.
    function parts(text: string): var {
        const plain = /^[@£$¥èéùìòÇ\nØø\rÅåΔ_ΦΓΛΩΠΨΣΘΞÆæßÉ !"#¤%&'()*+,\-.\/0-9:;<=>?¡A-ZÄÖÑÜ§¿a-zäöñüà^{}\\\[~\]|€]*$/.test(text)
        const length = plain ? text.length + (text.match(/[\^{}\\\[~\]|€]/g) ?? []).length : text.length
        const one = plain ? 160 : 70, many = plain ? 153 : 67
        const count = length <= one ? 1 : Math.ceil(length / many)
        return { count: count, left: (count === 1 ? one : count * many) - length }
    }

    function send(number: string, text: string): void { root._tell({ op: "send", number: number, text: text }) }
    function remove(keys: var): void { if (keys.length > 0) root._tell({ op: "delete", keys: keys }) }
    function markRead(id: string): void {
        const keys = (root.thread(id)?.messages ?? []).filter(m => !m.read).map(m => m.key)
        if (keys.length > 0) root._tell({ op: "read", keys: keys })
    }

    // ─── USSD ───
    property string ussdState: "idle"  // idle, waiting, reply (the network asks), done, error
    property string ussdText: ""
    property string ussdCode: ""
    property var ussdPath: []          // what was chosen since the code: ["1 Balance", …]
    property bool ussdEnded: false     // a session that was open is over
    // The question the network asks, its choices apart: { intro, options: [{ key, label }] }
    readonly property var ussdMenu: root.ussdState === "reply" ? UssdMenu.parse(root.ussdText) : { intro: root.ussdText, options: [] }
    readonly property var savedCodes: Array.from(Config.options?.mobile?.savedCodes ?? [])
    function validCode(code: string): bool { return /^[*#][0-9*#]{1,60}$/.test(code) && code.endsWith("#") }
    function dial(code: string): void {
        if (!root.validCode(code) || root.ussdState === "waiting") return
        root._withdraw()
        root.ussdCode = code
        root.ussdPath = []
        root.ussdEnded = false
        root._tell({ op: "ussd", text: code })
    }
    function answer(text: string): void {
        if (text.length === 0 || root.ussdState !== "reply") return
        const label = root.ussdMenu.options.find(o => o.key === text)?.label ?? ""
        root.ussdPath = root.ussdPath.concat([label.length > 0 ? `${text} ${label}` : text])
        root.ussdState = "waiting" // a second tap must not answer the next question
        root._tell({ op: "ussd-reply", text: text })
    }
    function hangUp(): void {
        root.ussdEnded = true
        root._tell({ op: "ussd-cancel" })
    }
    // ─── A code the modem refuses on 4G ───
    // Asked about, never done unasked: 3G for this one code, then the mode there was before.
    property string offeredMode: ""
    property bool switching: false
    property bool _redialled: false
    function _refused(): void {
        const mode = MobileData.modes.find(m => m.id === "3g-only") ?? MobileData.modes.find(m => m.id === "prefer-3g")
        if (root._redialled || !mode || MobileData.busy || MobileData.mode === mode.id || MobileData.technology === "3G") return
        root.offeredMode = mode.id
        const now = MobileData.modes.find(m => m.id === MobileData.mode)?.label ?? ""
        asker.command = ["notify-send", "-p", "-a", Translation.tr("USSD codes"), "-i", "network-cellular", "-A", "yes=" + Translation.tr("Yes"), "-A", "no=" + Translation.tr("No"), "--",
            Translation.tr("Switch to 3G for %1?").arg(root.ussdCode),
            Translation.tr("The modem refused this code on 4G. Mobile data pauses for a moment, then the modem goes back to: %1.").arg(now)]
        asker.running = true
    }
    function acceptOffer(): void {
        const mode = root.offeredMode
        root._withdraw()
        if (mode.length === 0 || MobileData.busy || root.ussdState === "waiting") return
        root.ussdState = "waiting"
        root.switching = true
        MobileData.borrowMode(mode)
        patience.restart()
    }
    function _withdraw(): void {
        root.offeredMode = ""
        asker.running = false
        if (asker.card > 0) Notifications.discardNotification(asker.card)
        asker.card = 0
    }
    Process {
        id: asker
        property int card: 0
        stdout: SplitParser {
            onRead: line => {
                if (/^\d+$/.test(line)) asker.card = Number(line) + Notifications.idOffset
                else if (line === "yes") root.acceptOffer()
                else if (line === "no") root._withdraw()
            }
        }
    }
    // On 3G at last: the code again.
    readonly property bool _on3g: root.switching && !MobileData.busy && MobileData.technology === "3G" && ["registered", "connected"].includes(MobileData.state)
    on_On3gChanged: if (root._on3g) Qt.callLater(root._redial)
    function _redial(): void {
        if (!root.switching) return
        patience.stop()
        root.switching = false
        root._redialled = true
        root._tell({ op: "ussd", text: root.ussdCode })
    }
    Timer {
        id: patience
        interval: 75000
        onTriggered: root._giveUp(Translation.tr("No 3G network was found here."))
    }
    Connections {
        target: MobileData
        enabled: root.switching
        function onBusyChanged(): void { if (!MobileData.busy && MobileData.error.length > 0) root._giveUp(MobileData.error) }
    }
    function _giveUp(why: string): void {
        patience.stop()
        root.switching = false
        root.ussdState = "error"
        root.ussdText = why
        MobileData.returnMode()
    }
    // Back once the network has nothing more to ask, or nobody answers it.
    Timer {
        interval: root.ussdState === "reply" ? 180000 : 2000
        running: root._redialled && root.ussdState !== "waiting"
        onTriggered: {
            if (root.ussdState === "reply") root.hangUp()
            root._redialled = false
            MobileData.returnMode()
        }
    }

    function saveCode(name: string, code: string): void {
        if (!root.validCode(code)) return
        Config.setNestedValue("mobile.savedCodes", root.savedCodes.filter(c => c.code !== code).concat([{ name: name.trim() || code, code: code }]))
    }
    function forgetCode(code: string): void { Config.setNestedValue("mobile.savedCodes", root.savedCodes.filter(c => c.code !== code)) }

    // ─── The window ───
    property bool windowOpen: false
    property bool windowFocused: false
    property string page: "messages"   // messages, codes, data, hotspot
    property string openThread: ""
    property string draftNumber: ""
    signal raise()
    function open(page: string): void {
        root.page = page
        root.windowOpen = true
        root.raise()
    }
    function openMessages(number: string): void {
        root.openThread = number.length > 0 ? root.threadId(number) : root.openThread
        root.open("messages")
    }
    // The style in use has a mobile button of its own, or the window stands in for its panel.
    readonly property bool ownButton: Plugins.flag(Plugins.active, "mobileButton")
    Connections {
        target: MobileData
        enabled: !root.ownButton
        function onPanelRequested(): void {
            if (root.windowOpen && root.windowFocused && root.page === "data") root.windowOpen = false
            else root.open("data")
        }
    }

    /// Text messages and USSD codes of the mobile modem.
    IpcHandler {
        target: "sms"

        /// Open the messages window
        function open(): void { root.open("messages") }
        /// Open the conversation with a number
        function chat(number: string): void { root.openMessages(String(number ?? "").trim()) }
        /// Open the USSD code dialer
        function codes(): void { root.open("codes") }
        /// Print how many messages there are and how many are unread
        function status(): string {
            if (!root.available) return "no modem"
            return `${root.messages.length} messages, ${root.unread} unread` + (root.modemReady ? "" : ", modem not ready")
        }
    }

    // ─── The helper ───
    function _tell(command: var): void {
        root.error = ""
        if (bus.running) bus.write(JSON.stringify(command) + "\n")
    }
    function _heard(line: string): void {
        let e
        try { e = JSON.parse(line) } catch (_) { return }
        if (e.messages) root.messages = e.messages
        if (e.modem !== undefined) root.modemReady = e.modem
        if (e.error) root.error = e.error
        if (e.ussd && !root.switching) {
            if (e.ussd === "done" || (e.ussd === "error" && root.ussdPath.length > 0)) root.ussdEnded = true
            root.ussdState = e.ussd
            root.ussdText = e.refused ? Translation.tr("The modem refused this code.") : e.text
            if (e.refused) root._refused()
        }
        if (e.tray === "open") MobileData.panelRequested()
        if (e.tray === "messages") root.open("messages")
        if (e.new) root._announce(e.new)
    }
    function _announce(fresh: var): void {
        for (const m of fresh.slice(-5)) {
            const id = root.threadId(m.number)
            if (root.windowFocused && root.page === "messages" && root.openThread === id) { root.markRead(id); continue }
            // Waits for the click, so it lives outside the shell; the message is an argument, never shell text.
            Quickshell.execDetached(["sh", "-c",
                "a=$(notify-send -a \"$1\" -i mail-message-new -A default=\"$2\" -- \"$3\" \"$4\"); [ \"$a\" = default ] && exec \"$5\" sms chat \"$3\"",
                "sms", Translation.tr("Messages"), Translation.tr("Open"), m.number,
                (m.text || Translation.tr("Message without text")).replace(/&/g, "&amp;").replace(/</g, "&lt;"),
                Quickshell.shellPath("scripts/inir")])
        }
    }
    Process {
        id: bus
        running: root.available
        stdinEnabled: true
        command: [Quickshell.shellPath("scripts/network/inir-mobile-bus"), FileUtils.trimFileProtocol(`${Directories.stateUserPath}/sms.json`)]
        stdout: SplitParser { onRead: line => root._heard(line) }
        stderr: StdioCollector { id: busError }
        onStarted: root._tellTray()
        onExited: code => {
            root.modemReady = false
            if (code !== 0) console.warn("[MobileMessages] the helper stopped: " + String(busError.text ?? "").trim().split("\n").pop())
            if (root.available) again.restart()
        }
    }
    Timer { id: again; interval: 15000; onTriggered: bus.running = Qt.binding(() => root.available) }

    // ─── Tray ───
    readonly property var _tray: ({
        op: "tray",
        show: root.available && Plugins.ready && !root.ownButton && (Config.options?.mobile?.trayIcon ?? true),
        // No app name TrayService looks for: it would try to start that app instead.
        title: [Translation.tr("Mobile data"), MobileData.connected ? `${MobileData.carrier} ${MobileData.technology}` : MobileData.statusText,
            root.unread > 0 ? Translation.tr("%1 unread").arg(root.unread) : ""].filter(t => t.trim().length > 0).join(" · "),
        strength: MobileData.signal,
        lit: MobileData.connected,
        color: String(Appearance.colors.colOnLayer0)
    })
    on_TrayChanged: root._tellTray()
    function _tellTray(): void { if (bus.running) bus.write(JSON.stringify(root._tray) + "\n") }
}
