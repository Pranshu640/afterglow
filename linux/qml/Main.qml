import QtQuick

Window {
    id: root
    title: "Afterglow"
    color: "black"
    flags: Qt.Window | Qt.FramelessWindowHint | Qt.WindowMinMaxButtonsHint | Qt.WindowCloseButtonHint
    Component.onCompleted: { // set once, so a resize or full screen keeps the size it is given
        width = Math.min(1230, Screen.desktopAvailableWidth * 0.88, Screen.desktopAvailableHeight * 1.36)
        height = width * 0.65
        visible = true
    }
    minimumWidth: 820; minimumHeight: 510
    onClosing: app.Quit()
    function toggleMaximized() { if (visibility === Window.Maximized || visibility === Window.FullScreen) showNormal(); else showMaximized() }
    function toggleFull() { if (visibility === Window.FullScreen) showNormal(); else showFullScreen() }
    Stage { id: stage; anchors.fill: parent }

    // The window has no frame of its own, so its edges are handles.
    Repeater {
        model: root.visibility === Window.Windowed ? [Qt.LeftEdge, Qt.RightEdge, Qt.TopEdge, Qt.BottomEdge, Qt.LeftEdge | Qt.TopEdge, Qt.RightEdge | Qt.TopEdge, Qt.LeftEdge | Qt.BottomEdge, Qt.RightEdge | Qt.BottomEdge] : []
        MouseArea {
            required property int modelData
            readonly property bool corner: (modelData & (Qt.LeftEdge | Qt.RightEdge)) && (modelData & (Qt.TopEdge | Qt.BottomEdge))
            readonly property int grip: corner ? 12 : 5
            x: modelData & Qt.RightEdge ? root.width - grip : 0
            y: modelData & Qt.BottomEdge ? root.height - grip : 0
            width: modelData & (Qt.LeftEdge | Qt.RightEdge) ? grip : root.width
            height: modelData & (Qt.TopEdge | Qt.BottomEdge) ? grip : root.height
            cursorShape: corner ? (modelData === (Qt.LeftEdge | Qt.TopEdge) || modelData === (Qt.RightEdge | Qt.BottomEdge) ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor) : modelData & (Qt.LeftEdge | Qt.RightEdge) ? Qt.SizeHorCursor : Qt.SizeVerCursor
            onPressed: root.startSystemResize(modelData)
        }
    }
    Shortcut { sequence: "Space"; onActivated: player.playPause() }
    Shortcut { sequence: "Left"; onActivated: player.skip(-10) }
    Shortcut { sequence: "Right"; onActivated: player.skip(10) }
    Shortcut { sequences: ["[", "Ctrl+["]; onActivated: player.adjustTiming(1) }
    Shortcut { sequences: ["]", "Ctrl+]"]; onActivated: player.adjustTiming(-1) }
    Shortcut { sequence: "Ctrl+0"; onActivated: player.adjustTiming(0) }
    Shortcut { sequence: "Ctrl+L"; onActivated: player.page = player.page === "lyrics" ? "artwork" : "lyrics" }
    Shortcut { sequence: "Ctrl+J"; onActivated: player.page = player.page === "queue" ? "artwork" : "queue" }
    Shortcut { sequence: "Ctrl+E"; onActivated: player.page = player.page === "artwork" ? "album" : "artwork" }
    Shortcut { sequence: "Ctrl+2"; onActivated: app.Mini() }
    Shortcut { sequences: ["F11", "Ctrl+F"]; onActivated: root.toggleFull() }
    Shortcut { sequence: "Escape"; enabled: root.visibility === Window.FullScreen; onActivated: root.showNormal() }
    Shortcut { sequence: "Ctrl+O"; onActivated: stage.pick() }
    Shortcut { sequences: ["Ctrl+Q", "Ctrl+W"]; onActivated: app.Quit() }
}
