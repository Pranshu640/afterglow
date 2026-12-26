import Foundation

// Plays hand-timed songs with backing singers through the follower, with words
// missed, misheard and doubled the way live recognition does it. Counts how
// often the word on screen runs ahead, falls behind or jumps. See echoes.sh.
struct Sung:Decodable {let lines:[[Entry]]
    struct Entry:Decodable {let text:String,start:Double,end:Double,back:Bool
        init(from d:Decoder) throws {var c = try d.unkeyedContainer();text = try c.decode(String.self);start = try c.decode(Double.self);end = try c.decode(Double.self);back = try c.decode(Int.self) == 1}}
}
struct Dice {var s:UInt64
    mutating func roll()->Double {s = s &* 6364136223846793005 &+ 1442695040888963407;return Double(s>>33)/Double(1<<31)}
}
@main struct Echoes {
    static func main() throws {
        let songs = try JSONDecoder().decode([Sung].self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[1])))
        let e = ProcessInfo.processInfo.environment
        if let v = e["TAIL"] {WordTimes.tail = Double(v)!};if let v = e["SQUEEZE"] {WordTimes.squeeze = Double(v)!};if let v = e["UNSURE"] {Align.unsure = Double(v)!}
        let old = CommandLine.arguments.contains("--old")
        var results = [[Double]](repeating:[],count:songs.count)
        let lock = NSLock()
        // Two at a time, so the Mac stays usable.
        let work = OperationQueue();work.maxConcurrentOperationCount = 2;work.qualityOfService = .utility
        let some = Int(e["SONGS"] ?? "24")!
        for i in stride(from:0,to:songs.count,by:max(1,songs.count/some)) {
            work.addOperation {let r = play(songs[i],UInt64(i+1),old);lock.lock();results[i] = r;lock.unlock()}
        }
        work.waitUntilAllOperationsAreFinished()
        results.removeAll {$0.isEmpty}
        let sum = results.reduce([0,0,0,0,0,0]) {zip($0,$1).map(+)}
        let minutes = sum[0]/600
        print(String(format:"%d songs, %.0f min | ahead %.2f%% of the time | behind %.2f%% | back %.2f a minute | skips %.2f a minute | at the wrong repeat %.2f%%",results.count,minutes,sum[1]*100/sum[0],sum[2]*100/sum[0],sum[3]/minutes,sum[4]/minutes,sum[5]*100/sum[0]))
    }
    static func play(_ song:Sung,_ seed:UInt64,_ old:Bool)->[Double] {
        var dice = Dice(s:seed &* 0x9E3779B97F4A7C15)
        // Published lyrics print some backing words in brackets and leave others out.
        let printed = song.lines.enumerated().map {i,l in i%3 == 2 ? l.filter {!$0.back}:l}
        let lines = printed.map {l in Line(time:max(0,l[0].start+0.2+(dice.roll()-0.5)*0.24),text:l.map {$0.back ? "("+$0.text+")":$0.text}.joined(separator:" "))}
        let truth = printed.flatMap {$0},all = song.lines.flatMap {$0}.sorted {$0.start<$1.start}
        let end = all.last!.end+4
        let leads = all.filter {!$0.back}
        // Whether a word is heard at all is mostly the same on every pass.
        let clear = all.map { w in
            let covered = all.contains {$0.back != w.back && $0.start<w.end && $0.end>w.start}
            return dice.roll()>(w.back ? 0.5:covered ? 0.4:0.2)
        }
        let follower = Follower();follower.folder = nil
        var track = Track(["title":"T","artist":"A","bundleIdentifier":"x","elapsedTimeMicros":0,"durationMicros":Int(end*1e6),"playing":true,"playbackRate":1.0])
        track.duration = end
        var shown = follower.load(lines,for:track)
        guard Score(shown,duration:end).words.count == truth.count else {return [0,0,0,0,0,0]}
        var score = Score(shown,duration:end)
        var pending:([Line],Int)?,made:[Line]?
        follower.apply = {lines,_ in made = lines}
        var out = [0.0,0,0,0,0,0],last = -1,t = max(0,leads[0].start-2),next = t+5,origin = t
        let stop = min(end-4,t+80)
        while t<stop {
            if t>=next {
                next = t+1.2
                let from = max(origin,t-(follower.locked ? 14:24))
                var heard = [Heard]()
                for (n,w) in all.enumerated() where w.start>from+0.35 && w.end<t-0.2 {
                    var ok = clear[n];if dice.roll()<0.07 {ok.toggle()}
                    guard ok else {continue}
                    let key = dice.roll()<0.04 ? "mhm":WordTimes.key(w.text[...])
                    guard !key.isEmpty else {continue}
                    heard.append(Heard(key:key,start:w.start+(dice.roll()+dice.roll()-1)*0.12,end:w.end,confidence:1))
                }
                made = nil;follower.take(heard)
                if let made {pending = (made,0)}
            }
            if let (better,tries) = pending {
                if old {
                    let step = Score(better,duration:end).cursor(t)-score.cursor(t)
                    if (0...3).contains(step) || tries>=20 {shown = better;score = Score(shown,duration:end);pending = nil} else {pending!.1 += 1}
                } else if let lines = Score.swap(shown,better,duration:end,now:t,force:tries>=20) {
                    shown = lines;score = Score(shown,duration:end);pending = nil
                } else {pending!.1 += 1}
            }
            let k = score.cursor(t)
            if k>=0 && t>origin+12 {
                out[0] += 1
                let w = truth[k]
                let ahead = w.start>t+0.6
                // Behind when the lead has clearly moved on to a later printed word.
                let behind = truth.dropFirst(k+1).prefix(12).contains {!$0.back && $0.start<t-0.6}
                if ahead {out[1] += 1;if truth[max(0,k-8)..<k].contains(where:{WordTimes.key($0.text[...]) == WordTimes.key(w.text[...])}) {out[5] += 1}}
                if behind {out[2] += 1}
                if last>=0 {if k<last {out[3] += 1};if k>last+1 {out[4] += 1}}
            }
            last = k;t += 0.1
        }
        return out
    }
}
