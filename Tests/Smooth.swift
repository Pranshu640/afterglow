import SwiftUI

// Plays a score at full speed and samples the word on every display refresh.
// Reports how the motion behaves, so smoothness is measured and not guessed.
private final class Probe:NSObject {
    let tick:(CFTimeInterval)->Void
    init(_ tick:@escaping (CFTimeInterval)->Void) {self.tick = tick}
    @objc func step(_ link:CADisplayLink) {tick(link.timestamp)}
}
private var held = [Any]()
extension App {
    func gallery() {}
    func recordClip() {}
    func recordDemo() {}
    func preview() {
        let mode = LyricMode(rawValue:ProcessInfo.processInfo.environment["MODE"] ?? "Rush")!
        main.setFrameAutosaveName("");main.setContentSize(.init(width:1280,height:720));main.center()
        player.accept(Track(["title":"Smooth","artist":"Afterglow","bundleIdentifier":"local.afterglow.demo","elapsedTimeMicros":0,"durationMicros":238000000,"playing":true,"playbackRate":1.0]))
        let words = ["Run from the sunlight Dracula","I get the message I learned my lesson","Desperate times call for desperate measures"]
        player.lines = (0...40).map {Line(time:1.0+Double($0)*2.4,text:words[$0%3])}
        player.lyrics = .ready;player.lyricMode = mode;player.select(.lyrics)
        main.orderFrontRegardless()
        func find(_ v:NSView)->FlightView? {(v as? FlightView) ?? v.subviews.lazy.compactMap(find).first}
        var times = [Double](), path = [Int:[(t:Double,y:Double,s:Double,a:Double)]]()
        let begin = CACurrentMediaTime()
        let probe = Probe { [self] stamp in
            let t = CACurrentMediaTime()-begin
            guard t>2 else {return}
            times.append(stamp)
            if let view = find(main.contentView!) {
                for (k,l) in view.labels {
                    guard let p = l.presentation() else {continue}
                    path[k,default:[]].append((stamp,p.position.y/view.bounds.height,p.transform.m11,Double(p.opacity)))
                }
            }
            guard t>9 else {return}
            let gaps = zip(times.dropFirst(),times).map {$0-$1}.sorted()
            let refresh = gaps[gaps.count/2]
            // A dip is a word that fades while it is being sung in. 
            var dips = 0,overshoots = 0,seen = 0
            for run in path.values where run.count>20 && run.map(\.s).max()!>0.95 {
                seen += 1
                let peak = run.firstIndex {$0.s>0.97} ?? run.count-1
                var top = 0.0,dip = 0.0
                for q in run[0...peak] {top = max(top,q.a);dip = max(dip,top-q.a)}
                if dip>0.12 {dips += 1}
                // Past full size and then back again is an overshoot.
                if let over = run.firstIndex(where:{$0.s>1.01}),run[over...].contains(where:{abs($0.s-1)<0.005}) {overshoots += 1}
            }
            print(mode.rawValue,"refresh",Int((1/refresh).rounded()),"Hz | missed",gaps.filter {$0>refresh*1.6}.count,"of",gaps.count,"| longest",String(format:"%.1f ms",gaps.last!*1000),"| words",seen,"dips",dips,"overshoots",overshoots)
            fflush(stdout);NSApp.terminate(nil)
        }
        let link = main.contentView!.displayLink(target:probe,selector:#selector(Probe.step))
        link.preferredFrameRateRange = CAFrameRateRange(minimum:60,maximum:120,preferred:120)
        link.add(to:.main,forMode:.common);held = [probe,link]
    }
}
