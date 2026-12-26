import Combine
import SwiftUI
import UniformTypeIdentifiers

let appVersion = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1"

enum Page { case lyrics, queue, artwork, album }
enum LyricsState:Equatable { case off, loading, ready, instrumental, error(String) }
final class Player: ObservableObject {
    let remote = Remote(), sound = Sound()
    @Published var track = Track()
    @Published var connected = true
    let mood = Mood()
    @Published var artwork:NSImage? {didSet {mood.change(artwork ?? dusk)}}
    private(set) var blur:NSImage = duskBlur
    var isWide:Bool { guard let art = artwork else {return false};return art.size.width > art.size.height*1.32 }

    @Published var source = ""
    @Published var page:Page = .artwork

    private var artTask:Task<Void,Never>?
    private var artSource:Data?
    private var sourceSize = CGSize.zero
    private var artVersion = UUID()
    private(set) var albumURL:URL?
    @Published var highResolution = !UserDefaults.standard.bool(forKey:"disableCatalog")
    var resolution:String {
        guard artwork != nil else {return "No source artwork"}
        let size = sourceSize
        let suffix = albumURL == nil ? "Source" : "Apple Music"
        return "\(Int(size.width)) × \(Int(size.height)) · \(suffix)"
    }

    func setQuality(_ on:Bool) {
        highResolution = on
        UserDefaults.standard.set(!on,forKey:"disableCatalog")
        var item = track
        if item.artwork == nil {item.artwork = artSource}
        updateArtwork(item,reset:true)
    }

    private func updateArtwork(_ item:Track,reset:Bool) {
        if !reset && (item.artwork == nil || item.artwork == artSource) {return}
        artTask?.cancel()
        let version = UUID()
        artVersion = version
        artSource = item.artwork
        albumURL = nil
        guard let data = item.artwork, let native = NSImage(data:data) else {
            blur = duskBlur;artwork = nil;return
        }
        let pixels = pixelSize(native)
        sourceSize = pixels
        blur = softened(native);artwork = enlarged(native)
        let musicApp = ["com.apple.Music","com.spotify.client"].contains(item.bundle)
        guard highResolution, !item.title.isEmpty, !item.artist.isEmpty,
              musicApp || (!item.album.isEmpty && item.duration >= 20 && item.duration < 1200),
              pixels.width < 1400, abs(pixels.width-pixels.height) < pixels.width*0.1 else {return}
        artTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for:.milliseconds(280))
                guard let replacement = try await CoverCatalog.shared.upgrade(item),
                      !Task.isCancelled, let self, self.artVersion == version,
                      self.track.id == item.id, self.highResolution else {return}
                let image = NSImage(cgImage:replacement.image,size:.zero)
                self.albumURL = replacement.albumURL
                self.sourceSize = pixelSize(image)
                self.blur = softened(image)
                self.artwork = image
            } catch { /* Keep the source at its native size when offline. */ }
        }
    }
    @Published var lyrics: LyricsState = .off
    private(set) var score = Score([],duration:0)
    private(set) var scoreVersion = UUID()
    // Changes with every new timing. scoreVersion only changes with the text.
    private(set) var timingVersion = UUID()
    let follower = Follower()
    private var retiming:Task<Void,Never>?, watching:AnyCancellable?
    @Published var lines = [Line]() {
        didSet {
            score = Score(lines,duration:track.duration);timingVersion = UUID()
            if lines.map(\.text) != oldValue.map(\.text) {scoreVersion = UUID()}
        }
    }
    // Everything on screen starts from here, with a time on each word.
    private func show(_ fresh:[Line]) {
        retiming?.cancel()
        lines = follower.load(fresh,for:track)
        if follower.locked != timing.heard {timing.select(track,heard:follower.locked)}
    }
    #if QA
    func adopt(_ fresh:[Line]) {show(fresh)}
    func perform(_ better:[Line],_ first:Bool) {retime(better,first)}
    #endif
    // Swap in better times when that keeps the word on screen or moves it on. Never back.
    private func retime(_ better:[Line],_ first:Bool) {
        retiming?.cancel()
        let id = track.id
        retiming = Task { @MainActor [weak self] in
            for step in 0..<40 {
                guard let self,!Task.isCancelled,self.track.id == id,better.count == self.lines.count else {return}
                if first && !self.timing.heard {self.timing.select(self.track,heard:true)}
                let now = self.track.playing ? self.track.position()+self.delay+Motion.lead:-1
                if let lines = Score.swap(self.lines,better,duration:self.track.duration,now:now,force:step == 39) {self.lines = lines;return}
                do {try await Task.sleep(for:.milliseconds(50))} catch {return}
            }
        }
    }
    @Published var lyricMode:LyricMode = CommandLine.arguments.contains("--fisheye") ? .lens : (LyricMode(rawValue:UserDefaults.standard.string(forKey:"lyricStyle") ?? "") ?? .rush) {
        didSet {
            #if !QA
            UserDefaults.standard.set(lyricMode.rawValue,forKey:"lyricStyle")
            #endif
        }
    }
    var videoOverlay:()->Void = {}
    @Published var overlayShowing = false
    @Published var adjusting = false
    @Published var plain = ""
    #if QA
    @Published private(set) var timing = LyricTiming(defaults:UserDefaults(suiteName:"local.afterglow.test")!)
    #else
    @Published private(set) var timing = LyricTiming(defaults:.standard)
    #endif
    // Sound reaches the ear later than it leaves the player, most of all over Bluetooth.
    var delay:Double {timing.seconds-(follower.locked ? sound.latency:0)}
    var timed:Bool { !lines.isEmpty || lyrics == .instrumental }
    func adjustTiming(_ tenths:Int) {
        guard !lines.isEmpty else {message("Timed lyrics needed");return}
        if tenths == 0 {timing.reset()} else {timing.adjust(by:tenths)}
        message("Lyrics · \(timing.label)")
    }
    @Published var upcoming = [Upcoming]()
    @Published var fetchingQueue = false
    @Published var toast = ""
    @Published var lockEnabled = UserDefaults.standard.bool(forKey:"lock") {
        didSet {UserDefaults.standard.set(lockEnabled,forKey:"lock")}
    }
    @Published var saved = UserDefaults.standard.stringArray(forKey:"stars") ?? [] {
        didSet {UserDefaults.standard.set(saved,forKey:"stars")}
    }
    @Published var online = UserDefaults.standard.stringArray(forKey:"online") ?? [] {
        didSet {UserDefaults.standard.set(online,forKey:"online")}
    }
    var isSaved:Bool {saved.contains(track.id)}
    var granted:Bool {online.contains(track.bundle)}
    var floatPlayer:()->Void = {}
    var expand:()->Void = {}
    var lockChanged:()->Void = {}
    var hideLock:()->Void = {}
    private var toastJob:DispatchWorkItem?, clearJob:DispatchWorkItem?
    private var lookupTask:Task<Void,Never>?
    private var local = [String:[Line]]()
    private var cache = [String:Song]()
    private var queueID = UUID()
    private let session = URLSession(configuration:.ephemeral)
    private var lastSeek:Date = .distantPast
    func start() {
        connected = true
        follower.apply = {[weak self] in self?.retime($0,$1)}
        watching = follower.$status.removeDuplicates().dropFirst().receive(on:RunLoop.main).sink {[weak self] _ in self?.objectWillChange.send()}
        remote.listen { [weak self] event in
            guard let self else {return}
            self.clearJob?.cancel()
            guard let event else {self.connected = false; self.accept(Track());return}
            if !event.present {
                let job = DispatchWorkItem { [weak self] in self?.accept(Track()) }
                self.clearJob = job
                DispatchQueue.main.asyncAfter(deadline:.now()+0.9,execute:job)
            } else {self.accept(event)}
        }
    }
    func accept(_ new:Track) {
        var new = new
        let changed = new.id != track.id
        let newRelease = new.album != track.album || (track.duration == 0 && new.duration > 0)
        if !changed && new.artwork == nil {new.artwork = artSource}
        updateArtwork(new,reset:changed || newRelease)
        if !changed && Date().timeIntervalSince(lastSeek) < 0.65 && abs(new.position()-track.position()) > 2 {
            new.elapsed = track.position();new.timestamp = Date()
        }
        // Browsers report the position again and again, a few hundredths of a second
        // apart. Ease into those so the lyrics don't twitch, and follow real jumps.
        let gap = new.position()-track.position()
        let same = !changed && new.playing && track.playing && new.rate == track.rate
        if same && abs(gap)<0.35 {new.elapsed = track.position()+gap*0.2;new.timestamp = Date()}
        let jumped = changed || !same || abs(gap)>=0.35
        let queueChanged = changed || track.index != new.index || track.total != new.total
        mood.rhythm.match(new)
        track = new
        if !changed {follower.clock(new,jumped:jumped)}
        if changed {
            timing.select(new)
            toastJob?.cancel()
            toast = ""
            lastSeek = .distantPast
            source = NSRunningApplication.runningApplications(withBundleIdentifier:new.bundle).first?.localizedName ?? (new.bundle == "com.apple.Music" ? "Music" : new.bundle == "com.spotify.client" ? "Spotify" : new.bundle.components(separatedBy:".").last?.capitalized ?? "Media")

            loadLyrics()
            lockChanged()
        }
        if queueChanged {
            upcoming = []
            if page == .queue {loadQueue()}
        }
    }
    func openSource() {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier:track.bundle).first {app.activate(options:[])}
    }
    func message(_ s:String) {
        toastJob?.cancel();toast = s
        let job = DispatchWorkItem { [weak self] in self?.toast = "" }
        toastJob = job
        DispatchQueue.main.asyncAfter(deadline:.now()+2.2,execute:job)
    }
    func star() {
        if isSaved {saved.removeAll{$0 == track.id};message("Removed from favorites")}
        else {saved.insert(track.id,at:0);message("Saved in Afterglow")}
    }
    func command(_ a:[String]) {
        guard track.present else {return}
        remote.run(a) { [weak self] data in
            if data == nil {self?.message("Control unavailable in this player")}
        }
    }
    func send(_ n:Int) {if track.allows(n) {command(["send",String(n)])}}
    func playPause() {send(track.allows(2) ? 2 : track.playing ? 1 : 0)}
    func seek(_ time:Double) {
        guard track.seekable else {return}
        lastSeek = Date()
        track.elapsed = min(track.duration,max(0,time));track.timestamp = lastSeek
        follower.clock(track,jumped:true)
        command(["seek",String(Int(track.elapsed*1e6))])
        let stamp = lastSeek, id = track.id
        DispatchQueue.main.asyncAfter(deadline:.now()+1.1) { [weak self] in
            guard let self, stamp == self.lastSeek, id == self.track.id else {return}
            self.remote.run(["get","--micros","--no-artwork"]) { [weak self] data in
                guard let self, stamp == self.lastSeek, let data, let json = try? JSONSerialization.jsonObject(with:data) as? [String:Any] else {return}
                let actual = Track(json)
                if actual.id == self.track.id && abs(self.track.position()-actual.position()) > 2 {
                    self.track.timestamp = actual.timestamp;self.track.elapsed = actual.elapsed
                    self.follower.clock(self.track,jumped:true)
                    self.message("The source didn’t accept the seek")
                }
            }
        }
    }
    func skip(_ forward:Bool) {
        let id = forward ? 4 : 5
        if track.allows(id) {send(id)}
        else if track.seekable {seek(track.position() + (forward ? 15 : -15))}
        else {send(forward ? 13 : 12)}
    }
    func select(_ page:Page) {

        self.page = page
        if page == .queue {loadQueue()}
    }
    func loadQueue() {
        let token = UUID()
        queueID = token
        guard track.present else {fetchingQueue = false;return}
        fetchingQueue = true
        remote.run(["queue"]) { [weak self] data in
            guard let self,self.queueID == token else {return}
            self.fetchingQueue = false
            let items = (try? JSONDecoder().decode([Upcoming].self,from:data ?? Data())) ?? []
            self.upcoming = Upcoming.afterCurrent(items,track:self.track)
        }
    }
    func toggleLyrics() {
        if granted {online.removeAll{$0 == track.bundle}}
        else if track.present {online.append(track.bundle)}
        select(granted || imported ? .lyrics:.artwork)
        loadLyrics()
    }
    func use(_ song:Song) {
        show(song.timed ?? Line.parse(song.syncedLyrics ?? ""))
        plain = song.plainLyrics ?? ""
        if lines.isEmpty && plain.isEmpty {lyrics = song.instrumental == true ? .instrumental:.error("No lyrics found")}
        else {lyrics = .ready}
    }
    func loadLyrics() {
        lookupTask?.cancel()
        show([]);plain = "";lyrics = .off
        let item = track
        if let imported = local[item.id] {show(imported); lyrics = .ready; return}
        guard granted,item.present,!item.title.isEmpty else {return}
        if let song = cache[item.id] {use(song);return}
        lyrics = .loading
        lookupTask = Task { @MainActor [weak self] in
            guard let self else {return}
            do {
                try await Task.sleep(for:.milliseconds(600))
                let key = item.lookup
                var queries = [[URLQueryItem(name:"track_name",value:key.title)]]
                if !key.artist.isEmpty {
                    queries.insert(queries[0]+[URLQueryItem(name:"artist_name",value:key.artist)],at:0)
                }
                for (n,query) in queries.enumerated() {
                    if n > 0 {try await Task.sleep(for:.milliseconds(500))}
                    var url = URLComponents(string:"https://lrclib.net/api/search")!
                    url.queryItems = query
                    var request = URLRequest(url:url.url!,timeoutInterval:12)
                    request.setValue("Afterglow/\(appVersion) (macOS)",forHTTPHeaderField:"User-Agent")
                    let (data,response) = try await self.session.data(for:request)
                    try Task.checkCancellation()
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else {throw URLError(.badServerResponse)}
                    let songs = try JSONDecoder().decode([Song].self,from:data)
                    if let match = Song.best(songs,for:item) {
                        if self.cache.count >= 24 {self.cache.removeAll()}
                        self.cache[item.id] = match;self.use(match)
                        // A hand-timed version of the same recording beats one time per line.
                        if !(match.syncedLyrics ?? "").contains("<"),let timed = await HandTimed.shared.lines(for:item,like:Line.parse(match.syncedLyrics ?? "")),
                           !Task.isCancelled,self.track.id == item.id {
                            self.cache[item.id]?.timed = timed
                            self.show(timed);self.lyrics = .ready
                        }
                        return
                    }
                }
                self.lyrics = .error("No matching lyrics")
            } catch {
                if !Task.isCancelled {self.lyrics = .error("Couldn’t reach LRCLIB")}
            }
        }
    }
    func file() {
        let item = track
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension:"lrc") ?? .data, .plainText]
        panel.message = "Choose a timed .lrc file for this track."
        guard panel.runModal() == .OK, item.id == track.id, let url = panel.url else {return}
        guard let data = try? Data(contentsOf:url), data.count < 2_000_000,
              let text = String(data:data,encoding:.utf8), !Line.parse(text).isEmpty else {message("No timed lines in this file");return}
        local[item.id] = Line.parse(text);loadLyrics();select(.lyrics)
    }
    func matchSinger(_ on:Bool) {follower.enabled = on;if track.present {loadLyrics()}}
    func listenAgain() {follower.halt();follower.forget();loadLyrics();message("Listening again")}
    func clearFile() {local.removeValue(forKey:track.id);loadLyrics()}
    var imported:Bool {local[track.id] != nil}
}
