import SwiftUI

// Holds the player open in one setup so load.sh can measure what it costs.
extension App {
    func gallery() {}
    func recordClip() {}
    func recordDemo() {}
    func preview() {
        let e = ProcessInfo.processInfo.environment
        main.setFrameAutosaveName("");main.setContentSize(.init(width:1440,height:860));main.center()
        player.accept(Track(["title":"Load","artist":"Afterglow","bundleIdentifier":"local.afterglow.demo","elapsedTimeMicros":0,"durationMicros":238000000,"playing":true,"playbackRate":1.0]))
        let words = ["Run from the sunlight Dracula","I get the message I learned my lesson","Desperate times call for desperate measures"]
        player.lines = (0...60).map {Line(time:0.5+Double($0)*2.4,text:words[$0%3])}
        player.lyrics = .ready;player.lyricMode = LyricMode(rawValue:e["MODE"] ?? "Rush")!
        player.mood.showWaves = e["WAVES"] != "0";player.mood.motion = e["EDGE"] != "0";player.mood.desktop = e["DESKTOP"] == "1"
        player.select(.lyrics);main.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline:.now()+Double(e["SECONDS"] ?? "9")!) {NSApp.terminate(nil)}
    }
}
