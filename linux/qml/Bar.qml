import QtQuick

Item {
    id: bar
    property real value: 0
    property real thickness: 3
    property bool active: true
    property string label
    property real drag: -1
    readonly property bool focusing: active && (area.containsMouse || drag >= 0)
    readonly property real shown: Math.min(1, Math.max(0, drag >= 0 ? drag : value))
    signal changing(real fraction)
    signal committed(real fraction)
    implicitHeight: 19
    Accessible.role: Accessible.Slider
    Accessible.name: label
    Rectangle {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: bar.thickness + (bar.focusing ? 2 : 0); radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.26)
        Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
        Rectangle { width: parent.width * bar.shown; height: parent.height; radius: height / 2; color: Qt.rgba(1, 1, 1, bar.focusing ? 1 : 0.88) }
    }
    Rectangle {
        width: 12; height: 12; radius: 6
        x: bar.width * bar.shown - 6
        anchors.verticalCenter: parent.verticalCenter
        opacity: bar.focusing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: bar.active
        preventStealing: true
        function spot(x) { return Math.min(1, Math.max(0, x / width)) }
        onPressed: mouse => { bar.drag = spot(mouse.x); bar.changing(bar.drag) }
        onPositionChanged: mouse => { if (pressed) { bar.drag = spot(mouse.x); bar.changing(bar.drag) } }
        onReleased: { bar.committed(bar.drag); bar.drag = -1 }
        onCanceled: bar.drag = -1
    }
}
