pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.iris.style

// What a device asks while it pairs: whether two codes match, its code, or leave to pair at all.
Rectangle {
    id: root

    readonly property real d: IrisStyle.density
    property real rowRadius: IrisStyle.radiusTile
    readonly property var ask: BluetoothPairing.ask
    readonly property string kind: root.ask?.kind ?? ""
    readonly property bool typed: root.kind === "pin" || root.kind === "passkey"
    readonly property string name: BluetoothPairing.nameOf(BluetoothPairing.deviceAt(root.ask?.device ?? ""))
    onAskChanged: code.text = ""
    onTypedChanged: if (root.typed) focusLater.restart()
    Timer { id: focusLater; interval: 50; onTriggered: code.forceActiveFocus() }

    function accept(): void { if (!root.typed || code.text.length > 0) BluetoothPairing.answer(true, code.text) }

    visible: root.ask !== null
    Layout.fillWidth: true
    implicitHeight: content.implicitHeight + 24 * root.d
    radius: root.rowRadius
    color: IrisStyle.fill

    ColumnLayout {
        id: content
        x: 12 * root.d
        y: 12 * root.d
        width: parent.width - 24 * root.d
        spacing: 8 * root.d
        IrisText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: root.kind === "confirm" ? Translation.tr("Does %1 show this code?").arg(root.name)
                : root.kind === "show" ? Translation.tr("Type this code on %1, then Enter").arg(root.name)
                : root.kind === "service" ? Translation.tr("%1 wants to connect").arg(root.name)
                : root.kind === "allow" ? Translation.tr("%1 wants to pair").arg(root.name)
                : Translation.tr("Type the code of %1. Without a screen it is often 0000 or 1234.").arg(root.name)
        }
        IrisText {
            visible: text.length > 0
            Layout.alignment: Qt.AlignHCenter
            role: IrisText.Metric
            text: root.ask?.code ?? ""
            font.letterSpacing: 3 * root.d
        }
        IrisNetworkField {
            id: code
            visible: root.typed
            placeholderText: Translation.tr("Code")
            onAccepted: root.accept()
            Keys.onEscapePressed: BluetoothPairing.answer(false, "")
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6 * root.d
            uniformCellSizes: true
            component Key: IrisButton {
                Layout.fillWidth: true
                implicitHeight: Math.round(34 * root.d)
                buttonRadius: IrisStyle.capsule(height)
                buttonRadiusPressed: IrisStyle.capsule(height)
            }
            Key {
                text: root.kind === "show" ? Translation.tr("Cancel") : root.kind === "confirm" ? Translation.tr("No") : root.typed ? Translation.tr("Cancel") : Translation.tr("Refuse")
                onClicked: BluetoothPairing.answer(false, "")
            }
            Key {
                visible: root.kind !== "show"
                emphasized: true
                enabled: !root.typed || code.text.length > 0
                text: root.kind === "confirm" ? Translation.tr("Yes, pair") : root.typed ? Translation.tr("Pair") : Translation.tr("Allow")
                onClicked: root.accept()
            }
        }
    }
}
