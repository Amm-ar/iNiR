pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common

// Battery health, its daily history and the charge thresholds, over the focused screen. Esc or a click outside closes.
Scope {
    id: root

    property bool open: false
    onOpenChanged: if (root.open) BatteryCare.refresh()

    /// Battery care: health, history and charge thresholds.
    ///
    /// ```kdl
    /// Mod+B { spawn "inir" "battery-care" "toggle"; }
    /// ```
    IpcHandler {
        target: "battery-care"
        /// Open or close it
        function toggle(): void { root.open = !root.open }
        /// Open it
        function open(): void { root.open = true }
        /// Close it
        function close(): void { root.open = false }
    }

    LazyLoader {
        active: root.open
        PanelWindow {
            id: win
            screen: GlobalStates.focusedScreen
            color: "transparent"
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "inir:battery-care"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            MouseArea { anchors.fill: parent; onClicked: root.open = false }
            Item {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: root.open = false
            }

            Rectangle {
                id: card
                anchors.centerIn: parent
                width: 860
                height: body.implicitHeight + 48
                radius: 28
                color: Appearance.colors.colLayer1
                border.width: 1
                border.color: Qt.alpha(Appearance.colors.colOnLayer1, 0.08)
                MouseArea { anchors.fill: parent } // clicks on the card stay on it

                Column {
                    id: body
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
                    spacing: 18

                    Row {
                        width: parent.width
                        Text {
                            width: parent.width - level.width
                            text: Translation.tr("Battery")
                            color: Appearance.colors.colOnLayer1
                            font.family: Appearance.font.family.title
                            font.pixelSize: 22
                        }
                        Text {
                            id: level
                            text: Battery.available ? `${Math.round(Battery.percentage * 100)}%` : ""
                            color: Appearance.colors.colSubtext
                            font.family: Appearance.font.family.main
                            font.pixelSize: 15
                        }
                    }

                    Row {
                        width: parent.width
                        spacing: 40
                        Column {
                            width: (parent.width - parent.spacing) / 2
                            spacing: 18
                            HealthBlock { width: parent.width }
                            HistoryChart { width: parent.width; height: 56 }
                            ThresholdBlock { width: parent.width }
                        }
                        Column {
                            width: (parent.width - parent.spacing) / 2
                            spacing: 18
                            SaverBlock { width: parent.width }
                            ThermalBlock { width: parent.width }
                        }
                    }
                }
            }
        }
    }

    component Label: Text {
        color: Appearance.colors.colSubtext
        font.family: Appearance.font.family.main
        font.pixelSize: 13
        wrapMode: Text.WordWrap
    }

    component HealthBlock: Column {
        spacing: 2
        Text {
            text: BatteryCare.healthKnown ? `${Math.round(BatteryCare.health * 100)}%` : "—"
            color: Appearance.colors.colPrimary
            font.family: Appearance.font.family.title
            font.pixelSize: 48
            font.weight: Font.DemiBold
        }
        Label {
            width: parent.width
            text: !BatteryCare.healthKnown ? Translation.tr("Health unknown")
                : Translation.tr("Health · %1 of %2 Wh design").arg(BatteryCare.energyFull.toFixed(1)).arg(BatteryCare.energyFullDesign.toFixed(1))
                    + (BatteryCare.cycleCount >= 0 ? " · " + Translation.tr("%1 cycles").arg(BatteryCare.cycleCount) : "")
        }
    }

    // Health over the recorded days; a single day shows as a dot.
    component HistoryChart: Item {
        id: chart
        readonly property var points: BatteryCare.history.map(e => Number(e.health)).filter(v => !isNaN(v))
        Label {
            anchors.centerIn: parent
            visible: chart.points.length < 2
            text: chart.points.length === 0 ? Translation.tr("History starts today") : Translation.tr("History: one day so far")
        }
        Canvas {
            anchors.fill: parent
            visible: chart.points.length >= 2
            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const pts = chart.points
                if (pts.length < 2) return
                const lo = Math.min(...pts) - 1, hi = Math.max(...pts) + 1
                ctx.strokeStyle = Appearance.colors.colPrimary
                ctx.lineWidth = 2
                ctx.beginPath()
                pts.forEach((v, i) => {
                    const x = i / (pts.length - 1) * width
                    const y = height - (v - lo) / (hi - lo) * height
                    if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y)
                })
                ctx.stroke()
            }
            Connections { target: BatteryCare; function onHistoryChanged(): void { parent.requestPaint() } }
        }
    }

    component ThresholdBlock: Column {
        spacing: 10
        visible: BatteryCare.thresholdsSupported
        Label {
            width: parent.width
            text: Translation.tr("Charge limit") + " · " + (BatteryCare.startSupported
                ? `${BatteryCare.startThreshold}–${BatteryCare.stopThreshold}%` : `${BatteryCare.stopThreshold}%`)
                + (BatteryCare.fullOnceActive ? " · " + Translation.tr("charging to 100% once") : "")
        }
        Row {
            spacing: 8
            Choice { name: "lifespan"; label: Translation.tr("Lifespan"); range: "50–60" }
            Choice { name: "balanced"; label: Translation.tr("Balanced"); range: "75–80" }
            Choice { name: "full"; label: Translation.tr("Full"); range: "95–100" }
        }
        Button {
            width: parent.width
            text: BatteryCare.fullOnceActive ? Translation.tr("Cancel charging to 100%") : Translation.tr("Charge to 100% once")
            enabled: BatteryCare.fullOnceActive || Battery.isPluggedIn
            onClicked: BatteryCare.fullOnceActive ? BatteryCare.cancelFullOnce() : BatteryCare.startFullOnce()
        }
        Label {
            width: parent.width
            visible: !BatteryCare.fullOnceActive && !Battery.isPluggedIn
            text: Translation.tr("Plug in the charger to charge to 100% once")
        }
        Label {
            width: parent.width
            visible: !BatteryCare.helperInstalled
            text: Translation.tr("Changing the limit asks for your password until setup installs the threshold helper")
        }
    }

    // What changes on battery (PowerSaver); each row writes battery.saver.<key>.
    component SaverBlock: Column {
        id: saver
        spacing: 10
        Label {
            width: parent.width
            text: Translation.tr("On battery") + " · " + (!PowerSaver.enabled ? Translation.tr("off")
                : PowerSaver.active ? Translation.tr("saving now") : Translation.tr("waiting for battery"))
        }
        Button {
            width: parent.width
            height: 44
            selected: PowerSaver.enabled
            text: !PowerSaver.enabled ? Translation.tr("Battery saver off")
                : PowerSaver.active ? Translation.tr("Battery saver on · saving now")
                : Translation.tr("Battery saver on · starts when you unplug")
            onClicked: Config.setNestedValue("battery.saver.enable", !PowerSaver.enabled)
        }
        OptionRow {
            width: parent.width
            visible: PowerSaver.enabled
            title: Translation.tr("Screen brightness")
            key: "brightness"
            values: [0, 30, 40, 60]
            names: [Translation.tr("Keep"), "30%", "40%", "60%"]
        }
        OptionRow {
            width: parent.width
            visible: PowerSaver.enabled && WindowOpacity.available
            title: Translation.tr("See-through windows")
            key: "solidWindows"
            values: [true, false]
            names: [Translation.tr("Solid"), Translation.tr("Keep")]
        }
        OptionRow {
            width: parent.width
            visible: PowerSaver.enabled && CompositorService.niriNative
            title: Translation.tr("Window animations")
            key: "noAnimations"
            values: [true, false]
            names: [Translation.tr("Off"), Translation.tr("Keep")]
        }
        OptionRow {
            width: parent.width
            visible: PowerSaver.enabled && PowerSaver.helperInstalled
            title: Translation.tr("GPU speed")
            key: "gpuMaxMhz"
            values: [0, 1000, 800, 600]
            names: [Translation.tr("No cap"), "1000 MHz", "800 MHz", "600 MHz"]
        }
        OptionRow {
            width: parent.width
            visible: PowerSaver.enabled && PowerSaver.helperInstalled && /cpu=/.test(PowerSaver.limits)
            title: Translation.tr("CPU speed")
            key: "cpuMaxMhz"
            values: [0, 2000, 1600, 1200]
            names: [Translation.tr("No cap"), "2.0 GHz", "1.6 GHz", "1.2 GHz"]
        }
        OptionRow {
            width: parent.width
            visible: PowerSaver.enabled && PowerSaver.helperInstalled && /devices=/.test(PowerSaver.limits)
            title: Translation.tr("Idle devices sleep")
            key: "deviceSaving"
            values: [true, false]
            names: [Translation.tr("On"), Translation.tr("Off")]
        }
        Label {
            width: parent.width
            visible: PowerSaver.enabled && PowerSaver.helperInstalled && !/cpu=/.test(PowerSaver.limits)
            text: Translation.tr("CPU speed and idle devices appear once the updated power helper is installed")
        }
        OptionRow {
            width: parent.width
            visible: PowerSaver.enabled && PowerSaver.helperInstalled
            title: Translation.tr("CPU turbo")
            key: "cpuTurbo"
            values: [true, false]
            names: [Translation.tr("On"), Translation.tr("Off")]
        }
        Label {
            width: parent.width
            visible: PowerSaver.enabled && !PowerSaver.helperInstalled
            text: Translation.tr("GPU speed and CPU turbo appear once setup installs the power helper")
        }
    }

    // Readings update faster while this is open.
    component ThermalBlock: Column {
        spacing: 8
        Component.onCompleted: Thermals.watchers++
        Component.onDestruction: Thermals.watchers--
        Label {
            width: parent.width
            text: Translation.tr("Temperature") + " · " + Translation.tr("CPU %1°C").arg(Math.round(Thermals.cpuC))
                + (Thermals.ssdC >= 0 ? " · " + Translation.tr("SSD %1°C").arg(Math.round(Thermals.ssdC)) : "")
                + (Thermals.fanRpm >= 0 ? " · " + Translation.tr("fan %1 rpm").arg(Thermals.fanRpm) : "")
        }
        Row {
            id: fanRow
            width: parent.width
            spacing: 6
            visible: Thermals.fanAvailable
            readonly property var names: ({ auto: Translation.tr("Fan auto"), quiet: Translation.tr("Fan quiet"), off: Translation.tr("Fan off") })
            Repeater {
                model: Thermals.modes
                Button {
                    required property string modelData
                    width: (fanRow.width - 12) / 3
                    height: 36
                    text: fanRow.names[modelData]
                    selected: Thermals.mode === modelData
                    onClicked: Config.setNestedValue("thermals.fan", modelData)
                }
            }
        }
        Label {
            width: parent.width
            visible: Thermals.fanAvailable && Thermals.mode !== "auto"
            text: Thermals.hot ? Translation.tr("Warm: the fan is on auto until the CPU is below %1°C").arg(Thermals.coolC)
                : Translation.tr("Goes to auto at %1°C").arg(Thermals.hotC)
        }
        Label {
            width: parent.width
            visible: !Thermals.fanAvailable
            text: Translation.tr("Fan modes need thinkpad_acpi fan_control=1 and the power helper")
        }
    }

    component OptionRow: Column {
        id: optionRow
        required property string title
        required property string key
        required property var values
        required property var names
        spacing: 6
        Label { text: optionRow.title }
        Row {
            spacing: 6
            Repeater {
                model: optionRow.values.length
                Button {
                    required property int index
                    width: (optionRow.width - 6 * (optionRow.values.length - 1)) / optionRow.values.length
                    height: 36
                    selected: (Config.options?.battery?.saver?.[optionRow.key]) === optionRow.values[index]
                    text: optionRow.names[index]
                    onClicked: Config.setNestedValue("battery.saver." + optionRow.key, optionRow.values[index])
                }
            }
        }
    }

    component Choice: Button {
        id: choice
        required property string name
        required property string label
        required property string range
        width: 116
        selected: BatteryCare.preset === choice.name && !BatteryCare.fullOnceActive
        text: `${choice.label}\n${choice.range}%`
        onClicked: BatteryCare.applyPreset(choice.name)
    }

    component Button: Rectangle {
        id: button
        property string text: ""
        property bool selected: false
        property bool enabled: true
        signal clicked()
        height: 52
        radius: 16
        opacity: button.enabled ? 1 : 0.5
        color: button.selected ? Appearance.colors.colPrimary
            : hover.containsMouse && button.enabled ? Appearance.colors.colLayer2Hover : Appearance.colors.colLayer2
        Text {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            text: button.text
            color: button.selected ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
            font.family: Appearance.font.family.main
            font.pixelSize: 13
        }
        MouseArea {
            id: hover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: button.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (button.enabled) button.clicked()
        }
    }
}
