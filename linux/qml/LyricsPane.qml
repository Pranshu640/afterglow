import QtQuick
import Afterglow

Item {
    id: pane
    property real s: 1
    signal openFile()
    FlowView {
        id: flow
        anchors.fill: parent
        visible: player.lyrics === "ready" && player.hasLines
        unit: pane.s
        Pill { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom } visible: flow.scrolling; text: "Follow"; symbol: "waveform"; onClicked: flow.follow() }
    }
    Flickable {
        anchors.fill: parent
        visible: player.lyrics === "ready" && !player.hasLines
        contentHeight: words.height + 72
        clip: true
        Text { id: words; y: 36; width: parent.width; text: player.plain; color: "white"; wrapMode: Text.WordWrap; lineHeight: 1.25; font { family: "Inter Display"; pixelSize: 27 * pane.s; weight: Font.DemiBold } }
    }
    Text { visible: player.lyrics === "loading"; anchors.verticalCenter: parent.verticalCenter; text: "Finding lyrics…"; color: "white"; font { family: "Inter"; pixelSize: 16 * pane.s; weight: Font.DemiBold } }
    Column {
        visible: player.lyrics === "off" || player.lyrics === "error"
        readonly property bool retry: player.lyrics === "error"
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        Icon { name: "chat-centered-text-fill"; size: 40 * pane.s }
        Item { width: 1; height: 18 * pane.s }
        Text { width: parent.width; text: parent.retry ? player.problem : "Live Lyrics"; color: "white"; wrapMode: Text.WordWrap; font { family: "Inter Display"; pixelSize: 32 * pane.s; weight: Font.DemiBold } }
        Text { width: parent.width; topPadding: 8 * pane.s; lineHeight: 1.3; wrapMode: Text.WordWrap; color: Qt.rgba(1, 1, 1, 0.72); font { family: "Inter"; pixelSize: 16 * pane.s }
            text: parent.retry ? "Try again or choose a timed lyrics file for this track." : "Follow along with the music. Send titles and artists from " + player.source + " to LRCLIB to find synced lyrics." }
        Item { width: 1; height: 25 * pane.s }
        Row {
            spacing: 9
            Pill { bright: true; text: parent.parent.retry ? "Retry" : "Enable Lyrics"; symbol: parent.parent.retry ? "arrow-clockwise" : "waveform"; onClicked: parent.parent.retry ? player.loadLyrics() : player.toggleLyrics() }
            Pill { text: "Open LRC"; symbol: "folder-open"; onClicked: pane.openFile() }
        }
    }
}
