import QtQuick
import qs.modules.nihil.style

// Mobile signal as four bars, lit up to the strength. All dim while it is off.
Row {
    id: root

    property real strength: 0 // 0 to 100
    property bool lit: true
    property color ink: NihilStyle.text
    property real unit: 1

    spacing: NihilStyle.s(1.5 * root.unit)
    Repeater {
        model: 4
        Rectangle {
            required property int index
            anchors.bottom: parent?.bottom
            width: NihilStyle.s(2.5 * root.unit)
            height: NihilStyle.s((5 + index * 3) * root.unit)
            radius: width / 2
            color: Qt.alpha(root.ink, root.lit && root.strength > index * 25 ? 1 : 0.3)
        }
    }
}
