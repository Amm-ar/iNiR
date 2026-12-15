pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common.widgets
import qs.modules.iris.style

// A row of the network pages: a glyph, a name, a quiet detail and, for what has more to it, a chevron of its own.
Item {
    id: root

    property string glyph: ""
    property string label: ""
    property string detail: ""
    property string mark: ""
    property bool lit: false
    property bool available: true
    property bool expandable: false
    property bool open: false
    property real rowRadius: IrisStyle.radiusTile
    readonly property real d: IrisStyle.density
    signal tapped()
    signal expanded()

    Layout.fillWidth: true
    implicitHeight: Math.round(40 * root.d)

    IrisButton {
        anchors.fill: parent
        quiet: true
        buttonRadius: root.rowRadius
        enabled: root.available
        Accessible.name: root.label
        onClicked: root.tapped()
        altAction: () => { if (root.expandable) root.expanded() }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10 * root.d
            anchors.rightMargin: (root.expandable ? 42 : 10) * root.d
            spacing: 10 * root.d
            MaterialSymbol {
                text: root.glyph
                iconSize: Math.round(19 * root.d)
                color: root.lit ? IrisStyle.accent : IrisStyle.text
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: -2
                IrisText {
                    Layout.fillWidth: true
                    text: root.label
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.lit ? IrisStyle.accent : IrisStyle.text
                }
                IrisText {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: root.detail
                    role: IrisText.Meta
                    elide: Text.ElideRight
                }
            }
            MaterialSymbol {
                visible: root.mark.length > 0
                text: root.mark
                iconSize: Math.round((root.lit ? 17 : 13) * root.d)
                color: root.lit ? IrisStyle.accent : IrisStyle.textTertiary
            }
        }
    }
    IrisIconButton {
        visible: root.expandable
        anchors.right: parent.right
        anchors.rightMargin: 4 * root.d
        anchors.verticalCenter: parent.verticalCenter
        buttonRadius: root.rowRadius
        materialIcon: root.open ? "expand_less" : "expand_more"
        Accessible.name: Translation.tr("Details")
        onClicked: root.expanded()
    }
}
