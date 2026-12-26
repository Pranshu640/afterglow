import SwiftUI
import Foundation

@main
struct Checks {
    static func main() {
        let base = Date(timeIntervalSince1970:1700000000)
        var count = 0
        func check(_ ok:Bool,_ name:String) {
            if !ok { fatalError(name) }
            count += 1
        }
        let sources = [
            ("com.apple.Music", "com.apple.Music", "Pacific Crossing", "Afterglow"),
            ("com.spotify.client","com.spotify.client","Pacific Crossing","Afterglow"),
            ("com.google.Chrome","com.google.Chrome","Afterglow - Pacific Crossing (Official Music Video)","AfterglowVEVO"),
            ("com.apple.WebKit.GPU","com.apple.Safari","Pacific Crossing - YouTube Music","Afterglow - Topic"),
            ("com.ardia.browser","com.ardia.browser","Pacific Crossing [Official Audio]","Afterglow"),
            ("com.brave.Browser","com.brave.Browser","Pacific Crossing","Afterglow")
        ]
        for (raw,parent,title,artist) in sources {
            var mock:[String:Any] = [
                "bundleIdentifier":raw,"title":title,"artist":artist,
                "elapsedTimeMicros":20_250_000,"durationMicros":234_000_000,"timestampEpochMicros":1_700_000_000_000_000,
                "playing":true,"playbackRate":1.5,
                "supportedCommands":[["id":2,"enabled":true],["id":24,"enabled":true],["id":5,"enabled":false]],
                "artworkData":Data([42,25]).base64EncodedString()
            ]
            if parent != raw {mock["parentApplicationBundleIdentifier"] = parent}
            let bytes = try! JSONSerialization.data(withJSONObject:mock)
            let t = Track(try! JSONSerialization.jsonObject(with:bytes) as! [String:Any])
            check(t.bundle == parent, "Source routing")
            check(t.lookup.title == "Pacific Crossing" && t.lookup.artist == "Afterglow", "Cleanup \(t.lookup)")
            check(t.position(base.addingTimeInterval(2)) == 23.25,"Clock")
            check(t.position(base.addingTimeInterval(200)) == 234,"End")
            check(t.artwork == Data([42,25]),"Artwork")
            check(t.seekable && t.allows(2) && !t.allows(5) && !t.allows(4),"Capabilities")
            mock["playing"] = false
            check(Track(mock).position() == 20.25,"Pause")
            let q = [Upcoming(title:title,artist:artist,isCurrent:true),Upcoming(title:"Tides",artist:"Example",isCurrent:false)]
            check(Upcoming.afterCurrent(q,track:t).first?.title == "Tides","Queue")
            let samples = [Song(trackName:"Pacific Crossing",artistName:"Afterglow",duration:234,syncedLyrics:"[00:05.14]Example",plainLyrics:nil,instrumental:false),Song(trackName:"Pacific Crossing",artistName:"Other",duration:319,syncedLyrics:"[00:01]Other",plainLyrics:nil,instrumental:false)]
            check(Song.best(samples,for:t)?.artistName == "Afterglow","Song matching")
        }
        let lines = Line.parse("[ar:Artist]\r\n[offset:250]\r\n[01:00.00][00:02.50]Line one\n[00:07:5]<00:07.50>Line two\n[01:02.333]")
        check(lines.map(\.time) == [2.25,7.25,59.75],"LRC timestamps")
        check(lines.map(\.text) == ["Line one","Line two","Line one"],"Synced lyrics")
        check(Track().present == false,"Idle")
        check(!Track(["bundleIdentifier":"com.example","durationMicros":0]).seekable,"Live stream")
        check(clockText(3904.8) == "1:05:04","Video duration")
        let enhanced = Line.parse("[offset:500]\n[00:10.00]<00:10.00>Blue <00:11.00>stars<00:13.00>")
        check(enhanced.count == 1 && enhanced[0].text == "Blue stars","Enhanced LRC text")
        let cue = enhanced[0]
        check(cue.cues.map(\.time) == [9.5,10.5,12.5],"Word offsets")
        check(cue.progress(at:10.5,until:14.0) == 0.5,"Halfway cue")
        check(cue.progress(at:12.55,until:14.0) == 1,"Ending cue")
        let regular = Line(time:2,text:"Example")
        check(regular.progress(at:1,until:5) == 0 && regular.progress(at:5,until:5) == 1,"Line boundaries")
        check(regular.progress(at:3,until:5) < regular.progress(at:4,until:5),"Forward sweep")
        let scored = Score(enhanced,duration:52)
        check(scored.words.map(\.start) == [9.5,10.5],"Follow word anchors")
        check(scored.words.last?.end == 12.5,"Hold last word")
        check(scored.cursor(9.49) == -1 && scored.cursor(9.5) == 0,"Lead in")
        check(scored.cursor(10.5) == 1 && scored.cursor(10.49) == 0,"Seek both ways")
        check(scored.visible(0,1,3) == 0..<2,"Clamp depth window")
        let demo = Score(Line.parse("[00:01.00]An open road\n[00:02.00]On we go\n[00:10.00]Past the bend"),duration:13)
        check(demo.words.count == 9 && demo.ranges[2] == 6..<9,"Group by line")
        check(demo.words[2].end == 2 && demo.words[5].end < 9,"Instrumental gap")
        check(demo.cursor(10.0) == 6,"Resume at new line")
        check(Score([],duration:0).cursor(1) == -1,"No synced lyrics")
        let stopped = Track(["elapsedTimeMicros":1_000_000,"playing":false,"playbackRate":1])
        check(stopped.position(Date().addingTimeInterval(100)) == 1,"Paused clock")
        let spaced = Score(Line.parse("[00:01.00]Sky<00:01.25>   high<00:02.00>"),duration:10)
        check(spaced.words.map(\.start) == [1.0,1.25],"Timestamp before whitespace")
        let multilingual = Score(Line.parse("[00:01.00]शाम की रोशनी\n[00:04.00]Café au lait"),duration:7)
        check(multilingual.words.map(\.text) == ["शाम","की","रोशनी","Café","au","lait"],"Unicode tokenization")
        let domain = "local.afterglow.timing.checks." + UUID().uuidString
        let defaults = UserDefaults(suiteName:domain)!
        defer {defaults.removePersistentDomain(forName:domain)}
        let trackA = Track(["bundleIdentifier":"com.apple.Music","artist":"Example","title":"Blue"])
        let trackB = Track(["bundleIdentifier":"com.apple.Music","artist":"Example","title":"Green"])
        let video = Track(["bundleIdentifier":"com.apple.Safari","artist":"Example","title":"Blue"])
        defaults.set(0.6,forKey:"lyricLead")
        var timing = LyricTiming(defaults:defaults)
        timing.select(trackA)
        check(timing.seconds == 0,"Start on original timestamps")
        check(demo.frame(at:0.999+timing.seconds).index == -1,"No early lyric")
        check(demo.frame(at:1.0+timing.seconds).index == 0,"Exact cue")
        timing.adjust(by:-1)
        check(timing.seconds == -0.1 && timing.label.contains("later"),"Delay by one tenth")
        check(demo.frame(at:1.099+timing.seconds).index == -1 && demo.frame(at:1.1+timing.seconds).index == 0,"Later shifts playback boundary")
        timing.select(trackB)
        check(timing.steps == 0,"Separate songs")
        timing.adjust(by:1)
        check(timing.seconds == 0.1 && timing.label.contains("earlier"),"Earlier by one tenth")
        timing.select(video)
        check(timing.seconds == 0,"Separate video intros")
        timing = LyricTiming(defaults:UserDefaults(suiteName:domain)!)
        timing.select(trackA)
        check(timing.seconds == -0.1,"Restore later timing")
        timing.reset()
        timing.select(trackB)
        check(timing.seconds == 0.1,"Reset only the selected song")
        timing.select(trackA)
        check(timing.seconds == 0,"Reset persists")
        for _ in 0..<10 {timing.adjust(by:-1)}
        for _ in 0..<10 {timing.adjust(by:1)}
        check(timing.seconds == 0,"No accumulated rounding error")
        timing.adjust(by:101)
        check(timing.seconds == 10,"Limit earlier")
        timing.adjust(by:-201)
        check(timing.seconds == -10,"Limit later")
        timing.select(Track())
        check(timing.seconds == 0,"Clear after playback stops")
        let short = Line(time:1,text:"Hold on")
        check(short.progress(at:3,until:5) == 0.5,"Sweep spans the whole interval")
        let sustained = Score([short,Line(time:5,text:"Here")],duration:8)
        check(sustained.words[1].start > 3 && sustained.words[1].end == 5,"Short phrases can extend to next line")
        for rate in [0.5,1.0,1.5,2.0] {
            var playback = trackA
            playback.timestamp = base
            playback.rate = rate
            playback.playing = true
            let anchors = Score((1...120).map {Line(time:Double($0*3),text:"Line")},duration:365)
            for second in [3,180,360] {
                let time = Double(second)/rate
                let stamp = playback.position(base.addingTimeInterval(time))
                check(anchors.frame(at:stamp).index == second/3-1,"Clock follows rate across track")
                check(anchors.frame(at:stamp-0.1).index == second/3-2,"No premature transition")
            }
        }
        let rest = demo.frame(at:7)
        check(rest.interlude && rest.index==5 && rest.wake==10,"Retain lyrics for break")
        check(!demo.frame(at:10).interlude && demo.frame(at:10).index==6,"Leave break exactly")
        check(demo.frame(at:0).index == -1 && demo.frame(at:0).wake == 1,"No word before first cue")
        check(demo.frame(at:20).index==8 && demo.frame(at:20).wake.isInfinite,"Retain outro")
        let instrumental = Score(Line.parse("[00:01.00]Last line\n[00:04.00]♪\n[00:06.00][Instrumental]\n[00:10.00]Next line"),duration:13)
        check(instrumental.words.count==4 && instrumental.frame(at:8).index==1,"Do not replace text with a marker")
        let empty = Score([],duration:100).frame(at:50)
        check(empty.interlude && empty.index == -1 && empty.wake.isInfinite,"No words or timer for instrumental track")
        check(Track(["bpm":128]).bpm == 128 && Track(["bpm":0]).bpm == nil,"Tempo metadata")
        var meter = TempoMeter(), measured:Double?
        for t in 0..<800 {measured = meter.add(t%50==0 ? 1:0) ?? measured}
        check(measured == 120,"Tempo from level changes")
        var silence = TempoMeter(), falsePositive = false
        for _ in 0..<800 {if silence.add(0) != nil {falsePositive = true}}
        check(!falsePositive,"No tempo from silence")
        let quick = Score(Line.parse("[00:01.00]One <00:01.10>two <00:01.20>three"),duration:3)
        check(quick.frame(at:1.05).index == 0 && quick.frame(at:1.15).index == 1,"Rapid words stay separate")
        // Word times
        let song = Line.parse("[00:10.00]Under the yellow light we stay\n[00:14.00]Nobody told me anything\n[00:30.00]Under the yellow light we stay\n[00:34.00]Going home")
        let plan = WordTimes.words(song,duration:60)
        check(plan.count == 18 && plan[6].line == 1 && plan[6].ordinal == 0,"One entry per word")
        let even = Score(WordTimes.retimed(song,duration:60),duration:60)
        check(even.words.map(\.text) == Score(song,duration:60).words.map(\.text),"Retiming keeps the text")
        check(zip(even.words,even.words.dropFirst()).allSatisfy {$0.start<=$1.start},"Words stay in order")
        check(even.words[0].start == 10 && even.words[6].start == 14,"Lines keep their published start")
        // The singer is half a second late and slower than the estimate.
        let sung = plan.prefix(10).enumerated().map {Heard(key:$1.key,start:$1.time+0.5,end:$1.time+0.7,confidence:0.9)}
        let found = Align.match(sung,plan,near:nil)
        check(found.map {abs($0.offset-0.5)<0.01 && $0.words.count == 10} == true,"Find the offset")
        let moved = Score(WordTimes.retimed(song,duration:60,heard:found!.words,shift:0.5),duration:60)
        check(abs(moved.words[3].start-sung[3].start)<0.001,"Heard words land where they were sung")
        check(abs(moved.words[10].start-30.5)<0.02,"Later lines move with the singer")
        let wrong = ["completely","different","words","from","another","record","entirely"].enumerated().map {Heard(key:$1,start:10+Double($0),end:10.5+Double($0),confidence:0.9)}
        check(Align.match(wrong,plan,near:nil) == nil,"Ignore words from another song")
        check(Align.likeness("runnin","running")>0.6 && Align.likeness("love","door") == 0,"Similar words")
        let ttml = "<tt xmlns:ttm='x'><body><div><p begin='00:01.000' end='00:03.000'><span begin='00:01.000' end='00:01.400'>Hel</span><span begin='00:01.400' end='00:02.000'>lo</span> <span begin='00:02.100' end='00:03.000'>there</span><span ttm:role='x-translation'>Hola</span></p></div></body></tt>"
        let hand = HandTimed.parse(Data(ttml.utf8))
        check(hand.map(\.text) == ["Hello there"] && Score(hand,duration:9).words.map(\.start) == [1.0,2.1],"Hand-timed words")
        let verses = (0..<12).map {Line(time:Double($0)*4+3,text:"\(["Till","Over","Beyond"][$0%3]) the \(["river","mountain","garden","station"][$0%4]) we \(["wander","linger","follow","remember","borrow"][$0%5]) slowly")}
        let same = verses.map {Line(time:$0.time+0.2,text:$0.text.replacingOccurrences(of:"Till",with:"'Til"))}
        check(HandTimed.fits(verses,same,duration:60),"Same recording, other spelling")
        check(!HandTimed.fits(verses,same.enumerated().map {Line(time:$1.time+($0>5 ? 9:0),text:$1.text)},duration:60),"Reject a longer edit")
        // A line that fits on one row must not be split by the highlight.
        for text in ["The light comes from the cover","Your love is all I ever wanted","Tonight, Yesterday, To You"] {
            for size in [22.0,32,41.6,58] {
                let view = NSHostingView(rootView:Text(text).font(.system(size:size,weight:.semibold)).fixedSize())
                check(SweepText.rows(SweepText.styled(text,size:size),width:view.fittingSize.width).count == 1,"Highlight keeps one row: \(text)")
            }
        }
        // A correction never skips a word or goes back while one is on screen.
        func phrase(_ times:[Double])->[Line] {[Line(time:times[0],text:"one two three four",cues:times.enumerated().map {Line.Cue(time:$0.element,fraction:[0,4.0/18,8.0/18,14.0/18][$0.offset])}),Line(time:12,text:"five six")]}
        let slowLines = phrase([1,2,3,4]),quickLines = phrase([1,1.4,1.8,2.2])
        check(Score.swap(slowLines,quickLines,duration:20,now:1.2) == quickLines,"Take a correction that keeps the word")
        let held = Score.swap(slowLines,quickLines,duration:20,now:2.5)
        check(held?[0] == slowLines[0],"Finish the line instead of skipping")
        check(Score.swap(quickLines,slowLines,duration:20,now:2.5)?[0] == quickLines[0],"Never go back")
        // One "baby" heard halfway between two of them says nothing about which it was.
        let echo = WordTimes.words([Line(time:10,text:"Baby baby come with me tonight"),Line(time:14,text:"Under the silver moon")],duration:30)
        var around = echo.enumerated().filter {$0.offset>1}.map {Heard(key:$0.element.key,start:$0.element.time,end:$0.element.time+0.2,confidence:1)}
        around.insert(Heard(key:"baby",start:(echo[0].time+echo[1].time)/2,end:echo[1].time+0.1,confidence:1),at:0)
        let match = Align.match(around,echo,near:0)
        check(match != nil && match!.words[0] == nil && match!.words[1] == nil && match!.words[2] != nil,"Unclear repeats are left alone")
        // Rows cover every word once, in order, whatever the length.
        let long = Score([Line(time:1,text:"Oh"),Line(time:3,text:"I said I would never think I was better alone but the weather might not be forever"),Line(time:9,text:"Supercalifragilisticexpialidocious yes")],duration:15)
        for tallest in 1...4 {
            let rows = Rows(long,caps:false,widest:5,tallest:tallest)
            check(rows.rows.flatMap {Array($0.words)} == Array(long.words.indices) && rows.rowOf.count == long.words.count && rows.pageOf.count == long.words.count,"Rows cover the lyrics")
            check(rows.pages.allSatisfy {(1...tallest).contains($0.count)} && rows.pages.flatMap {Array($0)} == Array(rows.rows.indices),"Pages cover the rows")
        }
        print("Passed \(count) model checks")
    }
}
