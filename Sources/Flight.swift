import SwiftUI

// The same text layer travels all the way from the vanishing point to
// the exit. Its size is fixed, so scaling never reflows or rewraps a word.
struct Flight:NSViewRepresentable {
    let scene:SceneData
    let lens:Bool
    func makeNSView(context:Context)->FlightView {FlightView()}
    func updateNSView(_ view:FlightView,context:Context) {
        view.update(scene,lens:lens)
    }
}

final class FlightView:NSView {
    override var isFlipped:Bool {true}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    private var labels = [Int:CALayer]()
    private var echoes = [CALayer]()
    private var inks = [NSColor]()
    private var reduced = false
    private var prior = -1
    private var geometry = CGSize.zero
    private var wasLens = false
    private var previousText = ""
    private var playing = false
    override init(frame:NSRect) {super.init(frame:frame);wantsLayer = true}
    required init?(coder:NSCoder){fatalError()}
    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        for label in labels.values {label.contentsScale = window?.backingScaleFactor ?? 2}
    }
    func update(_ d:SceneData,lens:Bool) {
        guard d.w>0,d.h>0,d.unit>0 else {return}
        let size = CGSize(width:d.w,height:d.h)
        let resized = geometry != size || lens != wasLens || inks != d.inks || d.reduced != reduced
        inks = d.inks;reduced = d.reduced
        let moving = d.speed>0 && !d.reduced
        let advance = !resized && prior>=0 && d.i == prior+1 && moving && playing
        guard resized || prior != d.i || previousText != d.current.text || playing != moving else {return}
        geometry = size;wasLens = lens;prior = d.i;previousText = d.current.text;playing = moving
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        for sample in echoes {sample.removeFromSuperlayer()}
        echoes.removeAll(keepingCapacity:true)
        let range = d.score.visible(d.i,lens ? 2:1,lens ? 2:3)
        for k in Array(labels.keys) where !range.contains(k) || resized {
            labels.removeValue(forKey:k)?.removeFromSuperlayer()
        }
        let span = d.i+1<d.score.words.count ? d.score.words[d.i+1].start-d.current.start:0.45
        let duration = max(0.09,min(0.32,span*0.86))/max(slowest,d.speed)
        for k in range {
            let step = k-d.i
            let label:CALayer
            if let old = labels[k] {
                label = old
            } else {
                guard let shape = LensType(d,at:k,lens:lens,scale:window?.backingScaleFactor ?? 2) else {continue}
                label = CALayer()
                label.contents = shape.image
                label.bounds = CGRect(origin:.zero,size:shape.size)
                label.minificationFilter = .trilinear
                layer?.addSublayer(label);labels[k] = label
            }
            let destination:CGPoint, alpha:Float
            var transform = CATransform3DIdentity
            if lens {
                let scale:CGFloat = step == 0 ? 1:0.43
                destination = CGPoint(x:d.w/2,y:d.h/2+CGFloat(step)*d.h*0.312)
                alpha = abs(step)>1 ? 0:step == 0 ? 1:step > 0 ? 0.78:0.55
                let squeeze:CGFloat = step == 0 || d.reduced ? scale:0.32
                let tilt:CGFloat = d.reduced ? 0:0.058*CGFloat(step)
                transform = CATransform3DMakeAffineTransform(CGAffineTransform(a:scale,b:0,c:tilt,d:squeeze,tx:0,ty:0))
            } else {
                let z:CGFloat = [1.72,1,0.50,0.27,0.15][step+1]
                let y:CGFloat = [1.19,0.655,0.417,0.279,0.192][step+1]
                let x:CGFloat = [0.0,-0.107,0.092,-0.047,0.105,0.01][k%6]
                destination = CGPoint(x:d.w*(0.5+x*z),y:d.h*y)
                alpha = [0,1,0.78,0.54,0.32][step+1]
                transform = CATransform3DRotate(transform,d.reduced ? 0:x*0.63,0,0,1)
                transform = CATransform3DScale(transform,z,z,1)
            }
            let state = label.presentation() ?? label
            let from = state.position,old = state.transform,opacity = state.opacity
            label.removeAllAnimations()
            label.position = destination;label.transform = transform;label.opacity = alpha
            label.zPosition = CGFloat(4-step)
            guard advance else {continue}
            let fresh = k == d.i+(lens ? 2:3)
            let move = CABasicAnimation(keyPath:"position")
            move.fromValue = NSValue(point:fresh ? CGPoint(x:d.w*0.5,y:d.h*(lens ? 1.12:0.15)):from)
            move.toValue = NSValue(point:destination)
            move.duration = duration
            move.timingFunction = CAMediaTimingFunction(controlPoints:0.20,0.72,0.24,1)
            label.add(move,forKey:"flight")
            let roll = CAKeyframeAnimation(keyPath:"transform")
            let origin = fresh ? CATransform3DScale(transform,0.7,0.7,1):old
            let bounce:CGFloat = step == 0 ? (lens ? 1.05:1.07):1
            roll.values = [NSValue(caTransform3D:origin),NSValue(caTransform3D:CATransform3DScale(transform,bounce,bounce,1)),NSValue(caTransform3D:transform)]
            roll.keyTimes = [0,0.57,1]
            roll.timingFunctions = [CAMediaTimingFunction(name:.easeOut),CAMediaTimingFunction(name:.easeInEaseOut)]
            roll.duration = duration
            label.add(roll,forKey:"roll")
            let fade = CAKeyframeAnimation(keyPath:"opacity")
            let start:Float = fresh ? 0:opacity
            let blur = !fresh && (-1...1).contains(step) && duration > 0.065
            fade.values = [start,blur ? min(0.39,max(start,alpha)*0.48):alpha,alpha,alpha]
            fade.keyTimes = [0,0.17,0.62,1]
            fade.duration = duration
            label.add(fade,forKey:"fade")
            guard blur else {continue}
            // Temporal sampling follows the word's curved scale and position
            // together. All taps share the sharp glyph texture. The exposure
            // is gated so the word has a clear, unblurred hold.
            let exposure = min(0.036/max(slowest,d.speed),duration*0.17)
            for tap in 1...10 {
                let sample = CALayer()
                sample.bounds = label.bounds;sample.contents = label.contents
                sample.position = destination;sample.transform = transform
                sample.opacity = 0;sample.zPosition = label.zPosition-0.1
                let amount = Double(tap)/10
                let light = CAKeyframeAnimation(keyPath:"opacity")
                let strength = (1-amount*0.72)*0.15*Double(max(start,alpha))
                light.values = [0,strength,strength*0.52,0]
                light.keyTimes = [0,0.12,0.30,0.55];light.duration = duration
                let trail = CAAnimationGroup()
                trail.animations = [move,roll,light]
                trail.duration = duration;trail.beginTime = CACurrentMediaTime()+exposure*amount
                layer?.addSublayer(sample)
                sample.add(trail,forKey:"exposure")
                echoes.append(sample)
            }
        }
    }
}
