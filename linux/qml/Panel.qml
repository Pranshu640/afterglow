import QtQuick
import QtQuick.Controls.Basic

Popup {
    padding: 18
    modal: false
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle { radius: 12; color: "#f01c1c1e"; border.color: Qt.rgba(1, 1, 1, 0.12) }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 } NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 160; easing.type: Easing.OutCubic } }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 90 } }
}
