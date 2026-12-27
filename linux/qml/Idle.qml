import QtQuick
import QtQuick.Controls.Basic
import Afterglow

// Nothing is playing yet.
Item {
    id: idle
    property real s: 1
    ArtField { anchors.fill: parent; look: "blur" }
    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.38) }
    Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: "#2e000000" } GradientStop { position: 0.25; color: "transparent" } GradientStop { position: 0.8; color: "#8c000000" } GradientStop { position: 1; color: "#a3000000" } } }
    Column {
        anchors { left: parent.left; leftMargin: parent.width * 0.073; bottom: parent.bottom; bottomMargin: parent.height * 0.16 }
        spacing: 10 * idle.s
        Icon { name: "waveform"; size: 40 * idle.s }
        Text { text: "Afterglow"; color: "white"; font { family: "Inter Display"; pixelSize: 48 * idle.s; weight: Font.DemiBold; letterSpacing: -idle.s } }
        Text { text: "Waiting for playback"; color: Qt.rgba(1, 1, 1, 0.74); font { family: "Inter"; pixelSize: 19 * idle.s; weight: Font.Medium } }
    }
    Column {
        anchors { right: parent.right; rightMargin: parent.width * 0.073; verticalCenter: parent.verticalCenter }
        width: Math.min(420, parent.width * 0.39)
        spacing: 16 * idle.s
        Text { text: player.connected ? "Play something" : "No session bus"; color: "white"; font { family: "Inter Display"; pixelSize: 28 * idle.s; weight: Font.DemiBold } }
        Text { width: parent.width; wrapMode: Text.WordWrap; lineHeight: 1.3; color: Qt.rgba(1, 1, 1, 0.76); font { family: "Inter"; pixelSize: 16 * idle.s }
            text: player.connected ? "Start a song in Spotify, VLC or a browser tab. Afterglow finds it by itself." : "Afterglow finds players over D-Bus, and this session doesn’t have one running." }
        Repeater {
            model: [{ name: "YouTube Music", url: "https://music.youtube.com" }, { name: "Spotify", url: "https://open.spotify.com" }, { name: "Apple Music", url: "https://music.apple.com" }]
            AbstractButton {
                required property var modelData
                width: parent.width; height: 56 * idle.s
                onClicked: Qt.openUrlExternally(modelData.url)
                background: Rectangle { radius: 8 * idle.s; color: Qt.rgba(1, 1, 1, parent.hovered ? 0.12 : 0.07) }
                contentItem: Item {
                    Icon { x: 8; name: "music-notes-fill"; size: 20 * idle.s; anchors.verticalCenter: parent.verticalCenter }
                    Text { x: 44 * idle.s; text: modelData.name; color: "white"; font { family: "Inter"; pixelSize: 16 * idle.s; weight: Font.DemiBold } anchors.verticalCenter: parent.verticalCenter }
                    Icon { name: "arrow-up-right"; size: 16 * idle.s; opacity: 0.62; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } }
                }
            }
        }
    }
}
