import QtQuick
import QtQuick.Controls.Basic
import Afterglow

Item {
    id: footer
    property real s: 1
    readonly property bool busy: volume.visible || line.drag >= 0
    readonly property bool split: player.page === "lyrics" || player.page === "queue"
    height: 19 + 8 * s + 48 * s + 24 * s

    // The clock only needs a look twice a second.
    property real place: 0
    function look() { place = player.position() }
    Timer { interval: 500; repeat: true; triggeredOnStart: true; running: player.playing && footer.visible; onTriggered: footer.look() }
    Connections { target: player; function onMoved() { if (!player.playing) footer.look() } function onTrackChanged() { footer.look() } }
    Component.onCompleted: look()

    Item {
        id: top
        anchors { left: parent.left; right: parent.right; leftMargin: 40 * footer.s; rightMargin: 40 * footer.s }
        height: 19
        Digits { id: now; size: 12 * footer.s; text: player.clock(line.drag >= 0 ? line.drag * player.duration : footer.place); anchors.verticalCenter: parent.verticalCenter }
        Bar {
            id: line
            anchors { left: now.right; right: left.left; leftMargin: 12 * footer.s; rightMargin: 12 * footer.s; verticalCenter: parent.verticalCenter }
            thickness: 3 * footer.s
            label: "Seek"
            active: player.seekable
            value: player.duration > 0 ? footer.place / player.duration : 0
            onCommitted: f => { player.seek(f * player.duration); footer.look() }
        }
        Digits { id: left; size: 12 * footer.s; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: player.duration > 0 ? "−" + player.clock(player.duration - (line.drag >= 0 ? line.drag * player.duration : footer.place)) : "Live" }
    }
    Item {
        anchors { left: parent.left; right: parent.right; top: top.bottom; topMargin: 8 * footer.s; leftMargin: 40 * footer.s; rightMargin: 40 * footer.s }
        height: 48 * footer.s
        Row {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            width: Math.min(320 * footer.s, parent.width / 2 - 130 * footer.s)
            spacing: 12 * footer.s
            Sleeve {
                id: thumb
                visible: player.page === "lyrics" && player.style !== "Flow" && player.timed
                width: visible ? 44 * footer.s : 0; height: 44 * footer.s
                square: true; plain: true; radius: 6 * footer.s
                TapHandler { onTapped: player.page = "artwork" }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
            Column {
                id: names
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3 * footer.s
                readonly property real room: parent.width - (thumb.visible ? thumb.width + 12 * footer.s : 0) - 48 * footer.s
                Text { text: player.title; width: Math.min(implicitWidth, names.room); elide: Text.ElideRight; color: "white"; font { family: "Inter"; pixelSize: 16 * footer.s; weight: Font.DemiBold } }
                Text { text: player.artist; width: Math.min(implicitWidth, names.room); elide: Text.ElideRight; color: Qt.rgba(1, 1, 1, 0.68); font { family: "Inter"; pixelSize: 14 * footer.s } }
                TapHandler { enabled: player.canRaise; onTapped: player.openSource() }
            }
            Tap { symbol: player.isSaved ? "star-fill" : "star"; label: player.isSaved ? "Remove favorite" : "Save favorite"; unit: footer.s; quiet: !player.isSaved; onClicked: player.star(); anchors.verticalCenter: parent.verticalCenter }
        }
        Row {
            anchors.centerIn: parent
            spacing: 8 * footer.s
            Tap { visible: player.seekable; symbol: "clock-counter-clockwise"; label: "Back 15 seconds"; unit: footer.s; quiet: true; onClicked: player.skip(-15); anchors.verticalCenter: parent.verticalCenter }
            Tap { visible: player.canPrevious; symbol: "skip-back-fill"; label: "Previous"; unit: footer.s; size: 21; onClicked: player.previous(); anchors.verticalCenter: parent.verticalCenter }
            Tap { symbol: player.playing ? "pause-fill" : "play-fill"; label: player.playing ? "Pause" : "Play"; unit: footer.s; size: 22; primary: true; onClicked: player.playPause() }
            Tap { visible: player.canNext; symbol: "skip-forward-fill"; label: "Next"; unit: footer.s; size: 21; onClicked: player.next(); anchors.verticalCenter: parent.verticalCenter }
            Tap { visible: player.seekable; symbol: "clock-clockwise"; label: "Forward 15 seconds"; unit: footer.s; quiet: true; onClicked: player.skip(15); anchors.verticalCenter: parent.verticalCenter }
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 4 * footer.s
            Tap {
                symbol: sound.muted ? "speaker-slash" : "speaker-high"; label: "Volume and output"; unit: footer.s; open: volume.visible
                visible: sound.available
                onClicked: volume.visible ? volume.close() : volume.open()
                Panel {
                    id: volume
                    y: -height - 8; x: parent.width / 2 - width / 2
                    Column {
                        width: 250
                        spacing: 10
                        Row {
                            width: parent.width; spacing: 8
                            Tap { symbol: sound.muted ? "speaker-slash" : "speaker-low"; label: sound.muted ? "Unmute" : "Mute"; unit: 0.8; onClicked: sound.mute(!sound.muted) }
                            Bar { width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter; thickness: 4; label: "System volume"; value: sound.muted ? 0 : sound.volume; onChanging: v => sound.change(v) }
                        }
                        Repeater {
                            model: sound.devices.length > 1 ? sound.devices : []
                            AbstractButton {
                                required property var modelData
                                width: parent.width; height: 28
                                onClicked: sound.select(modelData.id)
                                background: Rectangle { radius: 6; color: Qt.rgba(1, 1, 1, parent.hovered ? 0.1 : 0) }
                                contentItem: Item {
                                    Icon { visible: modelData.current; name: "check-bold"; size: 12; anchors.verticalCenter: parent.verticalCenter }
                                    Text { x: 20; width: parent.width - 20; elide: Text.ElideRight; text: modelData.name; color: "white"; font { family: "Inter"; pixelSize: 13 } anchors.verticalCenter: parent.verticalCenter }
                                }
                            }
                        }
                    }
                }
            }
            Tap { symbol: player.page === "lyrics" ? "chat-centered-text-fill" : "chat-centered-text"; label: "Lyrics"; unit: footer.s; selected: player.page === "lyrics"; onClicked: player.page = player.page === "lyrics" ? "artwork" : "lyrics" }
            Tap { symbol: "list-bullets"; label: "Playing next"; unit: footer.s; selected: player.page === "queue"; onClicked: player.page = player.page === "queue" ? "artwork" : "queue" }
            Tap { symbol: player.page === "artwork" ? "arrows-in-simple" : "arrows-out-simple"; label: player.page === "artwork" ? "Compact cover" : "Expand cover"; unit: footer.s; onClicked: player.page = player.page === "artwork" ? "album" : "artwork" }
            Tap { symbol: "picture-in-picture"; label: "Float player"; unit: footer.s; onClicked: app.Mini() }
        }
    }
}
