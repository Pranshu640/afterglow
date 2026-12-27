import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Dialogs

List {
    id: more
    function pick() { picker.open() }
    property FileDialog picker: FileDialog {
        title: "Choose a timed .lrc file for this track"
        nameFilters: ["Timed lyrics (*.lrc *.txt)", "All files (*)"]
        onAccepted: player.openFile(selectedFile)
    }
    Choice { visible: player.present && player.canRaise; text: "Open " + player.source; onTriggered: player.openSource() }
    List {
        id: sources
        title: "Players"
        enabled: player.sources.length > 0
        Instantiator {
            model: player.sources
            delegate: Choice { required property var modelData; text: modelData.name + (modelData.title ? " · " + modelData.title : ""); checkable: true; checked: modelData.current; onTriggered: player.chooseSource(modelData.id) }
            onObjectAdded: (i, o) => sources.insertItem(i, o)
            onObjectRemoved: (i, o) => sources.removeItem(o)
        }
        Rule {}
        Choice { text: "Follow what plays"; onTriggered: player.chooseSource("") }
    }
    Choice { visible: player.shuffle >= 0; text: "Shuffle"; checkable: true; checked: player.shuffle === 1; onTriggered: player.toggleShuffle() }
    Choice { visible: player.loop >= 0; text: player.loop === 2 ? "Repeat One" : player.loop === 1 ? "Repeat Off" : "Repeat All"; onTriggered: player.cycleLoop() }
    Choice { visible: player.present; text: "Copy Track Info"; onTriggered: player.copy(player.title + " — " + player.artist) }
    Rule {}
    Choice { visible: player.present; text: "Online Lyrics for " + player.source; checkable: true; checked: player.granted; onTriggered: player.toggleLyrics() }
    Choice { visible: player.present; text: "Load Timed Lyrics…"; onTriggered: more.pick() }
    Choice { visible: player.imported; text: "Remove Imported Lyrics"; onTriggered: player.clearFile() }
    Choice { visible: player.canFollow; text: "Match Lyrics to the Singer"; checkable: true; checked: player.follow; onTriggered: player.follow = !player.follow }
    Choice { visible: player.canFollow && player.follow && player.followStatus && player.hasLines; enabled: false; text: player.followStatus }
    Choice { visible: player.matched; text: "Listen Again to This Song"; onTriggered: player.listenAgain() }
    List {
        title: "Lyrics Timing · " + player.timingLabel
        enabled: player.hasLines
        Choice { text: "0.1 s Earlier"; hint: "["; onTriggered: player.adjustTiming(1) }
        Choice { text: "0.1 s Later"; hint: "]"; onTriggered: player.adjustTiming(-1) }
        Choice { text: "0.5 s Earlier"; onTriggered: player.adjustTiming(5) }
        Choice { text: "0.5 s Later"; onTriggered: player.adjustTiming(-5) }
        Rule {}
        Choice { text: "Reset This Song"; hint: "Ctrl+0"; onTriggered: player.adjustTiming(0) }
    }
    List {
        title: "Cover Art"
        Choice { enabled: false; text: player.resolution }
        Choice { text: "Find HD Covers on Apple Music"; checkable: true; checked: player.highResolution; onTriggered: player.highResolution = !player.highResolution }
        Choice { visible: player.albumUrl.toString() !== ""; text: "View Album in Apple Music"; onTriggered: Qt.openUrlExternally(player.albumUrl) }
    }
    List {
        id: favorites
        title: "Favorites"
        Choice { visible: player.saved.length === 0; enabled: false; text: "Star a track to save it here" }
        Instantiator {
            model: player.saved.slice(0, 20)
            delegate: Choice { required property string modelData; readonly property string line: modelData.split("\u001f").slice(1).join(" — "); text: line; hint: "Copy"; onTriggered: player.copy(line) }
            onObjectAdded: (i, o) => favorites.insertItem(i + 1, o)
            onObjectRemoved: (i, o) => favorites.removeItem(o)
        }
    }
    Rule {}
    Choice { text: "Float Player"; hint: "Ctrl+2"; onTriggered: app.Mini() }
    Choice { text: "Glow Around Main Display"; checkable: true; checked: mood.desktop; onTriggered: mood.desktop = !mood.desktop }
    Choice { text: "Reduce Motion"; checkable: true; checked: mood.reduced; onTriggered: mood.reduced = !mood.reduced }
    Choice { text: "Reconnect to Players"; onTriggered: player.reconnect() }
    Rule {}
    Choice { enabled: false; text: "Afterglow " + app.version }
    Choice { text: "Quit"; hint: "Ctrl+Q"; onTriggered: app.Quit() }
}
