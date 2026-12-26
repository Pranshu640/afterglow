import AppKit

// covers.sh title artist album seconds small-cover.jpg   Prints the cover found for a browser-sized thumbnail
@main struct Covers {
    static func main() async {
        let a = CommandLine.arguments
        guard a.count == 6, let art = FileManager.default.contents(atPath:a[5]) else {print("Usage: covers.sh title artist album seconds cover");exit(2)}
        var track = Track();track.title = a[1];track.artist = a[2];track.album = a[3];track.duration = Double(a[4]) ?? 0;track.artwork = art
        let source = NSImage(data:art)!, soft = pixelSize(enlarged(source))
        let from = pixelSize(source)
        let found = try? await CoverCatalog.shared.upgrade(track)
        print(a[1],"|",a[3],"|",Int(from.width),"->",found.map {"\($0.image.width) px, difference \(Int($0.difference))"} ?? "no match, soft \(Int(soft.width)) px")
    }
}
