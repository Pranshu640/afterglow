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
final class SweepView:NSView {
    fileprivate var config:Sweep?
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
        let marks = times.map {line.progress(at:$0,until:spec.next)*Double(text.length)}
        // When the highlight reaches a letter.
        func moment(_ letter:Double)->Double {
            guard let i = marks.lastIndex(where:{$0<=letter+0.001}) else {return now}
            guard i+1<times.count else {return finish}
            return times[i]+(times[i+1]-times[i])*max(0,letter-marks[i])/max(0.0001,marks[i+1]-marks[i])
        }
        let live = spec.track.playing && spec.track.rate>0 && finish>now
        let clock = CACurrentMediaTime(),rate = max(slowest,spec.track.rate),em = 32*spec.scale
        for (i,row) in rows.enumerated() {
            let set = CTLineCreateWithAttributedString(text.attributedSubstring(from:row))
            for part in Self.parts(text.string as NSString,row) {
                let value = text.attributedSubstring(from:part)
                let x = CTLineGetOffsetForStringIndex(set,part.location-row.location,nil)
                let w = ceil(value.size().width)+2,tall = height+2
                let label = CATextLayer()
                label.contentsScale = window?.backingScaleFactor ?? 2
                label.string = value;label.alignmentMode = .left
                label.anchorPoint = .zero;label.bounds = CGRect(x:0,y:0,width:w,height:tall)
                let home = CGPoint(x:x,y:CGFloat(i)*height)
                label.position = home
                root.addSublayer(label)
                let a = moment(Double(part.location)),b = max(a+0.06,moment(Double(NSMaxRange(part))))
                let done = min(1,max(0,(marks[0]-Double(part.location))/Double(part.length)))
                let begun = done>0,over = done>=1
                // The light has a soft edge about half a letter wide.
                let soft = em*0.55,mask = CAGradientLayer(),span = w+soft
                mask.startPoint = CGPoint(x:0,y:0.5);mask.endPoint = CGPoint(x:1,y:0.5)
                mask.colors = [NSColor.white.cgColor,NSColor.white.withAlphaComponent(0.42).cgColor]
                mask.bounds = CGRect(x:0,y:0,width:span*2+soft,height:tall)
                mask.locations = [NSNumber(value:Double(span/(span*2+soft))),NSNumber(value:Double((span+soft)/(span*2+soft)))]
                let far = -soft/2,near = w+soft/2
                func at(_ p:Double)->CGFloat {far+(near-far)*min(1,max(0,p))}
                mask.position = CGPoint(x:at(done),y:tall/2)
                label.mask = mask
                let low = CGPoint(x:home.x,y:home.y+em*0.05)
                guard live else {if !begun {label.position = low};continue}
                func play(_ layer:CALayer,_ key:String,_ from:Any,_ to:Any,_ start:Double,_ length:Double,_ curve:CAMediaTimingFunction) {
                    let move = CABasicAnimation(keyPath:key)
                    move.fromValue = from;move.toValue = to;move.duration = max(0.01,length/rate);move.timingFunction = curve
                    move.beginTime = clock+(start-now)/rate;move.fillMode = .backwards
                    move.preferredFrameRateRange = Motion.fast
                    layer.add(move,forKey:key)
                }
                if !over {
                    mask.position.x = near
                    play(mask,"position.x",at(done),near,a,b-a,CAMediaTimingFunction(name:.linear))
                }
                // Each word lifts onto its line as it is sung.
                if !begun {play(label,"position",NSValue(point:low),NSValue(point:home),a-0.06,min(0.6,max(0.34,b-a)),Motion.carry)}
            }
        }
    }
    private static func parts(_ s:NSString,_ row:NSRange)->[NSRange] {
        var out = [NSRange](),start = row.location
        let end = NSMaxRange(row)
        while start<end {
            let space = s.rangeOfCharacter(from:.whitespaces,range:NSRange(location:start,length:end-start))
            let stop = space.location == NSNotFound ? end:space.location
            if stop>start {out.append(NSRange(location:start,length:stop-start))}
            start = stop+(space.location == NSNotFound ? 0:max(1,space.length))
        }
        return out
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
