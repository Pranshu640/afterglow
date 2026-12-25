import QuartzCore
import SwiftUI

// One set of curves for everything that moves with the lyrics. Nothing
// overshoots, and nothing changes speed twice in one move.
enum Motion {
    // Words set off this long before they are sung, so they land on the beat.
    static let lead = 0.07
    // From rest: a quick start and a long, soft landing.
    static let travel = CAMediaTimingFunction(controlPoints:0.32,0,0.08,1)
    // Already moving when the next word comes: no pause at the start.
    static let carry = CAMediaTimingFunction(controlPoints:0.12,0.6,0.12,1)
    // Out past the camera: slow, then gone.
    static let leave = CAMediaTimingFunction(controlPoints:0.55,0,0.9,0.45)
    static let settle = Animation.timingCurve(0.22,0.8,0.12,1,duration:0.42*motionScale)

    static func time(_ span:Double,_ speed:Double)->Double {min(0.34,max(0.12,span*0.82))/max(slowest,speed)}
    static func add(_ layer:CALayer,_ key:String,from:Any?,to:Any?,_ duration:Double,_ curve:CAMediaTimingFunction,delay:Double = 0) {
        let a = CABasicAnimation(keyPath:key)
        a.fromValue = from;a.toValue = to;a.duration = duration;a.timingFunction = curve
        // Ask for every refresh a ProMotion display has.
        a.preferredFrameRateRange = CAFrameRateRange(minimum:60,maximum:120,preferred:120)
        if delay>0 {a.beginTime = CACurrentMediaTime()+delay;a.fillMode = .backwards}
        layer.add(a,forKey:key)
    }
}
