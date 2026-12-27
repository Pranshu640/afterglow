import QtQuick
import Afterglow

Window {
    title: "Afterglow Overlay"
    visible: true
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.X11BypassWindowManagerHint | Qt.WindowTransparentForInput | Qt.WindowDoesNotAcceptFocus | Qt.Tool
    x: Screen.virtualX + Screen.width * 0.1
    y: Screen.virtualY + Screen.height * 0.31
    width: Screen.width * 0.8; height: Screen.height * 0.47
    LyricStage { anchors.fill: parent; mode: "Video"; overlay: true }
}
