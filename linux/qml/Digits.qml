import QtQuick

// A time whose digits all take the same width, so it doesn't shake as it counts.
Row {
    property string text
    property real size: 12
    property color ink: Qt.rgba(1, 1, 1, 0.74)
    FontMetrics { id: metrics; font { family: "Inter"; pixelSize: size; weight: Font.Medium } }
    Repeater {
        model: text.length
        Text {
            required property int index
            text: parent.text.charAt(index)
            width: /[0-9]/.test(text) ? metrics.advanceWidth("0") : implicitWidth
            horizontalAlignment: Text.AlignHCenter
            color: ink
            font: metrics.font
        }
    }
}
