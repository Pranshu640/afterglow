import SwiftUI
extension App {
    func preview() {recordDemo()}
    func gallery() {}
    func recordClip() {}
    func recordDemo() {
        main.setFrameAutosaveName("")
        main.setContentSize(.init(width:1120,height:720))
        main.center()
        player.accept(Track(["title":"Pacific Crossing","artist":"Afterglow","bundleIdentifier":"local.afterglow.demo","elapsedTimeMicros":53250000,"durationMicros":238000000,"playing":true,"playbackRate":1.0]))
        player.lines = (0...68).map { Line(time:Double($0*3),text:["Amber light on the water","The last ferry turns for home","A line of silver in the clouds","The tide is coming in","Along the evening shore","We watch the sky change colors","As the mountains fade to blue"][$0%7]) }
        player.lyrics = .ready
        player.mood.poster = true;player.mood.finish = .original;player.mood.waves = 0.3
        #if NEW
        player.lyricMode = .flow
        #endif
        player.select(.artwork)
        main.orderFrontRegardless()
        var base = clock(), start = Date()
        func tick(_ stage:Int) {
            if stage > 0 {
                let value = Double(clock()-base)/Double(CLOCKS_PER_SEC)/Date().timeIntervalSince(start)*100
                print("stage",stage,String(format:"%.1f",value),"percent CPU")
                if stage == 1 {self.player.select(.lyrics)}
                #if NEW
                if stage == 2 {self.player.lyricMode = .rush}
                if stage == 3 {self.player.lyricMode = .stars}
                if stage == 4 {self.player.lyricMode = .lens}
                if stage == 5 {NSApp.terminate(nil);return}
                #else
                if stage == 2 {NSApp.terminate(nil);return}
                #endif
            }
            DispatchQueue.main.asyncAfter(deadline:.now()+1.5) {
                base = clock();start = Date()
                DispatchQueue.main.asyncAfter(deadline:.now()+5) {tick(stage+1)}
            }
        }
        tick(0)
    }
}
