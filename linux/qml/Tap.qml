import QtQuick
import QtQuick.Controls.Basic

// A button in the player: an icon that brightens, with a line under it while its view is open.
AbstractButton {
    id: key
    property string symbol
    property string label
    property real unit: 1
    property real size: 18
    property bool selected: false
    property bool primary: false
    property bool quiet: false
    property bool danger: false
    width: (primary ? 48 : 36) * unit
    height: width
    hoverEnabled: true
    Accessible.name: label
    Accessible.role: Accessible.Button
    property bool open: false             // its own popover is showing
    ToolTip {
        visible: key.hovered && key.label && !key.primary && !key.open && !key.pressed
        delay: 700
        text: key.label
        y: key.mapToItem(null, 0, 0).y < 120 ? key.height + 6 : -height - 6
        padding: 0
        background: Rectangle { radius: 6; color: "#f41c1c1e"; border.color: Qt.rgba(1, 1, 1, 0.12) }
        contentItem: Text { leftPadding: 9; rightPadding: 9; topPadding: 5; bottomPadding: 6; text: key.label; color: "white"; font { family: "Inter"; pixelSize: 12 } }
    }
    background: Rectangle {
        radius: key.primary ? width / 2 : 8 * key.unit
        color: key.primary ? Qt.rgba(1, 1, 1, key.hovered ? 1 : 0.94) : key.danger && key.hovered ? "#d0342c" : Qt.rgba(1, 1, 1, key.hovered ? 0.13 : 0)
        Behavior on color { ColorAnimation { duration: 140 } }
        border.width: key.visualFocus ? 2 : 0
        border.color: "#ffffff"
    }
    contentItem: Item {
        Icon {
            anchors.centerIn: parent
            name: key.symbol
            size: key.size * key.unit
            ink: key.primary ? "#171717" : "#ffffff"
            opacity: key.primary ? 1 : key.selected || key.hovered ? 1 : key.quiet ? 0.66 : 0.86
        }
        Rectangle {
            visible: key.selected
            width: 16 * key.unit; height: 2; radius: 1
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 * key.unit }
        }
    }
}
