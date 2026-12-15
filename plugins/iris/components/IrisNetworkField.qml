import QtQuick
import QtQuick.Layouts
import qs.modules.iris.style

// A field of the network pages.
IrisField {
    id: root
    property bool secret: false
    property bool revealed: false
    readonly property real d: IrisStyle.density
    Layout.fillWidth: true
    implicitHeight: Math.round(34 * root.d)
    echoMode: root.secret && !root.revealed ? TextInput.Password : TextInput.Normal
    font.pixelSize: IrisStyle.typeBody
    background: Rectangle {
        radius: IrisStyle.capsule(height)
        color: root.activeFocus ? IrisStyle.fill : IrisStyle.fillQuiet
        border.width: root.activeFocus ? Math.max(1, Math.round(1.5 * root.d)) : 0
        border.color: IrisStyle.tintBorder(IrisStyle.accent)
    }
}
