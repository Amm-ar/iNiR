import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// A key of the mobile window: a glyph, a word or both.
RippleButton {
    id: root

    property string glyph: ""
    property string label: ""
    property bool strong: false
    readonly property color ink: root.strong || root.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1

    implicitHeight: 38
    implicitWidth: root.label.length > 0 ? row.implicitWidth + 28 : 38
    buttonRadius: Appearance.rounding.full
    colBackground: root.strong ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
    colBackgroundHover: root.strong ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer2Hover
    Accessible.name: root.label || root.glyph

    contentItem: Item {
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 8
            MaterialSymbol {
                visible: root.glyph.length > 0
                anchors.verticalCenter: parent.verticalCenter
                text: root.glyph
                iconSize: 20
                color: root.ink
            }
            StyledText {
                visible: root.label.length > 0
                anchors.verticalCenter: parent.verticalCenter
                text: root.label
                color: root.ink
            }
        }
    }
}
