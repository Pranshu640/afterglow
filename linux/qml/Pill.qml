import QtQuick
import QtQuick.Controls.Basic

AbstractButton {
    id: pill
    property string symbol
    property bool bright: false
    hoverEnabled: true
    implicitHeight: 40
    implicitWidth: row.implicitWidth + 32
    background: Rectangle { radius: 8; color: Qt.rgba(1, 1, 1, pill.bright ? (pill.hovered ? 1 : 0.92) : (pill.hovered ? 0.20 : 0.10)); border.width: pill.visualFocus ? 2 : 0; border.color: "white" }
    contentItem: Item {
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 8
            Icon { visible: pill.symbol; name: pill.symbol; ink: pill.bright ? "#000000" : "#ffffff"; size: 17; anchors.verticalCenter: parent.verticalCenter }
            Text { text: pill.text; color: pill.bright ? "black" : "white"; font { family: "Inter"; pixelSize: 14; weight: Font.DemiBold } anchors.verticalCenter: parent.verticalCenter }
        }
    }
}
