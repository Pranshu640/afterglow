import QtQuick
import QtQuick.Controls.Basic

Item {
    id: header
    property real s: 1
    property alias menu: more
    readonly property bool busy: styles.visible || artwork.visible || lighting.visible || more.visible
    height: 52 * s
    Row {
        anchors { right: parent.right; rightMargin: 20 * header.s; verticalCenter: parent.verticalCenter }
        spacing: 4 * header.s
        AbstractButton {
            visible: player.page === "lyrics" && player.hasLines && player.style === "Video"
            height: 36 * header.s
            anchors.verticalCenter: parent.verticalCenter
            rightPadding: 16 * header.s
            contentItem: Text { text: "Overlay on video"; color: Qt.rgba(1, 1, 1, parent.hovered ? 1 : 0.86); font { family: "Inter"; pixelSize: 14 * header.s; weight: Font.Medium } verticalAlignment: Text.AlignVCenter }
            onClicked: app.Overlay()
        }
        AbstractButton {
            id: chooser
            visible: player.page === "lyrics" && player.timed
            height: 36 * header.s
            Accessible.name: "Lyric style, " + player.style
            contentItem: Row {
                spacing: 8 * header.s
                Text { text: player.style; color: "white"; font { family: "Inter"; pixelSize: 14 * header.s; weight: Font.Medium } anchors.verticalCenter: parent.verticalCenter }
                Icon { name: "caret-down-bold"; size: 11 * header.s; anchors.verticalCenter: parent.verticalCenter }
            }
            onClicked: styles.visible ? styles.close() : styles.open()
            List {
                id: styles
                y: parent.height + 6
                implicitWidth: 180
                Repeater {
                    model: player.styles
                    Choice { required property string modelData; implicitWidth: 180; text: modelData; checkable: true; checked: player.style === modelData; onTriggered: player.style = modelData }
                }
            }
        }
        Item { visible: chooser.visible; width: 25 * header.s; height: 36 * header.s; Rectangle { anchors.centerIn: parent; width: 1; height: 16 * header.s; color: Qt.rgba(1, 1, 1, 0.24) } }
        Tap {
            symbol: "squares-four"; label: "Poster and cover style"; unit: header.s; open: artwork.visible
            onClicked: artwork.visible ? artwork.close() : artwork.open()
            Panel {
                id: artwork
                y: parent.height + 8; x: parent.width - width
                Column {
                    width: 350
                    spacing: 14
                    Toggle { width: parent.width; text: "Poster behind lyrics"; checked: mood.poster; onToggled: mood.poster = checked }
                    Segments { width: parent.width; options: ["Original", "Halftone", "ASCII", "Stitch", "Scanlines"]; current: mood.finish; onPicked: o => mood.finish = o }
                    Knob { visible: mood.poster; width: parent.width; label: "Dim poster"; from: 0.12; to: 0.85; value: mood.shade; onMoved: v => mood.shade = v }
                }
            }
        }
        Tap {
            symbol: "lightbulb"; label: "Edge lighting and tempo"; unit: header.s; open: lighting.visible
            onClicked: lighting.visible ? lighting.close() : lighting.open()
            Panel { id: lighting; y: parent.height + 8; x: parent.width - width; Lighting {} }
        }
        Tap {
            symbol: "dots-three"; label: "Settings"; unit: header.s; size: 22; open: more.visible
            onClicked: more.visible ? more.close() : more.open()
            More { id: more; y: parent.height + 6; x: parent.width - width }
        }
        Item { width: 25 * header.s; height: 36 * header.s; Rectangle { anchors.centerIn: parent; width: 1; height: 16 * header.s; color: Qt.rgba(1, 1, 1, 0.24) } }
        WindowKeys { s: header.s }
    }
}
