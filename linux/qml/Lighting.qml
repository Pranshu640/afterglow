import QtQuick

Column {
    width: 290
    spacing: 10
    Item {
        width: parent.width; height: 20
        Text { text: "Edge lighting"; color: "white"; font { family: "Inter"; pixelSize: 14; weight: Font.DemiBold } anchors.verticalCenter: parent.verticalCenter }
        Row { anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 4; Repeater { model: mood.swatches; Rectangle { required property color modelData; width: 12; height: 12; radius: 6; color: modelData } } }
    }
    Knob { width: parent.width; label: "Glow"; value: mood.intensity; onMoved: v => mood.intensity = v }
    Knob { width: parent.width; label: "Width"; from: 1; to: 9; value: mood.thickness; onMoved: v => mood.thickness = v }
    Toggle { width: parent.width; text: "Animate during playback"; checked: mood.motion; onToggled: mood.motion = checked }
    Toggle { width: parent.width; text: "Side waveforms"; checked: mood.showWaves; onToggled: mood.showWaves = checked }
    Knob { visible: mood.showWaves; width: parent.width; label: "Wave height"; from: 0.08; value: mood.waves; onMoved: v => mood.waves = v }
    Item {
        width: parent.width; height: 30
        Text { id: beat; text: Math.round(rhythm.bpm) + " BPM"; color: "white"; font { family: "Inter"; pixelSize: 13; weight: Font.DemiBold } anchors.verticalCenter: parent.verticalCenter }
        Text { anchors { left: beat.right; leftMargin: 6; verticalCenter: parent.verticalCenter } text: rhythm.origin; color: Qt.rgba(1, 1, 1, 0.6); font { family: "Inter"; pixelSize: 13 } }
        Row {
            anchors.right: parent.right
            spacing: 6
            Pill { text: "Tap tempo"; implicitHeight: 28; implicitWidth: 88; onClicked: rhythm.tap(); scale: pressed ? 0.96 : 1 }
            Pill { text: "Auto"; implicitHeight: 28; implicitWidth: 54; onClicked: rhythm.automatic() }
        }
    }
    Knob { width: parent.width; label: "Tempo"; from: 45; to: 220; value: rhythm.bpm; onMoved: v => rhythm.set(v) }
    Toggle { width: parent.width; text: "Live rhythm for this app"; checked: rhythm.live; onToggled: { player.toggleLive(); checked = Qt.binding(() => rhythm.live) } }
    Text { width: parent.width; wrapMode: Text.WordWrap; color: Qt.rgba(1, 1, 1, 0.6); font { family: "Inter"; pixelSize: 12 } text: rhythm.status || "Hears only this player on this computer, including other tabs of the same browser. Nothing is saved." }
    Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.1) }
    Toggle { width: parent.width; text: "Glow around main display"; checked: mood.desktop; onToggled: mood.desktop = checked }
    Segments { width: parent.width; options: ["From cover", "Custom"]; current: mood.custom ? "Custom" : "From cover"; onPicked: o => mood.custom = o === "Custom" }
    Knob { visible: mood.custom; width: parent.width; label: "First hue"; swatch: Qt.hsva(mood.primary, 0.84, 1, 1); value: mood.primary; onMoved: v => mood.primary = v }
    Knob { visible: mood.custom; width: parent.width; label: "Second hue"; swatch: Qt.hsva(mood.secondary, 0.84, 1, 1); value: mood.secondary; onMoved: v => mood.secondary = v }
}
