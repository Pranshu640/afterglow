import QtQuick

Row {
    property real s: 1
    spacing: 2 * s
    Tap { symbol: "minus"; label: "Minimize"; unit: s; size: 16; quiet: true; onClicked: root.showMinimized() }
    Tap { symbol: root.visibility === Window.Maximized || root.visibility === Window.FullScreen ? "corners-in" : "corners-out"; label: root.visibility === Window.Maximized || root.visibility === Window.FullScreen ? "Restore" : "Maximize"; unit: s; size: 16; quiet: true; onClicked: root.toggleMaximized() }
    Tap { symbol: "x"; label: "Close"; unit: s; size: 16; quiet: true; danger: true; onClicked: root.close() }
}
