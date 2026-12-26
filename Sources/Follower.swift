import AppKit
import CoreAudio
import CryptoKit

// Keeps the lyrics with the singer. Every few seconds it matches the words it
// heard to the lyrics and moves them to where they were really sung. What it
// learns is kept, so the next play is right from the first line.
final class Follower:ObservableObject {
    struct Sample {var samples = [Float](), start = Date(), rate = 48000.0, silence = 0.0}
    struct Input {
        var start:(String)->Bool, read:(Date)->Sample, stop:()->Void
        static func live()->Input? {
            guard #available(macOS 26,*) else {return nil}
            let tap = Tap()
            return Input(start:tap.start,read:{let r = tap.recent(since:$0);return Sample(samples:r.samples,start:r.start,rate:r.rate,silence:r.silence)},stop:tap.stop)
        }
    }
    static var supported:Bool {if #available(macOS 26,*) {return true};return false}

    @Published private(set) var status = ""
    @Published private(set) var locked = false
    @Published var enabled = !UserDefaults.standard.bool(forKey:"ignoreVoice") {
        didSet {
            #if !QA
            UserDefaults.standard.set(!enabled,forKey:"ignoreVoice")
            #endif
            refresh()
        }
    }
    var apply:([Line],Bool)->Void = {_,_ in}
    var folder:URL? = FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask).first?.appendingPathComponent("Afterglow/Timing")
    #if QA
    var input:Input?
    #else
    lazy var input = Input.live()
    #endif

    private var track = Track(), base = [Line](), words = [WordTimes.Word]()
    private static let pause = 0.9
    private var steady = Date()
    private var task:Task<Void,Never>?
    private var file:URL?
    private var known = [Int:Double](), fresh = [Int:[Double]]()
    private var near:Double?, doubt:Double?, misses = 0

    // MARK: Song and clock

    func load(_ lines:[Line],for item:Track)->[Line] {
        halt()
        base = lines;track = item
        words = WordTimes.words(lines,duration:item.duration)
        known = [:];fresh = [:];near = nil;doubt = nil;misses = 0;locked = false;status = "";file = nil
        guard !words.isEmpty else {return lines}
        let text = item.id+"\n"+lines.map(\.text).joined(separator:"\n")
        let name = SHA256.hash(data:Data(text.utf8)).map {String(format:"%02x",$0)}.joined()
        file = folder?.appendingPathComponent(name+".json")
        if enabled,let file,let data = try? Data(contentsOf:file),let saved = try? JSONDecoder().decode([Int:Double].self,from:data) {
            known = saved.filter {words.indices.contains($0.key) && $0.value.isFinite}
            if known.count>=4 {locked = true;near = shift(known)}
        }
        refresh()
        return WordTimes.retimed(lines,duration:item.duration,heard:usable(known),shift:near ?? 0)
    }
    // `jumped` means audio from before now no longer lines up with the clock.
    func clock(_ item:Track,jumped:Bool) {
        let was = track.playing
        guard item.id == track.id else {halt();return}
        track = item
        if jumped {steady = Date()}
        if was != item.playing {refresh()}
    }
    func refresh() {
        guard enabled,Self.supported,input != nil,track.playing,words.count>=8 else {halt();return}
        guard task == nil else {return}
        task = Task { @MainActor [weak self] in await self?.follow()}
    }
    func halt() {
        guard task != nil else {return}
        task?.cancel();task = nil;input?.stop();save()
    }

    // MARK: Listening

    @MainActor private func follow() async {
        guard #available(macOS 26,*),let input else {return}
        if !locked {status = "Listening for the vocals"}
        let locale:Locale
        do {
            guard let found = try await Ear.prepare(base.map(\.text).joined(separator:"\n")) else {status = "Vocal matching isn’t available for this language";return}
            locale = found
        } catch {status = "Couldn’t get the speech model from Apple";return}
        guard !Task.isCancelled else {return}
        while !input.start(track.bundle) {
            do {try await Task.sleep(for:.seconds(2))} catch {return}
        }
        var good = 0
        while !Task.isCancelled {
            // A first play is corrected while each line is sung. After that a glance is enough.
            let learned = known.count*10>=words.count*7
            do {try await Task.sleep(for:.seconds(learned ? 4:Follower.pause))} catch {return}
            guard track.playing else {continue}
            let part = input.read(max(steady,Date().addingTimeInterval(locked && !learned ? -14:-24)))
            if part.silence>8 {
                status = "No sound from this player. Check System Settings → Privacy & Security → Screen & System Audio Recording."
                continue
            }
            let length = Double(part.samples.count)/part.rate
            guard length>=5 else {continue}
            let item = track, origin = item.elapsed+part.start.timeIntervalSince(item.timestamp)*item.rate
            guard let raw = try? await Ear.words(part.samples,rate:part.rate,locale:locale),!Task.isCancelled else {continue}
            guard item.id == track.id,part.start>=steady.addingTimeInterval(-0.1) else {continue}
            // Words cut by either end of the clip have unreliable starts.
            let heard = raw.filter {$0.start>0.35 && $0.end<length-0.2}.map {
                Heard(key:$0.key,start:origin+$0.start*item.rate,end:origin+$0.end*item.rate,confidence:$0.confidence)
            }
            if take(heard) {good += 1}
            // Once the whole song is known there is no reason to keep listening.
            if good>=6,learned {input.stop();save();return}
        }
    }
    // Returns whether the words fit the lyrics.
    @discardableResult func take(_ heard:[Heard])->Bool {
        guard heard.count>=4 else {return false}
        guard let match = Align.match(heard,words,near:near) else {
            misses += 1
            if misses>=4 {near = nil;doubt = nil}
            return false
        }
        // A long way off can be right, a video has its own intro, but ask twice.
        if near == nil && abs(match.offset)>1.5 && abs((doubt ?? .infinity)-match.offset)>0.6 {doubt = match.offset;return false}
        misses = 0;near = match.offset
        for (n,time) in match.words {fresh[n] = Array(((fresh[n] ?? [])+[time]).suffix(4))}
        let now = fresh.mapValues(Align.median)
        // The player's clock can start a little differently on every play.
        let common = now.keys.filter {known[$0] != nil}
        let slip = common.count>=4 ? Align.median(common.map {now[$0]!-known[$0]!}):0
        var all = known.mapValues {$0+slip}
        for (n,time) in now {all[n] = all[n].map {abs($0-time)<0.3 ? ($0+time)/2:time} ?? time}
        let first = !locked
        locked = true;status = "Matched to the singer"
        apply(WordTimes.retimed(base,duration:track.duration,heard:usable(all),shift:shift(now)),first)
        learned = all;rounds += 1
        if rounds%4 == 0 {write()}
        return true
    }
    private var learned = [Int:Double](), rounds = 0

    // Lines timed by hand are better than what can be heard. They only move together.
    private func usable(_ heard:[Int:Double])->[Int:Double] {heard.filter {base[words[$0.key].line].cues.isEmpty}}
    private func shift(_ heard:[Int:Double])->Double {
        let exact = heard.keys.filter {!base[words[$0].line].cues.isEmpty}
        let starts = heard.keys.filter {words[$0].ordinal<2}
        let keys = exact.count>=4 ? exact:starts.count>=4 ? starts:Array(heard.keys)
        return Align.median(keys.sorted().suffix(40).map {heard[$0]!-words[$0].time})
    }
    private func save() {
        guard learned.count>=8 else {return}
        write()
        known = learned;fresh = [:];learned = [:]
    }
    private func write() {
        guard let file,learned.count>=8 else {return}
        try? FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try? JSONEncoder().encode(learned.mapValues {($0*1000).rounded()/1000}).write(to:file,options:.atomic)
    }
    func forget() {
        if let file {try? FileManager.default.removeItem(at:file)}
        learned = [:];known = [:];fresh = [:]
    }
}
