import QtQuick
import Afterglow

Window {
    title: "Afterglow Glow"
    visible: true
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.X11BypassWindowManagerHint | Qt.WindowTransparentForInput | Qt.WindowDoesNotAcceptFocus | Qt.Tool
    x: Screen.virtualX; y: Screen.virtualY
    width: Screen.width; height: Screen.height
    Halo { anchors.fill: parent }
}
