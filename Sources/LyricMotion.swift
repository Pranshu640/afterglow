import SwiftUI

// Core Animation moves the highlight across cached type. The app only
// updates a layer when the line, timing, display scale or layout changes.
private struct Sweep:NSViewRepresentable {
    let line:Line, next:Double, track:Track, offset:Double, scale:CGFloat
    func makeNSView(context:Context)->SweepView {SweepView()}
    func updateNSView(_ v:SweepView,context:Context) {
        v.config = self
        v.needsLayout = true
    }
}
private final class SweepView:NSView {
    var config:Sweep?
    override var isFlipped:Bool {true}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override init(frame:NSRect) {super.init(frame:frame);wantsLayer = true}
    required init?(coder:NSCoder){fatalError()}
    override func viewDidChangeBackingProperties() {super.viewDidChangeBackingProperties();needsLayout = true}
    override func layout() {
        super.layout()
        guard let spec = config, bounds.width>0, bounds.height>0,let root = layer else {return}
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        root.sublayers = nil
        let line = spec.line
        let text = SweepText.styled(line.text,size:32*spec.scale)
        let rows = SweepText.rows(text,width:bounds.width)
        let height = bounds.height/CGFloat(max(1,rows.count))
        let now = spec.track.position()+spec.offset
        let finish = line.sweepEnd(until:spec.next)
        var times = [now]
        for cue in line.cues where cue.time>times.last! && cue.time<=finish {times.append(cue.time)}
        if finish>times.last! {times.append(finish)}
        for (i,row) in rows.enumerated() {
            let value = text.attributedSubstring(from:row)
            let w = min(bounds.width+3,ceil(value.size().width)+2)
            let label = CATextLayer()
            label.contentsScale = window?.backingScaleFactor ?? 2
            label.string = value
            label.alignmentMode = .left
            label.frame = CGRect(x:0,y:CGFloat(i)*height,width:w,height:height+2)
            let mask = CAGradientLayer()
            mask.startPoint = CGPoint(x:0,y:0.5);mask.endPoint = CGPoint(x:1,y:0.5)
            mask.colors = [NSColor.white.cgColor,NSColor.white.withAlphaComponent(0.48).cgColor]
            mask.locations = [0.47,0.53]
            mask.bounds = CGRect(x:0,y:0,width:w*2.5,height:height+2)
            func position(_ time:Double)->Double {
                let key = line.progress(at:time,until:spec.next)*Double(text.length)
                let portion = (key-Double(row.location))/Double(row.length)
                return min(1.1,max(-0.1,portion))*w
            }
            mask.position = CGPoint(x:position(now),y:(height+2)/2)
            label.mask = mask
            root.addSublayer(label)
            if spec.track.playing && spec.track.rate>0 && finish>now {
                let sweep = CAKeyframeAnimation(keyPath:"position.x")
                var marks = times
                // Intersect each timed segment with the boundaries of this row.
                for (a,b) in zip(times,times.dropFirst()) {
                    let x = line.progress(at:a,until:spec.next), y = line.progress(at:b,until:spec.next)
                    for index in [row.location,NSMaxRange(row)] {
                        let q = Double(index)/Double(text.length)
                        if q>x && q<y {marks.append(a+(b-a)*(q-x)/(y-x))}
                    }
                }
                marks.sort()
                sweep.keyTimes = marks.map {NSNumber(value:($0-now)/(finish-now))}
                sweep.values = marks.map(position)
                sweep.duration = (finish-now)/spec.track.rate
                mask.position.x = position(finish)
                mask.add(sweep,forKey:"sing")
            }
        }
    }
}
struct KaraokeLine:View {
    let line:Line
    let next:Double
    let track:Track
    let offset:Double
    let active:Bool
    let hover:Bool
    let scrolling:Bool
    let distance:Int
    let scale:CGFloat
    @Environment(\.accessibilityReduceMotion) var reduced
    var body:some View {
        Group {
            if active && !reduced {
                Text(line.text).hidden().overlay {
                    Sweep(line:line,next:next,track:track,offset:offset,scale:scale)
                        .allowsHitTesting(false).accessibilityLabel(line.text)
                }
            } else {
                Text(line.text).foregroundStyle(.white.opacity(active || hover ? 1 : scrolling ? 0.66 : distance == 1 ? 0.58:0.40))
            }
        }
        .scaleEffect(active || hover || scrolling || reduced ? 1:0.94,anchor:.leading)
        // The line grows on the same curve that scrolls it into place.
        .animation(reduced ? nil:Motion.settle,value:active)
        .animation(.easeOut(duration:0.18*motionScale),value:hover)
    }
}
