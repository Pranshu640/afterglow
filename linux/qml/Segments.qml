import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: group
    property var options: []
    property string current
    signal picked(string option)
    implicitHeight: 28
    radius: 7
    color: Qt.rgba(1, 1, 1, 0.09)
    Row {
        anchors.fill: parent
        Repeater {
            model: group.options
            AbstractButton {
                required property string modelData
                width: group.width / group.options.length; height: group.height
                onClicked: group.picked(modelData)
                Accessible.name: modelData
                background: Rectangle { anchors { fill: parent; margins: 2 } radius: 5; color: Qt.rgba(1, 1, 1, group.current === modelData ? 0.24 : parent.hovered ? 0.08 : 0) }
                contentItem: Text { text: modelData; color: "white"; font { family: "Inter"; pixelSize: 12; weight: group.current === modelData ? Font.DemiBold : Font.Normal } horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
            }
        }
    }
}
