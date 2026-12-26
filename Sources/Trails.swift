import SwiftUI

// Three passes of tapered streaks. Geometry only changes as the window resizes.
struct Trails:NSViewRepresentable {
    let speed:Double
    func makeNSView(context:Context)->TrailView {TrailView()}
    func updateNSView(_ v:TrailView,context:Context) {
        CATransaction.begin();CATransaction.setDisableActions(true)
        v.layer?.speed = Float(speed)
        CATransaction.commit()
    }
}
final class TrailView:NSView {
    private var last = CGSize.zero
    override init(frame:NSRect) {super.init(frame:frame);wantsLayer = true}
    required init?(coder:NSCoder) {fatalError()}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override func layout() {
        super.layout()
        let size = bounds.size
        guard size != last,size.width > 0,size.height > 0 else {return}
        last = size
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        layer?.sublayers = nil
        for pass in 0..<3 {
            let streaks = CAShapeLayer()
            let path = CGMutablePath()
            for j in 0..<27 {
                let n = Double(pass*27+j)
                let angle = n*2.39996
                let r = 0.27+abs(sin(n*n*27.13))*0.62
                let x = cos(angle)*size.width*0.66, y = sin(angle)*size.height*0.66
                let l = 0.012+r*r*0.09
                let cx = size.width/2,cy = size.height/2
                path.move(to:CGPoint(x:cx+x*r,y:cy+y*r))
                path.addLine(to:CGPoint(x:cx+x*(r+l)-sin(angle)*0.95,y:cy+y*(r+l)+cos(angle)*0.95))
                path.addLine(to:CGPoint(x:cx+x*(r+l)+sin(angle)*0.95,y:cy+y*(r+l)-cos(angle)*0.95))
                path.closeSubpath()
            }
            streaks.path = path;streaks.fillColor = NSColor.white.cgColor
            streaks.frame = bounds;streaks.opacity = 0.26
            layer?.addSublayer(streaks)
            let travel = CABasicAnimation(keyPath:"transform.scale")
            travel.fromValue = 0.55;travel.toValue = 1.54
            travel.timingFunction = CAMediaTimingFunction(name:.easeIn)
            let glow = CAKeyframeAnimation(keyPath:"opacity")
            glow.values = [0,0.14,0.59,0];glow.keyTimes = [0,0.24,0.72,1]
            let fly = CAAnimationGroup()
            travel.duration = 1.35;glow.duration = 1.35
            fly.animations = [travel,glow];fly.duration = 1.35
            fly.repeatCount = .infinity;fly.preferredFrameRateRange = CAFrameRateRange(minimum:30,maximum:60,preferred:60);fly.timeOffset = Double(pass)*0.45
            streaks.add(fly,forKey:"zoom")
        }
    }
}
