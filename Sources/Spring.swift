import QuartzCore

// A spring without bounce. Its place and speed are known at any moment, so a
// move that is interrupted halfway carries on at the same speed.
struct Spring {
    var from = 0.0, speed = 0.0, to = 0.0, start = 0.0, rate = 20.0
    init(_ value:Double) {from = value;to = value}
    func at(_ time:Double)->(value:Double,speed:Double) {
        let t = max(0,time-start)
        let a = from-to, b = speed+rate*a, fall = exp(-rate*t)
        return (to+(a+b*t)*fall,(b-rate*(a+b*t))*fall)
    }
    mutating func go(_ goal:Double,rate:Double,at time:Double,delay:Double = 0) {
        // Waiting words keep still first. Moving ones never wait.
        let now = at(time), still = abs(now.speed)<0.001
        from = now.value;speed = still ? 0:now.speed;to = goal;self.rate = rate
        start = time+(still ? delay:0)
    }
    func ends(_ size:Double)->Double {
        let gap = max(abs(from-to),abs(speed)/rate)
        return gap<size ? start:start+(log(gap/size)+2.4)/rate
    }
}

// How a word sits on the stage.
struct Pose {
    var x = 0.0, y = 0.0, wide = 1.0, tall = 1.0, lean = 0.0, turn = 0.0
    var alpha = 1.0, focus = 1.0, z = 0.0
    var transform:CATransform3D {
        let c = cos(turn),s = sin(turn)
        return CATransform3DMakeAffineTransform(CGAffineTransform(a:wide*c,b:wide*s,c:lean*c-tall*s,d:lean*s+tall*c,tx:0,ty:0))
    }
}

// One word: a sharp picture over a soft one, moved by springs. Core Animation
// plays the whole move, so a busy app can't make it stutter.
final class Actor {
    let layer = CALayer(), sharp = CALayer(), soft = CALayer()
    private var springs = [Spring](), goal = Pose()
    init(_ art:WordArt,_ pose:Pose) {
        layer.bounds = CGRect(origin:.zero,size:art.size)
        let middle = CGPoint(x:art.size.width/2,y:art.size.height/2)
        soft.position = middle;sharp.position = middle
        sharp.bounds = layer.bounds;soft.bounds = CGRect(origin:.zero,size:art.softSize)
        sharp.minificationFilter = .trilinear
        wear(art)
        layer.addSublayer(soft);layer.addSublayer(sharp)
        set(pose)
    }
    func wear(_ art:WordArt) {sharp.contents = art.image;soft.contents = art.soft}
    private static func list(_ p:Pose)->[Double] {[p.x,p.y,p.wide,p.tall,p.lean,p.turn,p.alpha,p.focus]}
    private static func pose(_ v:[Double],_ z:Double)->Pose {Pose(x:v[0],y:v[1],wide:v[2],tall:v[3],lean:v[4],turn:v[5],alpha:v[6],focus:v[7],z:z)}
    private func rest(_ p:Pose) {
        layer.position = CGPoint(x:p.x,y:p.y);layer.transform = p.transform;layer.opacity = Float(p.alpha);layer.zPosition = p.z
        sharp.opacity = Float(Self.crisp(p.focus));soft.opacity = Float(Self.haze(p.focus))
    }
    // The soft picture leads and the sharp one takes over, like a lens finding focus.
    private static func crisp(_ f:Double)->Double {let t = min(1,max(0,(f-0.25)/0.7));return t*t*(3-2*t)}
    private static func haze(_ f:Double)->Double {let t = min(1,max(0,(f-0.55)/0.45));return 1-t*t}
    func set(_ p:Pose) {
        goal = p;springs = Self.list(p).map(Spring.init)
        layer.removeAllAnimations();sharp.removeAllAnimations();soft.removeAllAnimations()
        rest(p)
    }
    var pose:Pose {let now = CACurrentMediaTime();return Self.pose(springs.map {$0.at(now).value},goal.z)}
    func go(_ p:Pose,rate:Double,at now:Double,delay:Double = 0) {
        let next = Self.list(p)
        guard next != springs.map(\.to) || p.z != goal.z else {return}
        goal = p
        // Light answers first, then the move, then the shape.
        let pace = [1,1,0.92,0.92,0.92,0.92,1.35,1.1]
        for i in springs.indices {springs[i].go(next[i],rate:rate*pace[i],at:now,delay:delay)}
        let size = [0.05,0.05,0.0005,0.0005,0.0005,0.0002,0.004,0.004]
        let end = zip(springs,size).map {$0.ends($1)}.max()!, length = max(0.05,end-now)
        let count = min(120,max(2,Int(length*60)))
        let poses = (0...count).map { n in
            Self.pose(springs.map {$0.at(now+length*Double(n)/Double(count)).value},p.z)
        }
        rest(p)
        func play(_ target:CALayer,_ key:String,_ values:[Any]) {
            let a = CAKeyframeAnimation(keyPath:key)
            a.values = values;a.duration = length;a.calculationMode = .linear
            a.beginTime = now;a.fillMode = .backwards
            a.preferredFrameRateRange = Motion.fast
            target.add(a,forKey:key)
        }
        play(layer,"position",poses.map {NSValue(point:CGPoint(x:$0.x,y:$0.y))})
        play(layer,"transform",poses.map {NSValue(caTransform3D:$0.transform)})
        play(layer,"opacity",poses.map(\.alpha))
        play(sharp,"opacity",poses.map {Self.crisp($0.focus)})
        play(soft,"opacity",poses.map {Self.haze($0.focus)})
        rests = now+length
    }
    private(set) var rests = 0.0
}
