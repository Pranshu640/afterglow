import QtQuick
import Afterglow

// The whole player in one window.
Item {
    id: stage
    readonly property real s: Math.max(0.72, Math.min(1.52, Math.min(width / 1100, height / 710)))
    readonly property bool words: player.present && player.page === "lyrics" && player.timed && player.style !== "Flow"
    readonly property bool split: player.present && !words && (player.page === "lyrics" || player.page === "queue")
    readonly property bool cover: player.present && !words && !split
    property bool watching: false
    readonly property bool immersed: watching && words && player.playing && !header.busy && !footer.busy
    signal openFile()
    function reveal() { watching = false; if (words && player.playing) quiet.restart(); else quiet.stop() }
    onWordsChanged: reveal()
    Timer { id: quiet; interval: 3100; onTriggered: if (header.busy || footer.busy) restart(); else stage.watching = true }
    Connections { target: player; function onTrackChanged() { if (!player.playing) stage.reveal(); else if (!stage.watching && !quiet.running) stage.reveal() } function onStyleChanged() { stage.reveal() } }
    Rectangle { anchors.fill: parent; color: "black" }

    // Moving any part of the window that isn't a control moves the window.
    MouseArea {
        id: ground
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: stage.immersed ? Qt.BlankCursor : Qt.ArrowCursor
        property point down
        property bool moved
        property point last
        onPressed: mouse => { down = Qt.point(mouse.x, mouse.y); moved = false }
        onPositionChanged: mouse => {
            if (Math.abs(mouse.x - last.x) + Math.abs(mouse.y - last.y) > 1) stage.reveal()
            last = Qt.point(mouse.x, mouse.y)
            if (pressed && !moved && Math.hypot(mouse.x - down.x, mouse.y - down.y) > 8) { moved = true; root.startSystemMove() }
        }
        onClicked: mouse => {
            if (moved) return
            if (stage.words) { const p = mapToItem(lyrics, mouse.x, mouse.y); if (lyrics.contains(p)) lyrics.tap(p.x, p.y) }
            else if (stage.cover) player.page = player.page === "artwork" ? "album" : "artwork"
        }
        onDoubleClicked: if (mouseY < 60 * stage.s) root.toggleMaximized()
    }

    // Lyrics over the poster
    Item {
        anchors.fill: parent
        opacity: stage.words ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: mood.reduced ? 0 : 340; easing.type: Easing.InOutQuad } }
        Rectangle { anchors.fill: parent; color: "#050505" }
        ArtField { anchors.fill: parent; visible: mood.poster }
        ArtField { anchors.fill: parent; look: "blur"; visible: mood.poster && player.style === "Rush" && mood.finish === "Original"; opacity: 0.58 }
        Rectangle { anchors.fill: parent; visible: mood.poster; color: Qt.rgba(0, 0, 0, mood.shade) }
        Rectangle { anchors.fill: parent; visible: mood.poster; gradient: Gradient { GradientStop { position: 0; color: "#52000000" } GradientStop { position: 0.5; color: "#12000000" } GradientStop { position: 1; color: "#b8000000" } } }
        LyricStage {
            id: lyrics
            mode: player.style === "Flow" ? "Bloom" : player.style
            width: parent.width * (stage.immersed ? 1 : 0.95)
            height: Math.max(1, parent.height - (stage.immersed ? 12 : 176) * stage.s)
            anchors.centerIn: parent
            anchors.verticalCenterOffset: stage.immersed ? 0 : -24 * stage.s
            Accessible.name: "Lyrics"
        }
        Text {
            visible: player.style === "Rush" && stage.immersed
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.128 - height / 2
            color: Qt.rgba(1, 1, 1, 0.82)
            font { family: "Inter Display"; pixelSize: 53 * stage.s; weight: Font.Medium }
            property var time: new Date()
            text: Qt.formatTime(time, Qt.locale().timeFormat(Locale.ShortFormat).replace(/[:.]ss?/, ""))
            Timer { interval: 5000; repeat: true; running: parent.visible; triggeredOnStart: true; onTriggered: parent.time = new Date() }
        }
    }

    // The cover beside the lyrics or the queue
    Item {
        anchors.fill: parent
        opacity: stage.split ? 1 : 0
        visible: opacity > 0
        scale: stage.split ? 1 : 0.965
        Behavior on opacity { NumberAnimation { duration: mood.reduced ? 0 : 320; easing.type: Easing.InOutQuad } }
        Behavior on scale { NumberAnimation { duration: mood.reduced ? 0 : 410; easing.type: Easing.OutCubic } }
        Rectangle { anchors.fill: parent; color: "#050505" }
        ArtField { anchors.fill: parent; look: player.page === "queue" ? "blur" : "field"; visible: player.page === "queue" || mood.poster }
        Rectangle { anchors.fill: parent; visible: player.page === "lyrics" && mood.poster; color: Qt.rgba(0, 0, 0, mood.shade) }
        Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: "#70000000" } GradientStop { position: 1; color: "#b8000000" } } }
        Item {
            anchors { fill: parent; topMargin: 68 * stage.s; bottomMargin: 116 * stage.s }
            readonly property bool alone: player.page === "lyrics" && player.lyrics === "instrumental"
            Sleeve {
                id: sleeve
                width: parent.width * 0.36
                height: Math.max(96, stage.height - 224 * stage.s)
                x: parent.alone ? (parent.width - width) / 2 : (parent.width - width - parent.width * (0.088 + 0.405)) / 2
                anchors.verticalCenter: parent.verticalCenter
                TapHandler { onTapped: player.page = "artwork" }
            }
            Item {
                visible: !parent.alone
                x: sleeve.x + sleeve.width + stage.width * 0.088
                width: stage.width * 0.405; height: parent.height
                LyricsPane { anchors.fill: parent; s: stage.s; visible: player.page === "lyrics"; onOpenFile: stage.openFile() }
                QueuePane { anchors.fill: parent; s: stage.s; visible: player.page === "queue" }
            }
        }
    }

    // The cover by itself
    Item {
        anchors.fill: parent
        opacity: stage.cover ? 1 : 0
        visible: opacity > 0
        readonly property bool expanded: player.page === "artwork"
        Behavior on opacity { NumberAnimation { duration: mood.reduced ? 0 : 320; easing.type: Easing.InOutQuad } }
        Rectangle { anchors.fill: parent; color: "#111111" }
        Sleeve {
            width: parent.width * 0.6; height: parent.height * 0.60
            anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -parent.height * 0.04 }
            scale: parent.expanded && !mood.reduced ? 1.12 : 1
            Behavior on scale { NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
        }
        Item {
            anchors.fill: parent
            opacity: parent.expanded ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: mood.reduced ? 0 : 320; easing.type: Easing.OutQuad } }
            ArtField { anchors.fill: parent }
            Rectangle { anchors.fill: parent; gradient: Gradient { GradientStop { position: 0; color: "#24000000" } GradientStop { position: 0.32; color: "transparent" } GradientStop { position: 0.48; color: "#17000000" } GradientStop { position: 0.84; color: "#ad000000" } GradientStop { position: 1; color: "#c9000000" } } }
        }
    }
    Idle { anchors.fill: parent; visible: !player.present; s: stage.s }

    Item {
        anchors.fill: parent
        opacity: stage.immersed ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: mood.reduced ? 0 : 340; easing.type: Easing.InOutQuad } }
        Rectangle { width: parent.width; height: 92 * stage.s; gradient: Gradient { GradientStop { position: 0; color: "#85000000" } GradientStop { position: 1; color: "transparent" } } }
        Rectangle { visible: player.present; anchors.bottom: parent.bottom; width: parent.width; height: 190 * stage.s; gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 0.5; color: "#b3000000" } GradientStop { position: 1; color: "#d4000000" } } }
        Header { id: header; width: parent.width; y: 10 * stage.s; s: stage.s; HoverHandler { onPointChanged: stage.reveal() } }
        Footer { id: footer; visible: player.present; width: parent.width; anchors.bottom: parent.bottom; s: stage.s; HoverHandler { onPointChanged: stage.reveal() } }
    }
    Rectangle {
        visible: player.toast
        anchors.horizontalCenter: parent.horizontalCenter
        y: 30 * stage.s
        width: note.implicitWidth + 32; height: 40; radius: 8; color: "#212121"
        Text { id: note; anchors.centerIn: parent; text: player.toast; color: "white"; font { family: "Inter"; pixelSize: 14 } }
    }
    Halo { anchors.fill: parent }
    function pick() { header.menu.pick() }
    onOpenFile: pick()
}
