import SwiftUI

// Records the real interface on a slowed clock, one frame per presentation time.
// Usage: Afterglow --clip spec.json   (SLOW sets the clock divisor, FOCUS hides controls)
struct ClipSpec:Decodable {
    struct Event:Decodable {let t:Double;var art:String?;var mode:String?;var finish:String?;var page:String?;var title:String?;var artist:String?}
    let out:String, lrc:String, width:Double, height:Double, pixels:Int
    let start:Double, length:Double, fps:Double, duration:Double
    let title:String, artist:String
    var mode:String?, art:String?, page:String?, finish:String?
    var bpm:Double?, shade:Double?, waves:Double?, preroll:Double?, mini:Bool?
    var events:[Event]?
}
extension App {
    func recordClip() {
        let spec = try! JSONDecoder().decode(ClipSpec.self,from:Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments.last!)))
        let out = URL(fileURLWithPath:spec.out,isDirectory:true)
        try! FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
        let small = spec.mini == true
        main.setFrameAutosaveName("")
        main.setContentSize(.init(width:spec.width,height:spec.height))
        main.center()
        if small {
            main.contentView = nil
            mountCompact(mini,false)
            mini.orderBack(nil)
        } else {main.orderBack(nil)}
        let view = small ? mini.contentView!:main.contentView!
        let pre = spec.preroll ?? 0.6
        let begin = Date()
        func apply(art:String?,mode:String?,finish:String?,page:String?,title:String? = nil,artist:String? = nil) {
            if let finish {player.mood.finish = Finish(rawValue:finish)!}
            if let art {
                var item = player.track
                if let title {item.title = title}
                if let artist {item.artist = artist}
                let kept = player.lines
                item.artwork = try! Data(contentsOf:URL(fileURLWithPath:art))
                player.accept(item)
                player.lines = kept;player.lyrics = kept.isEmpty ? .off:.ready
            }
            if let mode {player.lyricMode = LyricMode(rawValue:mode)!}
            if let page {player.select(page == "art" ? .artwork:page == "album" ? .album:.lyrics)}
        }
        var info:[String:Any] = ["title":spec.title,"artist":spec.artist,"bundleIdentifier":"local.afterglow.demo",
            "elapsedTimeMicros":(spec.start-pre)*1e6,"durationMicros":spec.duration*1e6,"playing":true,"playbackRate":1.0/motionScale]
        info["bpm"] = spec.bpm ?? 120
        player.setQuality(false)
        player.accept(Track(info))
        player.track.timestamp = begin
        player.mood.poster = true;player.mood.custom = false;player.mood.motion = true;player.mood.showWaves = true
        player.mood.intensity = 0.9;player.mood.thickness = 3.4
        player.mood.shade = spec.shade ?? 0.43
        player.mood.waves = spec.waves ?? 0.38
        player.lines = Line.parse(try! String(contentsOfFile:spec.lrc,encoding:.utf8))
        player.lyrics = .ready
        apply(art:spec.art,mode:spec.mode ?? "Flow",finish:spec.finish ?? "Original",page:spec.page ?? "lyrics")
        var pending = (spec.events ?? []).sorted {$0.t < $1.t}
        let high = Int((Double(spec.pixels)*view.bounds.height/view.bounds.width).rounded())
        let writer = OperationQueue();writer.maxConcurrentOperationCount = 4
        let total = Int((spec.length*spec.fps).rounded())
        var frame = 0, late = 0
        func shoot() {
            autoreleasepool {
                let bitmap = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:spec.pixels,pixelsHigh:high,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
                bitmap.size = view.bounds.size
                view.layoutSubtreeIfNeeded()
                CATransaction.begin();CATransaction.setDisableActions(true)
                var restore = [()->Void]()
                snapshotMotion(view,&restore)
                view.cacheDisplay(in:view.bounds,to:bitmap)
                restore.forEach {$0()}
                CATransaction.commit()
                let file = out.appendingPathComponent(String(format:"%05d.",frame)+(small ? "png":"jpg"))
                writer.addOperation {
                    try! bitmap.representation(using:small ? .png:.jpeg,properties:small ? [:]:[.compressionFactor:0.93])!.write(to:file)
                }
            }
        }
        let timer = Timer(timeInterval:0.004,repeats:true) { timer in
            let now = Date().timeIntervalSince(begin)/motionScale-pre
            while let next = pending.first, now >= next.t {
                pending.removeFirst();apply(art:next.art,mode:next.mode,finish:next.finish,page:next.page,title:next.title,artist:next.artist)
            }
            guard now >= Double(frame)/spec.fps else {return}
            if now >= Double(frame+1)/spec.fps {late += 1}
            shoot();frame += 1
            if frame >= total {
                timer.invalidate();writer.waitUntilAllOperationsAreFinished()
                print("frames",total,"late",late);fflush(stdout);NSApp.terminate(nil)
            }
        }
        RunLoop.main.add(timer,forMode:.common)
    }
}
