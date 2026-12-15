import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// A line to type in.
Rectangle {
    id: root

    property alias text: input.text
    property alias inputMethodHints: input.inputMethodHints
    property string placeholder: ""
    readonly property bool typing: input.activeFocus
    signal accepted()
    function take(): void { input.forceActiveFocus() }

    implicitHeight: 42
    implicitWidth: 220
    radius: Appearance.rounding.small
    color: Appearance.colors.colLayer2
    border.width: input.activeFocus ? 2 : 0
    border.color: Appearance.colors.colPrimary

    StyledTextInput {
        id: input
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        selectByMouse: true
        activeFocusOnTab: true
        Accessible.name: root.placeholder
        onAccepted: root.accepted()
    }
    StyledText {
        anchors.fill: input
        verticalAlignment: Text.AlignVCenter
        visible: input.text.length === 0
        text: root.placeholder
        color: Appearance.colors.colSubtext
        elide: Text.ElideRight
    }
}
