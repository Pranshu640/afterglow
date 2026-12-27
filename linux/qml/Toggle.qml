import QtQuick
import QtQuick.Controls.Basic

Switch {
    id: toggle
    implicitHeight: 28
    spacing: 0
    padding: 0
    leftPadding: 0
    indicator: Rectangle {
        x: toggle.width - width; anchors.verticalCenter: parent.verticalCenter
        width: 34; height: 20; radius: 10
        color: toggle.checked ? "#ffffff" : Qt.rgba(1, 1, 1, 0.18)
        border.width: toggle.visualFocus ? 2 : 0; border.color: "#8ab4ff"
        Behavior on color { ColorAnimation { duration: 140 } }
        Rectangle {
            width: 16; height: 16; radius: 8; y: 2
            x: toggle.checked ? 16 : 2
            color: toggle.checked ? "#151515" : "#ffffff"
            Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        }
    }
    contentItem: Text { text: toggle.text; color: "white"; rightPadding: 44; font { family: "Inter"; pixelSize: 13 } verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight }
}
