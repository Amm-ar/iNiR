pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.iris.style

// Wi-Fi: the networks in range, the saved ones out of it, and one that hides its name.
ColumnLayout {
    id: root

    readonly property real d: IrisStyle.density
    // Its rows' corner: the plate it lies in sets it, so the rows stay concentric with that plate.
    property real rowRadius: IrisStyle.radiusTile
    readonly property var networks: (Network.wifiNetworks ?? []).slice()
        .sort((a, b) => (b.active ? 1 : 0) - (a.active ? 1 : 0) || b.strength - a.strength)
        .slice(0, 8)
    readonly property var away: NetworkProfiles.wifi.filter(p => !(Network.wifiNetworks ?? []).some(n => n.ssid === p.ssid))
    // Opened rows: a network's name, a saved one's uuid, or neither.
    property string opened: ""
    property bool showsAway: false
    property bool joining: false
    spacing: 2 * root.d

    IrisControlRow {
        plateRadius: root.rowRadius
        glyph: Network.wifiEnabled ? "wifi" : "wifi_off"
        label: Translation.tr("Wi-Fi")
        detail: !Network.wifiEnabled ? Translation.tr("Off") : Network.active ? Network.active.ssid : Translation.tr("Not connected")
        on: Network.wifiEnabled
        onToggled: Network.toggleWifi()
    }

    // The list lives in resident surfaces (the Control Center, the network card): it scans each time it is shown
    // and when Wi-Fi comes on, or it keeps whatever was in range when the shell started.
    function scan(): void { if (root.visible && Network.wifiEnabled) Network.rescanWifi() }
    Component.onCompleted: root.scan()
    onVisibleChanged: root.scan()
    Connections {
        target: Network
        function onWifiEnabledChanged(): void { root.scan() }
    }

    IrisText {
        visible: Network.wifiEnabled && root.networks.length === 0
        Layout.fillWidth: true
        Layout.margins: 10 * root.d
        text: Network.wifiScanning ? Translation.tr("Looking for networks…")
            : Translation.tr("No networks in range")
        role: IrisText.Meta
    }

    Repeater {
        model: Network.wifiEnabled ? root.networks : []
        ColumnLayout {
            id: networkEntry
            required property var modelData
            Layout.fillWidth: true
            spacing: 4 * root.d
            // NetworkManager asks for the key when a secured network has none saved yet: the row opens a field for it.
            readonly property bool asking: networkEntry.modelData.askingPassword ?? false
            readonly property bool connecting: Network.wifiConnectTarget === networkEntry.modelData && !networkEntry.modelData.active

            readonly property var saved: NetworkProfiles.savedFor(networkEntry.modelData.ssid)
            readonly property bool open: networkEntry.saved !== null && root.opened === networkEntry.modelData.ssid
            function unfold(): void { root.opened = networkEntry.open ? "" : networkEntry.modelData.ssid }

            IrisNetworkRow {
                rowRadius: root.rowRadius
                glyph: networkEntry.modelData.strength >= 75 ? "signal_wifi_4_bar"
                    : networkEntry.modelData.strength >= 50 ? "network_wifi_3_bar"
                    : networkEntry.modelData.strength >= 25 ? "network_wifi_2_bar" : "network_wifi_1_bar"
                label: networkEntry.modelData.ssid
                detail: {
                    if (networkEntry.connecting) return Translation.tr("Connecting…")
                    if (!networkEntry.modelData.active) return networkEntry.saved ? Translation.tr("Saved") : ""
                    const details = Network.accessPointDetails(networkEntry.modelData).split(" | ").join(" • ")
                    return details.length > 0 ? Translation.tr("Connected") + " • " + details : Translation.tr("Connected")
                }
                mark: networkEntry.modelData.active ? "check" : networkEntry.connecting ? "settings_ethernet" : networkEntry.modelData.isSecure ? "lock" : ""
                lit: networkEntry.modelData.active
                // As Material does: a tap connects, and the row waits while NetworkManager works. The one in use opens.
                available: !networkEntry.connecting
                expandable: networkEntry.saved !== null
                open: networkEntry.open
                onTapped: if (networkEntry.modelData.active) networkEntry.unfold(); else Network.connectToWifiNetwork(networkEntry.modelData)
                onExpanded: networkEntry.unfold()
            }
            Loader {
                Layout.fillWidth: true
                visible: active
                active: networkEntry.open
                sourceComponent: IrisNetworkProfile { profile: networkEntry.saved; rowRadius: root.rowRadius }
            }

            RowLayout {
                visible: networkEntry.asking
                Layout.fillWidth: true
                Layout.leftMargin: 10 * root.d
                Layout.rightMargin: 4 * root.d
                Layout.bottomMargin: 4 * root.d
                spacing: 6 * root.d
                function submit(): void {
                    if (password.text.length === 0) return
                    Network.changePassword(networkEntry.modelData, password.text)
                    password.text = ""
                }
                IrisField {
                    id: password
                    Layout.fillWidth: true
                    implicitHeight: Math.round(34 * root.d)
                    echoMode: TextInput.Password
                    placeholderText: Translation.tr("Password")
                    font.pixelSize: IrisStyle.typeBody
                    onAccepted: parent.submit()
                    Keys.onEscapePressed: networkEntry.modelData.askingPassword = false
                    background: Rectangle {
                        radius: IrisStyle.capsule(height)
                        color: password.activeFocus ? IrisStyle.fill : IrisStyle.fillQuiet
                        border.width: password.activeFocus ? Math.max(1, Math.round(1.5 * root.d)) : 0
                        border.color: IrisStyle.tintBorder(IrisStyle.accent)
                    }
                }
                IrisButton {
                    implicitHeight: Math.round(34 * root.d)
                    buttonRadius: IrisStyle.capsule(height)
                    buttonRadiusPressed: IrisStyle.capsule(height)
                    colBackground: IrisStyle.fill
                    colBackgroundHover: IrisStyle.fillHover
                    text: Translation.tr("Cancel")
                    onClicked: networkEntry.modelData.askingPassword = false
                }
                IrisButton {
                    implicitHeight: Math.round(34 * root.d)
                    buttonRadius: IrisStyle.capsule(height)
                    buttonRadiusPressed: IrisStyle.capsule(height)
                    emphasized: true
                    text: Translation.tr("Connect")
                    onClicked: parent.submit()
                }
            }
            // An open network you are on may want its login page (hotels, cafés, trains), as in Material.
            IrisButton {
                visible: networkEntry.modelData.active && (networkEntry.modelData.security ?? "").trim().length === 0
                Layout.fillWidth: true
                Layout.leftMargin: 10 * root.d
                Layout.rightMargin: 4 * root.d
                Layout.bottomMargin: 4 * root.d
                implicitHeight: Math.round(34 * root.d)
                buttonRadius: IrisStyle.capsule(height)
                buttonRadiusPressed: IrisStyle.capsule(height)
                colBackground: IrisStyle.fill
                colBackgroundHover: IrisStyle.fillHover
                text: Translation.tr("Open network portal")
                onClicked: {
                    Network.openPublicWifiPortal()
                    GlobalStates.controlPanelOpen = false
                }
            }
            // The field takes the keys the moment it appears, so the key can be typed at once.
            Timer {
                id: focusLater
                interval: 0
                onTriggered: password.forceActiveFocus()
            }
            onAskingChanged: if (networkEntry.asking) focusLater.restart()
        }
    }

    // A network that hides its name.
    IrisNetworkRow {
        visible: Network.wifiEnabled
        rowRadius: root.rowRadius
        glyph: "add"
        label: Translation.tr("Hidden network")
        onTapped: {
            root.joining = !root.joining
            if (root.joining) hiddenName.forceActiveFocus()
        }
    }
    ColumnLayout {
        id: hidden
        visible: root.joining && Network.wifiEnabled
        Layout.fillWidth: true
        Layout.leftMargin: 4 * root.d
        Layout.rightMargin: 4 * root.d
        Layout.bottomMargin: 4 * root.d
        spacing: 6 * root.d
        function submit(): void { if (joinKey.enabled) NetworkProfiles.join(hiddenName.text.trim(), hiddenWord.text) }
        Connections {
            target: NetworkProfiles
            function onDone(what: string): void {
                if (what !== "join") return
                hiddenName.text = ""
                hiddenWord.text = ""
                root.joining = false
            }
        }
        IrisNetworkField { id: hiddenName; placeholderText: Translation.tr("Name"); onAccepted: hiddenWord.forceActiveFocus(); Keys.onEscapePressed: root.joining = false }
        IrisNetworkField { id: hiddenWord; secret: true; placeholderText: Translation.tr("Password, empty if it has none"); onAccepted: hidden.submit(); Keys.onEscapePressed: root.joining = false }
        IrisText {
            visible: text.length > 0
            Layout.fillWidth: true
            Layout.leftMargin: 6 * root.d
            role: IrisText.Meta
            wrapMode: Text.Wrap
            color: NetworkProfiles.failed === "join" ? IrisStyle.danger : IrisStyle.subtext
            text: NetworkProfiles.working === "join" ? Translation.tr("Connecting…") : NetworkProfiles.failed === "join" ? NetworkProfiles.error : ""
        }
        IrisButton {
            id: joinKey
            Layout.fillWidth: true
            implicitHeight: Math.round(34 * root.d)
            buttonRadius: IrisStyle.capsule(height)
            buttonRadiusPressed: IrisStyle.capsule(height)
            emphasized: true
            enabled: !NetworkProfiles.busy && hiddenName.text.trim().length > 0 && (hiddenWord.text.length === 0 || hiddenWord.text.length >= 8)
            text: Translation.tr("Connect")
            onClicked: hidden.submit()
        }
    }

    // Saved networks that are not here: to forget them, or change what they do.
    IrisNetworkRow {
        visible: root.away.length > 0
        rowRadius: root.rowRadius
        glyph: "bookmark"
        label: Network.wifiEnabled ? Translation.tr("Saved, out of range") : Translation.tr("Saved networks")
        detail: String(root.away.length)
        mark: root.showsAway ? "expand_less" : "expand_more"
        onTapped: root.showsAway = !root.showsAway
    }
    Repeater {
        model: root.showsAway ? root.away : []
        ColumnLayout {
            id: awayEntry
            required property var modelData
            readonly property bool open: root.opened === awayEntry.modelData.uuid
            function unfold(): void { root.opened = awayEntry.open ? "" : awayEntry.modelData.uuid }
            Layout.fillWidth: true
            spacing: 4 * root.d
            IrisNetworkRow {
                rowRadius: root.rowRadius
                glyph: "wifi"
                label: awayEntry.modelData.ssid
                expandable: true
                open: awayEntry.open
                onTapped: awayEntry.unfold()
                onExpanded: awayEntry.unfold()
            }
            Loader {
                Layout.fillWidth: true
                visible: active
                active: awayEntry.open
                sourceComponent: IrisNetworkProfile { profile: awayEntry.modelData; rowRadius: root.rowRadius; reachable: false }
            }
        }
    }
}
