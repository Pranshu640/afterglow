import QtQuick
import QtQuick.Controls.Basic

MenuItem {
    id: item
    property string hint
    implicitHeight: visible ? 30 : 0
    implicitWidth: 260
    leftPadding: 12; rightPadding: 12
    indicator: Icon { visible: item.checkable && item.checked; name: "check-bold"; size: 13; x: 10; anchors.verticalCenter: parent.verticalCenter }
    arrow: Icon { visible: item.subMenu; name: "caret-right"; size: 12; x: item.width - 22; anchors.verticalCenter: parent.verticalCenter }
    contentItem: Item {
        Text { anchors { left: parent.left; leftMargin: 18; right: tip.left; verticalCenter: parent.verticalCenter } text: item.text; elide: Text.ElideRight; color: Qt.rgba(1, 1, 1, item.enabled ? 1 : 0.46); font { family: "Inter"; pixelSize: 13 } }
        Text { id: tip; anchors { right: parent.right; rightMargin: item.subMenu ? 18 : 0; verticalCenter: parent.verticalCenter } text: item.hint; color: Qt.rgba(1, 1, 1, 0.46); font { family: "Inter"; pixelSize: 12 } }
    }
    background: Rectangle { anchors { fill: parent; leftMargin: 5; rightMargin: 5 } radius: 6; color: Qt.rgba(1, 1, 1, item.highlighted && item.enabled ? 0.12 : 0) }
}
