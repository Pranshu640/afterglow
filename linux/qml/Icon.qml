import QtQuick

Image {
    property string name
    property color ink: "white"
    property real size: 18
    width: size; height: size
    sourceSize: Qt.size(Math.ceil(size * Screen.devicePixelRatio), Math.ceil(size * Screen.devicePixelRatio))
    source: name ? "image://icon/" + name + "/" + ink.toString().slice(-6) : ""
    smooth: true
}
