import Foundation

enum LyricMode:String,CaseIterable {
    case flow = "Flow", bloom = "Bloom", rush = "Rush", lens = "Fisheye", chat = "Messages", stars = "Constellation", poster = "Poster", video = "Video"
    var icon:String {
        switch self {
        case .flow:return "text.alignleft"
        case .bloom:return "camera.filters"
        case .rush:return "wind"
        case .lens:return "circle.dotted"
        case .chat:return "bubble.left.and.bubble.right"
        case .stars:return "sparkles"
        case .poster:return "textformat.size"
        case .video:return "play.rectangle"
        }
    }
}
struct WordCue:Equatable {
    let text:String, line:Int, ordinal:Int, start:Double, end:Double
}
struct Score {
    var words = [WordCue]()
    var ranges = [Range<Int>]()
    init(_ lines:[Line],duration:Double) {
        for (i,line) in lines.enumerated() {
            let first = words.count
            let next = i+1 < lines.count ? lines[i+1].time:duration
            let raw = line.text
            let tokens = raw.split(whereSeparator:{$0.isWhitespace})
            guard !tokens.isEmpty, !Self.isBreak(raw) else {ranges.append(first..<first);continue}
            let expected = max(line.estimatedEnd(until:next),(line.cues.last?.time ?? line.time)+0.45)
            let end = next > line.time ? min(next,expected) : expected
            var anchors:[(Double,Double)] = [(0,line.time)]
            // Several enhanced LRC editors place the next timestamp before
            // the space. Snap those anchors to the next token boundary.
            let chars = Array(raw)
            for cue in line.cues {
                guard let last = anchors.last,cue.time>=last.1,cue.time<=end else {continue}
                var offset = Int((cue.fraction*Double(chars.count)).rounded())
                while offset < chars.count && chars[offset].isWhitespace {offset += 1}
                let boundary = Double(offset)/Double(chars.count)
                if boundary == 0 {anchors[0] = (0,cue.time)}
                else if boundary > last.0 {anchors.append((boundary,cue.time))}
            }
            if anchors.last!.0 < 1 {anchors.append((1,end))}
            var times = [Double]()
            let count = Double(chars.count)
            var charIndex = 0, segment = 1
            for (k,token) in tokens.enumerated() {
                while charIndex < chars.count && chars[charIndex].isWhitespace {charIndex += 1}
                let fraction = Double(charIndex)/count
                charIndex += token.count
                // Smoothly distribute unmarked words between the two nearest real timestamps.
                while segment < anchors.count-1 && anchors[segment].0 <= fraction {segment += 1}
                let lo = anchors[segment-1],hi = anchors[segment]
                var progress = max(0,(fraction-lo.0)/max(0.0001,hi.0-lo.0))
                if line.cues.isEmpty {progress = 0.46*progress+0.54*Double(k)/Double(tokens.count)}
                times.append(lo.1+progress*(hi.1-lo.1))
            }
            times.append(anchors.last!.1)
            for (k,token) in tokens.enumerated() {
                words.append(WordCue(text:String(token),line:i,ordinal:k,start:times[k],end:times[k+1]))
            }
            ranges.append(first..<words.count)
        }
    }
    func cursor(_ t:Double)->Int {
        var l = 0,h = words.count
        while l<h {
            let mid = (l+h)/2
            if words[mid].start <= t { l = mid+1 } else {h = mid}
        }
        return l-1
    }
    func visible(_ i:Int,_ before:Int,_ after:Int)->Range<Int> {
        let start = max(0,i-before)
        return start..<max(start,min(i+after+1,words.count))
    }
}

struct CueFrame {
    let index:Int
    let interlude:Bool
    let wake:Double
    let duration:Double
}
extension Score {
    // All boundaries are on the media clock, including pause, seek and rate changes.
    // The caller supplies playback time adjusted for the selected lead.
    func frame(at seconds:Double) -> CueFrame {
        let i = cursor(seconds)
        let next = i+1 < words.count ? words[i+1].start:Double.infinity
        let end = i < 0 ? -Double.infinity : words[i].end+0.40
        let rest = next-end >= 1.05
        let gap = i < 0 || (rest && seconds >= end)
        let wake = rest && !gap ? end:next
        let interval = i < 0 ? 0.4:next-words[i].start
        return CueFrame(index:i,interlude:gap,wake:wake,duration:min(0.34,max(0.085,interval*0.84)))
    }
    static func isBreak(_ text:String)->Bool {
        let key = text.trimmingCharacters(in:CharacterSet(charactersIn:"♫♬♪♩🎵🎶[]()….- ").union(.whitespacesAndNewlines)).lowercased()
        return key.isEmpty || ["instrumental","instrumental break","music interlude","instrumental solo","guitar solo"].contains(key)
    }
}
extension Score {
    // Better times arrive while a word is on screen. Take them when that word
    // stays, or moves on by one after it had its moment. Otherwise finish this
    // line as it is and take the rest. Nil means wait.
    static func swap(_ old:[Line],_ better:[Line],duration:Double,now:Double,force:Bool = false)->[Line]? {
        let score = Score(old,duration:duration),fresh = Score(better,duration:duration)
        let k = score.cursor(now)
        guard k>=0,score.words.count == fresh.words.count,old.count == better.count else {return better}
        func calm(_ next:Score)->Bool {
            let n = next.cursor(now)
            if n != k && (n != k+1 || now-score.words[k].start<0.18) {return false}
            return n+1>=next.words.count || next.words[n+1].start>now+(n == k ? 0.02:0.14)
        }
        if calm(fresh) {return better}
        // Far apart means the song was in the wrong place, so go there.
        if abs(fresh.words[k].start-score.words[k].start)>2.5 || force {return better}
        var mixed = better
        let line = score.words[k].line
        for i in 0...line {mixed[i] = old[i]}
        if line+1<mixed.count,mixed[line+1].time<=now {return nil}
        return calm(Score(mixed,duration:duration)) ? mixed:nil
    }
}
