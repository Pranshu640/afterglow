import Foundation

struct Track {
    var title = "", artist = "", album = "", bundle = "", artwork: Data?
    var duration = 0.0, elapsed = 0.0, timestamp = Date(), rate = 0.0
    var bpm:Double?
    var playing = false
    var commands: Set<Int>? = nil
    var shuffle: Int?, repeatMode: Int?, index: Int?, total: Int?
    var id: String { [bundle, title, artist].joined(separator:"\u{1F}") }
    var present: Bool { !bundle.isEmpty }
    func allows(_ id: Int) -> Bool { present && (commands?.contains(id) ?? true) }
    var seekable: Bool { duration > 0 && allows(24) }
    func position(_ date: Date = Date()) -> Double {
        let value = elapsed + (playing ? max(0,date.timeIntervalSince(timestamp)) * rate : 0)
        return max(0,min(duration > 0 ? duration : .greatestFiniteMagnitude, value))
    }
    init(_ json: [String:Any] = [:]) {
        func string(_ k:String) -> String { (json[k] as? String ?? "").trimmingCharacters(in:.whitespacesAndNewlines) }
        func seconds(_ k:String) -> Double { (json[k] as? NSNumber)?.doubleValue ?? 0 }
        bundle = string("parentApplicationBundleIdentifier")
        if bundle.isEmpty { bundle = string("bundleIdentifier") }
        let tempo = max(seconds("bpm"),seconds("beatsPerMinute"))
        if (45...220).contains(tempo) {bpm = tempo}
        title = string("title")
        artist = string("artist")
        album = string("album")
        duration = max(0,seconds("durationMicros") / 1e6)
        if duration > 31_536_000 { duration = 0 }
        elapsed = max(0,seconds("elapsedTimeMicros") / 1e6)
        if seconds("timestampEpochMicros") > 0 { timestamp = Date(timeIntervalSince1970:seconds("timestampEpochMicros") / 1e6) }
        playing = json["playing"] as? Bool ?? false
        rate = seconds("playbackRate")
        if playing && rate == 0 { rate = 1 }
        if let items = json["supportedCommands"] as? [[String:Any]], !items.isEmpty {
            commands = Set(items.compactMap { $0["enabled"] as? Bool == false ? nil : $0["id"] as? Int })
        }
        shuffle = json["shuffleMode"] as? Int
        repeatMode = json["repeatMode"] as? Int
        total = json["totalQueueCount"] as? Int
        index = json["queueIndex"] as? Int
        if let art = json["artworkData"] as? String { artwork = Data(base64Encoded:art) }
    }
    var lookup: (title:String, artist:String) {
        var t = title.replacingOccurrences(of:#"(?i)\s*(?:\||-|–)\s*(?:YouTube(?: Music)?|Spotify|Apple Music)$"#,with:"",options:.regularExpression)
        t = t.replacingOccurrences(of:#"(?i)\s*[\(\[][^)\]]*(?:official|video|lyric|audio|visuali[sz]er|4k|hd)[^)\]]*[\)\]]"#,with:"",options:.regularExpression)
        var a = artist.replacingOccurrences(of:#"(?i)\s*(- Topic|VEVO)$"#,with:"",options:.regularExpression)
        for delimiter in [" - "," – "," — "] {
            if let range = t.range(of:delimiter), bundle != "com.apple.Music", bundle != "com.spotify.client" {
                a = String(t[..<range.lowerBound])
                t = String(t[range.upperBound...])
                break
            }
        }
        return (t.trimmingCharacters(in:.whitespaces), a.trimmingCharacters(in:.whitespaces))
    }
}
struct Line:Equatable {
    struct Cue:Equatable {
        let time:Double
        let fraction:Double
    }
    var time:Double, text:String
    var cues = [Cue]()
    // Follow the full line interval for ordinary phrases. Bound a long silence
    // after the phrase so a few words don't drift across an instrumental break.
    func estimatedEnd(until next:Double) -> Double {
        let count = Double(text.split(whereSeparator:{$0.isWhitespace}).count)
        let gap = next-time
        if gap > 0 && gap <= max(6.5, count*1.15+1.5) {return next}
        return time + min(8.5,max(1.1,count*0.55+0.6))
    }
    func sweepEnd(until next:Double) -> Double {
        guard let last = cues.last else {return estimatedEnd(until:next)}
        if last.fraction >= 1 {return last.time}
        return min(next,last.time+1.25)
    }
    func progress(at clock:Double,until next:Double) -> Double {
        guard clock > time else {return 0}
        var anchor = Cue(time:time,fraction:0)
        for cue in cues {
            if clock < cue.time {
                return anchor.fraction + (cue.fraction-anchor.fraction)*(clock-anchor.time)/max(0.001,cue.time-anchor.time)
            }
            anchor = cue
        }
        let end = sweepEnd(until:next)
        return min(1,anchor.fraction + (1-anchor.fraction)*max(0,clock-anchor.time)/max(0.001,end-anchor.time))
    }
    static func parse(_ string:String) -> [Line] {
        let tag = try! NSRegularExpression(pattern:#"\[(\d{1,4}):(\d{1,2}(?:[.:]\d+)?)\]"#)
        let word = try! NSRegularExpression(pattern:#"<(\d{1,4}):(\d{1,2}(?:[.:]\d+)?)>"#)
        var result = [Line](), adjustment = 0.0
        func seconds(_ match:NSTextCheckingResult,_ source:NSString) -> Double {
            let minutes = Double(source.substring(with:match.range(at:1))) ?? 0
            let seconds = Double(source.substring(with:match.range(at:2)).replacingOccurrences(of:":",with:".")) ?? 0
            return minutes*60+seconds
        }
        for row in string.components(separatedBy:.newlines) {
            let ns = row as NSString
            if row.lowercased().hasPrefix("[offset:"), let n = Double(row.dropFirst(8).dropLast()), n.isFinite { adjustment = n/1000 }
            let matches = tag.matches(in:row,range:NSRange(location:0,length:ns.length))
            guard let last = matches.last else {continue}
            let raw = ns.substring(from:NSMaxRange(last.range)).trimmingCharacters(in:.whitespaces)
            let body = raw as NSString
            var text = "", cursor = 0, timings = [(Double,Int)]()
            for stamp in word.matches(in:raw,range:NSRange(location:0,length:body.length)) {
                text += body.substring(with:NSRange(location:cursor,length:stamp.range.location-cursor))
                timings.append((seconds(stamp,body),text.count))
                cursor = NSMaxRange(stamp.range)
            }
            text += body.substring(from:cursor)
            let clean = text.trimmingCharacters(in:.whitespaces)
            guard !clean.isEmpty else {continue}
            let lead = text.prefix(while:{$0.isWhitespace}).count
            let baseline = seconds(matches[0],ns)
            for m in matches {
                let start = seconds(m,ns)
                let cues = timings.map { timing,index in
                    Cue(time:max(start,timing+start-baseline),fraction:min(1,Double(max(0,index-lead))/Double(clean.count)))
                }
                result.append(Line(time:start,text:clean,cues:cues))
            }
        }
        return result.sorted {$0.time < $1.time}.map { line in
            let words = line.cues.map {Cue(time:max(0,$0.time-adjustment),fraction:$0.fraction)}
            return Line(time:max(0,line.time-adjustment),text:line.text,cues:words)
        }
    }
}
struct Song: Decodable {
    var trackName:String, artistName:String, duration:Double?, syncedLyrics:String?, plainLyrics:String?, instrumental:Bool?
    var timed:[Line]? = nil
    private enum CodingKeys:String,CodingKey {case trackName,artistName,duration,syncedLyrics,plainLyrics,instrumental}
    static func normalized(_ s:String) -> String {
        s.folding(options:[.diacriticInsensitive,.caseInsensitive],locale:.current).filter { $0.isNumber || $0.isLetter }
    }
    static func best(_ songs:[Song], for track:Track) -> Song? {
        let key = track.lookup
        let t = normalized(key.title), a = normalized(key.artist)
        var best:Song?, high = -1.0
        for song in songs {
            let title = normalized(song.trackName), artist = normalized(song.artistName)
            let exact = t == title
            guard exact || (min(t.count,title.count) >= 5 && (title.hasPrefix(t) || t.hasPrefix(title))) else {continue}
            let matches = !a.isEmpty && !artist.isEmpty && (a.contains(artist) || artist.contains(a))
            let diff = track.duration > 0 && (song.duration ?? 0) > 0 ? abs(track.duration - (song.duration ?? 0)) : 999
            guard matches || (exact && diff < 3) else {continue}
            let synced = !(song.syncedLyrics ?? "").isEmpty
            guard synced || !(song.plainLyrics ?? "").isEmpty || song.instrumental == true else {continue}
            let score = (exact ? 4.0 : 0) + (matches ? 4.0 : 0) + (synced ? 6.0 : 0) + max(0,5-diff*0.6)
            if score > high {best = song; high = score}
        }
        return best
    }
}
struct Upcoming: Decodable {
    let title: String, artist: String, isCurrent: Bool
    static func afterCurrent(_ items:[Upcoming],track:Track) -> [Upcoming] {
        guard let i = items.firstIndex(where:{$0.isCurrent}) ?? items.firstIndex(where:{$0.title == track.title}),
              items[i].title == track.title else { return [] }
        return Array(items.dropFirst(i+1).prefix(30))
    }
}
func clockText(_ t:Double) -> String {
    let n = Int(max(0,min(31536000,t)))
    if n >= 3600 { return String(format:"%d:%02d:%02d",n/3600,n/60%60,n%60) }
    return String(format:"%d:%02d",n/60,n%60)
}
