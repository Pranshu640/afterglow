import QtQuick
import QtQuick.Controls.Basic

Menu {
    id: list
    topPadding: 6; bottomPadding: 6
    overlap: 4
    focus: true
    implicitWidth: 270
    delegate: Choice {}
    background: Rectangle { implicitWidth: 270; radius: 11; color: "#f41c1c1e"; border.color: Qt.rgba(1, 1, 1, 0.12) }
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 110 } }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 90 } }
}
