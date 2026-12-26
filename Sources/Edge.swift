import SwiftUI
import Combine

// Four narrow composited strips instead of a rotating, window-sized
// conic gradient. Only the render server interpolates the lighting.
struct Halo:View {
    @ObservedObject var mood:Mood
    let playing:Bool
    var small = false
    var body:some View {
        EdgeHost(rhythm:mood.rhythm,mood:mood,playing:playing,small:small)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}
private struct EdgeHost:NSViewRepresentable {
    @ObservedObject var rhythm:Rhythm

    @ObservedObject var mood:Mood
    let playing:Bool
    var small = false
    @Environment(\.accessibilityReduceMotion) var reduced
    func makeNSView(context:Context)->EdgeView {
        let view = EdgeView()
        view.observer = rhythm.pulses.sink { [weak view] level in view?.level(level) }
        return view
    }
    func updateNSView(_ v:EdgeView,context:Context) {
        v.set(mood.tones,mood.intensity,mood.thickness*(small ? 0.5:1),playing && mood.motion && !reduced,tempo:rhythm.bpm,waves:!small && mood.showWaves ? mood.waves:0)
    }
}
final class EdgeView:NSView {
    var observer:AnyCancellable?
    private var tempo = 0.0, waveSize = 0.0
    private let ribbons = CALayer()
    private var bars = [CALayer]()
    private var drawn = CGSize.zero
    func level(_ amplitude:Double) {
        guard moving,!bars.isEmpty else {return}
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.1)
        for side in bars {side.setAffineTransform(CGAffineTransform(scaleX:0.24+amplitude*1.1,y:1))}
        CATransaction.commit()
    }
    private let strips = (0..<4).map{_ in CAGradientLayer()}
    private var shade: [[CGColor]] = []
    private var thick:CGFloat = 0
    private var intensity:Double = 0
    private var moving = false
    override var isOpaque:Bool {false}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override init(frame:NSRect) {
        super.init(frame:frame)
        wantsLayer = true
        for i in strips.indices {
            let strip = strips[i]
            let falloff = CAGradientLayer()
            let horizontal = i < 2
            strip.startPoint = horizontal ? CGPoint(x:0,y:0.5):CGPoint(x:0.5,y:0)
            strip.endPoint = horizontal ? CGPoint(x:1,y:0.5):CGPoint(x:0.5,y:1)
            falloff.startPoint = horizontal ? CGPoint(x:0.5,y:i==0 ? 0:1):CGPoint(x:i==2 ? 0:1,y:0.5)
            falloff.endPoint = CGPoint(x:1-falloff.startPoint.x,y:1-falloff.startPoint.y)
            falloff.colors = [1.0,0.95,0.36,0.11,0.035,0].map{NSColor.white.withAlphaComponent($0).cgColor}
            falloff.locations = [0,0.069,0.105,0.34,0.68,1]
            strip.mask = falloff
            layer?.addSublayer(strip)
        }
        layer?.masksToBounds = true
        layer?.addSublayer(ribbons)
    }
    required init?(coder:NSCoder){fatalError()}
    func set(_ tones:Tones,_ strength:Double,_ width:CGFloat,_ enabled:Bool,tempo:Double,waves:Double) {
        let colors = tones.edges.map{$0.map{$0.cgColor}}
        guard tempo != self.tempo || waves != waveSize || colors != shade || width != thick || strength != intensity || enabled != moving else {return}
        self.tempo = max(30/motionScale,tempo);waveSize = waves;drawn = .zero
        let changed = !shade.isEmpty && colors != shade
        thick = width;intensity = strength;moving = enabled;shade = colors
        CATransaction.begin();CATransaction.setDisableActions(true)
        layer?.opacity = Float(strength)
        for (index,strip) in strips.enumerated() {
            let before = strip.presentation()?.colors ?? strip.colors
            strip.removeAllAnimations()
            strip.colors = colors[index]
            strip.opacity = 0.86
            if changed && enabled,let before {
                let fade = CABasicAnimation(keyPath:"colors")
                fade.fromValue = before;fade.toValue = colors[index]
                fade.duration = 0.35;strip.add(fade,forKey:"cover")
            }
        }
        CATransaction.commit();needsLayout = true
    }
    override func layout() {
        super.layout()
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        guard drawn != bounds.size,bounds.width > 1,bounds.height > 1,shade.count == 4 else {return}
        drawn = bounds.size
        let h = max(12,thick*9)
        for (i,strip) in strips.enumerated() {
            strip.frame = i<2 ? CGRect(x:0,y:i == 0 ? 0:bounds.height-h,width:bounds.width,height:h) :
                CGRect(x:i == 2 ? 0:bounds.width-h,y:0,width:h,height:bounds.height)
            strip.mask?.frame = strip.bounds
        }
        ribbons.frame = bounds;ribbons.sublayers = nil;bars = []
        guard intensity>0 else {return}
        if moving {sweep()}
        if waveSize > 0 {wavelets()}
    }
    // Each edge clips one segment of the same moving line. Its head
    // crosses a corner just as the next edge picks up the trail.
    private func sweep() {
        let w = bounds.width,h = bounds.height,loop = 2*(w+h)
        let t = max(1.0,thick*0.62), tail = min(w,h)*0.42
        let duration = 12*60/tempo
        var distance:CGFloat = 0
        let origin = CACurrentMediaTime()
        for i in 0..<4 {
            let length = i%2 == 0 ? w:h
            let strip = CALayer()
            strip.anchorPoint = .zero;strip.bounds = CGRect(x:0,y:0,width:length,height:t)
            strip.position = [CGPoint.zero,CGPoint(x:w,y:0),CGPoint(x:w,y:h),CGPoint(x:0,y:h)][i]
            strip.setAffineTransform(CGAffineTransform(rotationAngle:CGFloat(i) * .pi/2))
            strip.masksToBounds = true;ribbons.addSublayer(strip)
            for j in 0...1 {
                let run = CAGradientLayer()
                run.startPoint = CGPoint(x:0,y:0.5);run.endPoint = CGPoint(x:1,y:0.5)
                let edge = shade[[0,3,1,2][i]]
                let tone = edge[3]
                let ink = NSColor(cgColor:tone) ?? .gray
                let glint = ink.blended(withFraction:0.34,of:.white)?.cgColor ?? tone
                run.colors = [tone.copy(alpha:0)!,tone,glint,tone.copy(alpha:0)!]
                run.locations = [0,0.69,0.89,1]
                run.frame = CGRect(x:-tail,y:0,width:tail,height:t)
                strip.addSublayer(run)
                let slide = CAKeyframeAnimation(keyPath:"position.x")
                slide.values = [-tail/2,length+tail/2,length+tail/2]
                slide.keyTimes = [0,NSNumber(value:Double((length+tail)/loop)),1]
                slide.duration = duration;slide.repeatCount = .infinity
                slide.preferredFrameRateRange = CAFrameRateRange(minimum:30,maximum:60,preferred:60)
                slide.beginTime = origin-duration*(1-Double(distance/loop)+Double(j)*0.5)
                run.add(slide,forKey:"travel")
            }
            distance += length
        }
    }
    private func wavelets() {
        let n = 39
        let step = min(11,bounds.height*0.52/CGFloat(n))
        let span = min(142,bounds.width*0.13)*waveSize
        for side in 0...1 {
            let row = CALayer()
            row.anchorPoint = CGPoint(x:CGFloat(side),y:0.5)
            row.position = CGPoint(x:CGFloat(side)*bounds.width,y:bounds.midY)
            row.bounds = CGRect(x:0,y:0,width:span,height:step*CGFloat(n))
            ribbons.addSublayer(row);bars.append(row)
            for i in 0..<n {
                let pct = CGFloat(i)/CGFloat(n-1)
                let envelope = pow(sin(.pi*pct),1.35)
                let width = max(1,4+span*envelope*(0.36+0.64*abs(sin(23*pct+0.7))))
                let bar = CALayer()
                bar.anchorPoint = CGPoint(x:CGFloat(side),y:0.5)
                bar.position = CGPoint(x:CGFloat(side)*span,y:step*(CGFloat(i)+0.5))
                bar.bounds = CGRect(x:0,y:0,width:width,height:step*0.40)
                bar.cornerRadius = step*0.20
                let edge = shade[2+side]
                let pick = (1.5+3*pct)
                let low = Int(pick)
                let a = NSColor(cgColor:edge[low]) ?? .gray
                let b = NSColor(cgColor:edge[low+1]) ?? a
                bar.backgroundColor = (a.blended(withFraction:pick-CGFloat(low),of:b) ?? a).withAlphaComponent(0.82).cgColor
                row.addSublayer(bar)
                if moving {
                    let a = CAKeyframeAnimation(keyPath:"transform.scale.x")
                    a.values = [0.27,1,0.51,0.74,0.27]
                    a.keyTimes = [0,0.14,0.47,0.63,1]
                    a.calculationMode = .cubic
                    a.duration = 120/tempo
                    a.timeOffset = a.duration*abs(pct-0.5)*1.72
                    a.repeatCount = .infinity;a.preferredFrameRateRange = Motion.slow
                    bar.add(a,forKey:"pulse")
                }
            }
        }
    }
}
