import QtQuick
import Afterglow

Column {
    id: queue
    property real s: 1
    topPadding: 16 * s
    spacing: 16 * s
    Item {
        width: parent.width; height: 36 * queue.s
        Text { text: "Playing Next"; color: "white"; font { family: "Inter Display"; pixelSize: 28 * queue.s; weight: Font.DemiBold } anchors.verticalCenter: parent.verticalCenter }
        Tap { anchors.right: parent.right; symbol: "arrow-clockwise"; label: "Refresh queue"; unit: queue.s; size: 16; onClicked: player.loadQueue() }
    }
    Row {
        spacing: 16 * queue.s
        Sleeve { width: 54 * queue.s; height: 54 * queue.s; square: true; radius: 5 * queue.s }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Text { width: queue.width - 80 * queue.s; elide: Text.ElideRight; text: player.title; color: "white"; font { family: "Inter"; pixelSize: 16 * queue.s; weight: Font.DemiBold } }
            Text { width: queue.width - 80 * queue.s; elide: Text.ElideRight; text: player.artist; color: Qt.rgba(1, 1, 1, 0.67); font { family: "Inter"; pixelSize: 16 * queue.s } }
        }
    }
    Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.14) }
    Text { visible: player.fetchingQueue; text: "Loading…"; color: Qt.rgba(1, 1, 1, 0.7); font { family: "Inter"; pixelSize: 16 * queue.s } }
    Text { visible: !player.fetchingQueue && player.upcoming.length === 0; width: parent.width; wrapMode: Text.WordWrap; text: player.source + " hasn’t shared its queue"; color: Qt.rgba(1, 1, 1, 0.72); font { family: "Inter"; pixelSize: 16 * queue.s } }
    Pill { visible: !player.fetchingQueue && player.upcoming.length === 0 && player.canRaise; text: "Open " + player.source; symbol: "arrow-up-right"; onClicked: player.openSource() }
    ListView {
        width: parent.width; height: Math.max(0, queue.height - y)
        clip: true
        spacing: 18 * queue.s
        model: player.fetchingQueue ? [] : player.upcoming
        delegate: Row {
            required property var modelData
            required property int index
            spacing: 16
            Text { text: index + 1; width: 22; color: Qt.rgba(1, 1, 1, 0.48); font { family: "Inter"; pixelSize: 16 * queue.s } }
            Column {
                spacing: 3
                Text { width: queue.width - 50; elide: Text.ElideRight; text: modelData.title; color: "white"; font { family: "Inter"; pixelSize: 16 * queue.s; weight: Font.DemiBold } }
                Text { visible: text; width: queue.width - 50; elide: Text.ElideRight; text: modelData.artist; color: Qt.rgba(1, 1, 1, 0.64); font { family: "Inter"; pixelSize: 15 * queue.s } }
            }
        }
    }
}
