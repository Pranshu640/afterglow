import Foundation

// Word times set by hand, from the open AMLL TTML database (CC0).
actor HandTimed {
    static let shared = HandTimed()
    private struct Entry {let title:String, artists:[String], file:String}
    private let root = "https://raw.githubusercontent.com/amll-dev/amll-ttml-db/main/"
    private let session = URLSession(configuration:.ephemeral)
    private var entries:[Entry]?

    func lines(for track:Track,like lines:[Line]) async -> [Line]? {
        let key = track.lookup, title = Song.normalized(key.title), artist = Song.normalized(key.artist)
        guard !title.isEmpty,!artist.isEmpty,let entries = await index() else {return nil}
        let found = entries.filter { e in e.title == title && e.artists.contains {$0 == artist || artist.contains($0) || $0.contains(artist)}}
        // Later entries are revisions of earlier ones.
        for entry in found.suffix(3).reversed() {
            guard let url = URL(string:root+"raw-lyrics/"+entry.file),let (data,response) = try? await session.data(from:url),
                  (response as? HTTPURLResponse)?.statusCode == 200,data.count<3_000_000 else {continue}
            let timed = Self.parse(data)
            if Self.fits(timed,lines,duration:track.duration) {return timed}
        }
        return nil
    }
    // The same recording: most lines agree with the ones already found.
    static func fits(_ timed:[Line],_ lines:[Line],duration:Double)->Bool {
        guard timed.count>=6,duration<=0 || timed.last!.time<duration else {return false}
        guard !lines.isEmpty else {return duration>0 && timed.last!.time>duration*0.5}
        // Spelling and line breaks differ between sources, so compare word by word,
        // near the start and near the end. A different edit drifts apart by then.
        let a = WordTimes.words(timed,duration:duration), b = WordTimes.words(lines,duration:duration)
        let size = min(80,a.count/3)
        let offsets = [Array(a.prefix(size)),Array(a.suffix(size))].compactMap { part -> Double? in
            let heard = part.map {Heard(key:$0.key,start:$0.time,end:$0.time+0.2,confidence:1)}
            guard let match = Align.match(heard,b,near:0),match.words.count*2>=part.count else {return nil}
            return match.offset
        }
        return offsets.count == 2 && offsets.allSatisfy {abs($0)<1.2} && abs(offsets[0]-offsets[1])<0.8
    }
    private func index() async -> [Entry]? {
        if let entries {return entries}
        let cache = FileManager.default.urls(for:.cachesDirectory,in:.userDomainMask).first?.appendingPathComponent("Afterglow-word-index.jsonl")
        var data:Data?
        if let cache,let age = (try? FileManager.default.attributesOfItem(atPath:cache.path))?[.modificationDate] as? Date,age.timeIntervalSinceNow > -604_800 {data = try? Data(contentsOf:cache)}
        if data == nil,let url = URL(string:root+"metadata/raw-lyrics-index.jsonl"),let (body,response) = try? await session.data(from:url),(response as? HTTPURLResponse)?.statusCode == 200 {
            data = body
            if let cache {try? body.write(to:cache,options:.atomic)}
        }
        guard let data else {return nil}
        var list = [Entry]()
        for row in data.split(separator:10) {
            guard let object = try? JSONSerialization.jsonObject(with:row) as? [String:Any],let file = object["rawLyricFile"] as? String,
                  !file.contains("/"),let meta = object["metadata"] as? [[Any]] else {continue}
            func values(_ name:String)->[String] {meta.first {$0.first as? String == name}?.last as? [String] ?? []}
            let artists = values("artists").map(Song.normalized).filter {$0.count>1}
            for title in Set(values("musicName").map(Song.normalized)) where !title.isEmpty {list.append(Entry(title:title,artists:artists,file:file))}
        }
        entries = list
        return list
    }
    static func parse(_ data:Data)->[Line] {
        let reader = Reader(),parser = XMLParser(data:data)
        parser.delegate = reader;parser.shouldResolveExternalEntities = false
        return parser.parse() ? reader.lines.sorted {$0.time<$1.time}:[]
    }
    private final class Reader:NSObject,XMLParserDelegate {
        var lines = [Line]()
        private var text = "", marks = [(Int,Double)](), end = 0.0, inside = false, skip = 0
        private var spanEnd:Double?
        private func seconds(_ s:String?)->Double? {
            guard let s else {return nil}
            var total = 0.0
            for part in s.split(separator:":") {guard let v = Double(part.replacingOccurrences(of:"s",with:"")) else {return nil};total = total*60+v}
            return total
        }
        func parser(_ parser:XMLParser,didStartElement name:String,namespaceURI:String?,qualifiedName:String?,attributes a:[String:String]) {
            if skip>0 {skip += 1;return}
            if name == "p" {text = "";marks = [];end = 0;inside = true}
            else if name == "span",inside {
                if a["ttm:role"] != nil {skip = 1;return}
                // The start belongs to the first letter that follows.
                if let start = seconds(a["begin"]) {marks.append((text.count,start))}
                spanEnd = seconds(a["end"])
            } else if inside {skip = 1}
        }
        func parser(_ parser:XMLParser,foundCharacters s:String) {if inside && skip == 0 {text += s.replacingOccurrences(of:"\n",with:" ")}}
        func parser(_ parser:XMLParser,didEndElement name:String,namespaceURI:String?,qualifiedName:String?) {
            if skip>0 {skip -= 1;return}
            if name == "span",let e = spanEnd {end = max(end,e);spanEnd = nil}
            guard name == "p",inside else {return}
            inside = false
            let clean = text.trimmingCharacters(in:.whitespaces), lead = text.prefix {$0 == " "}.count, count = Double(clean.count)
            guard let first = marks.first,!clean.isEmpty else {return}
            var cues = [Line.Cue]()
            for (place,time) in marks where time>=(cues.last?.time ?? 0) {cues.append(Line.Cue(time:time,fraction:min(1,Double(max(0,place-lead))/count)))}
            if end>(cues.last?.time ?? 0) {cues.append(Line.Cue(time:end,fraction:1))}
            lines.append(Line(time:first.1,text:clean,cues:cues))
        }
    }
}
