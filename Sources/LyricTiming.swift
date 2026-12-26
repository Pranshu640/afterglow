import Foundation
import CryptoKit

// Positive values bring the lyric forward. Store whole tenths so nudges cancel exactly.
struct LyricTiming {
    private let defaults: UserDefaults
    private var key: String?
    private(set) var steps = 0
    // Corrections made by ear for the published times don't apply once a song is matched to the singer.
    private(set) var heard = false
    var seconds: Double { Double(steps) / 10 }
    var label: String {
        guard steps != 0 else { return "Original timing" }
        return String(format:"%.1f s %@",abs(seconds),steps > 0 ? "earlier" : "later")
    }
    init(defaults: UserDefaults) { self.defaults = defaults }
    mutating func select(_ track: Track, heard: Bool = false) {
        self.heard = heard
        // A video and a studio release can have different intros. Include the source
        // and avoid using album or elapsed time, which can change during playback.
        guard track.present, !track.title.isEmpty else {
            key = nil
            steps = 0
            return
        }
        let digest = SHA256.hash(data: Data(track.id.precomposedStringWithCanonicalMapping.utf8))
        let name = (heard ? "lyrics.heard.tenths." : "lyrics.tenths.") + Data(digest).base64EncodedString()
        key = name
        steps = min(100,max(-100,defaults.integer(forKey:name)))
    }
    mutating func adjust(by delta: Int) {
        steps = min(100,max(-100,steps + delta))
        guard let key else { return }
        if steps == 0 { defaults.removeObject(forKey:key) }
        else { defaults.set(steps,forKey:key) }
    }
    mutating func reset() { adjust(by: -steps) }
}
