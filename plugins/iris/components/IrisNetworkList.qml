pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.iris.style

// The whole of networking in the Control Center and the network card: Wi-Fi, the cable, mobile data and the hotspot, a
// page for each this computer has.
ColumnLayout {
    id: root

    readonly property real d: IrisStyle.density
    // Its rows' corner: the plate it lies in sets it, so the rows stay concentric with that plate.
    property real rowRadius: IrisStyle.radiusTile
    spacing: 6 * root.d

    readonly property var pages: [
        { value: "wifi", label: Translation.tr("Wi-Fi"), shown: Network.wifiDevice },
        { value: "cable", label: Translation.tr("Cable"), shown: NetworkProfiles.cableDevices.length > 0 },
        { value: "mobile", label: Translation.tr("Mobile"), shown: MobileData.present },
        { value: "hotspot", label: Translation.tr("Hotspot"), shown: Hotspot.available }
    ].filter(page => page.shown)
    property string picked: ""
    readonly property string page: root.pages.some(p => p.value === root.picked) ? root.picked : (root.pages[0]?.value ?? "wifi")

    // It opens on the connection in use, and stays where it is while open.
    function settle(): void {
        if (root.visible)
            root.picked = Network.ethernet ? "cable" : !Network.wifiEnabled && MobileData.connected ? "mobile" : "wifi"
    }
    Component.onCompleted: root.settle()
    readonly property bool watching: root.visible
    onWatchingChanged: { NetworkProfiles.watchers += root.watching ? 1 : -1; root.settle() }
    Component.onDestruction: if (root.watching) NetworkProfiles.watchers--

    IrisSegmented {
        visible: root.pages.length > 1
        Layout.fillWidth: true
        implicitHeight: Math.round(32 * root.d)
        accessibleName: Translation.tr("Network")
        options: root.pages
        current: root.page
        onPicked: value => root.picked = value
    }
    Loader {
        Layout.fillWidth: true
        active: root.visible
        sourceComponent: root.page === "cable" ? cable : root.page === "mobile" ? mobile : root.page === "hotspot" ? hotspot : wifi
    }
    Component { id: wifi; IrisNetworkWifi { rowRadius: root.rowRadius } }
    Component { id: cable; IrisNetworkCable { rowRadius: root.rowRadius } }
    Component { id: mobile; IrisNetworkMobile { rowRadius: root.rowRadius } }
    Component { id: hotspot; IrisNetworkHotspot { rowRadius: root.rowRadius } }
}
