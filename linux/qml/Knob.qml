import QtQuick

// A label with a slider for the popovers.
Item {
    id: dial
    property string label
    property real from: 0
    property real to: 1
    property real value
    property color swatch: "transparent"
    signal moved(real v)
    implicitHeight: 24
    Rectangle { id: dot; visible: dial.swatch.a > 0; width: 14; height: 14; radius: 7; color: dial.swatch; anchors.verticalCenter: parent.verticalCenter }
    Text { id: name; visible: !dot.visible; text: dial.label; color: "white"; font { family: "Inter"; pixelSize: 13 } anchors.verticalCenter: parent.verticalCenter }
    Bar {
        anchors { left: parent.left; leftMargin: dot.visible ? 26 : 92; right: parent.right; verticalCenter: parent.verticalCenter }
        label: dial.label
        thickness: 4
        value: (dial.value - dial.from) / (dial.to - dial.from)
        onChanging: v => dial.moved(dial.from + v * (dial.to - dial.from))
    }
}
