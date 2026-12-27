import QtQuick
import Afterglow

Window {
    id: root
    title: "Afterglow Mini"
    visible: true
    color: app.compositing ? "transparent" : "black"
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.X11BypassWindowManagerHint | Qt.Tool
    width: 356; height: 128
    x: Screen.virtualX + Screen.width - width - 24
    y: Screen.virtualY + 56
    property real place: 0
    Timer { interval: 500; repeat: true; running: true; triggeredOnStart: true; onTriggered: root.place = player.position() }
    Rectangle {
        id: card
        anchors.fill: parent
        radius: app.compositing ? 20 : 0
        color: "black"
        ArtField { anchors.fill: parent; look: "blur"; radius: card.radius }
        Rectangle { anchors.fill: parent; radius: card.radius; color: Qt.rgba(0, 0, 0, 0.56) }
        MouseArea {
            anchors.fill: parent
            property point down
            onPressed: mouse => down = Qt.point(mouse.x, mouse.y)
            onPositionChanged: mouse => { root.x += mouse.x - down.x; root.y += mouse.y - down.y }
        }
        Sleeve { x: 18; y: 16; width: 76; height: 76; square: true; radius: 6 }
        Column {
            x: 110; y: 15
            width: 194
            spacing: 2
            Text { width: parent.width; elide: Text.ElideRight; text: player.present ? player.title : "Afterglow"; color: "white"; font { family: "Inter"; pixelSize: 15; weight: Font.Bold } }
            Text { width: parent.width; elide: Text.ElideRight; text: player.present ? player.artist : "Waiting for media"; color: Qt.rgba(1, 1, 1, 0.7); font { family: "Inter"; pixelSize: 13; weight: Font.Medium } }
            Row {
                topPadding: 4
                x: -6
                Tap { symbol: player.canPrevious ? "skip-back-fill" : "clock-counter-clockwise"; label: "Back"; unit: 0.92; enabled: player.canPrevious || player.seekable; opacity: enabled ? 1 : 0.34; onClicked: player.canPrevious ? player.previous() : player.skip(-15) }
                Tap { symbol: player.playing ? "pause-fill" : "play-fill"; label: player.playing ? "Pause" : "Play"; unit: 0.92; size: 24; enabled: player.present; onClicked: player.playPause() }
                Tap { symbol: player.canNext ? "skip-forward-fill" : "clock-clockwise"; label: "Forward"; unit: 0.92; enabled: player.canNext || player.seekable; opacity: enabled ? 1 : 0.34; onClicked: player.canNext ? player.next() : player.skip(15) }
            }
        }
        Column {
            anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 14 }
            spacing: 8
            Tap { symbol: "x"; label: "Hide"; unit: 0.72; onClicked: Qt.quit() }
            Tap { symbol: "arrows-out-simple"; label: "Expand"; unit: 0.72; onClicked: app.tellMain("Show") }
        }
        Bar { anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 18; bottomMargin: 8 } thickness: 2.6; label: "Seek"; active: player.seekable; value: player.duration > 0 ? root.place / player.duration : 0; onCommitted: f => { player.seek(f * player.duration); root.place = player.position() } }
        Halo { anchors.fill: parent; small: true; radius: card.radius }
    }
}
