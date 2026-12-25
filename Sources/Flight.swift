import SwiftUI

// Rush, Fisheye, Poster and Video share one stage. Each word keeps a single
// layer from the moment it appears until it leaves, and Core Animation moves it.
struct Flight:NSViewRepresentable {
    let scene:SceneData
    let mode:LyricMode
    func makeNSView(context:Context)->FlightView {FlightView()}
    func updateNSView(_ view:FlightView,context:Context) {view.update(scene,mode)}
}
private struct Pose {
    var x:CGFloat, y:CGFloat
    var transform = CATransform3DIdentity
    var alpha:Float = 1, z:CGFloat = 0
}
final class FlightView:NSView {
    override var isFlipped:Bool {true}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    var labels = [Int:CALayer]()
    private var leaving = Set<CALayer>()
    private var inks = [NSColor]()
    private var prior = -1, text = "", geometry = CGSize.zero, mode = LyricMode.rush
    private var reduced = false, playing = false, density:CGFloat = 0
    override init(frame:NSRect) {super.init(frame:frame);wantsLayer = true}
    required init?(coder:NSCoder){fatalError()}

    private func spec(_ d:SceneData,_ k:Int,hot:Bool)->WordSpec {
        let cue = d.score.words[k],scale = density,h = min(d.h,d.w*0.62)
        switch mode {
        case .lens:
            return WordSpec(text:cue.text,size:h*0.29,maxWidth:d.w*0.74,color:d.inks[0],scale:scale,bulge:!d.reduced)
        case .poster:
            let odd = cue.ordinal%2 == 1
            return WordSpec(text:cue.text.uppercased(),size:h*0.205,maxWidth:d.w*0.72,color:hot ? d.inks[odd ? 1:0]:.white,scale:scale,italic:odd,serif:odd)
        case .video:
            return WordSpec(text:cue.text.uppercased(),size:h*0.19,maxWidth:d.w*0.78,color:hot ? d.inks[0]:.white,scale:scale,shadow:true)
        default:
            // Held words lean forward. Everything else stays upright.
            let held = cue.end-cue.start >= 0.55
            return WordSpec(text:cue.text,size:h*0.235,maxWidth:d.w*0.66,color:d.inks[0],scale:scale,italic:held,smear:!d.reduced)
        }
    }
    // Poster and Video lay out the whole group first. A new word never moves the others.
    private func group(_ d:SceneData)->(first:Int,count:Int,rows:Int) {
        let rows = mode == .poster ? 4:3,cue = d.current
        let first = d.i-cue.ordinal%rows
        return (first,min(rows,d.score.ranges[cue.line].upperBound-first),rows)
    }
    private func visible(_ d:SceneData)->Range<Int> {
        switch mode {
        case .lens:return d.score.visible(d.i,1,1)
        case .poster,.video:return group(d).first..<d.i+1
        default:return d.score.visible(d.i,0,3)
        }
    }
    private func pose(_ d:SceneData,_ k:Int)->Pose {
        let step = k-d.i,h = min(d.h,d.w*0.62)
        switch mode {
        case .lens:
            // Neighbors tuck in close and lie back, as if on a drum.
            let s = CGFloat(step),far = abs(step)>1
            let t = step == 0 ? CATransform3DIdentity:CATransform3DMakeAffineTransform(CGAffineTransform(a:0.48,b:0,c:d.reduced ? 0:s*0.10,d:d.reduced ? 0.48:0.36,tx:0,ty:0))
            return Pose(x:d.w/2,y:d.h/2+h*(far ? s*0.142:s*0.212),transform:far ? CATransform3DScale(t,0.7,0.3,1):t,alpha:far ? 0:step == 0 ? 1:0.72,z:step == 0 ? 2:1)
        case .poster:
            let g = group(d),slot = k-g.first,row = CGFloat(slot)-CGFloat(g.count-1)/2
            let lean = d.reduced ? 0:[-0.045,0.03,-0.03,0.04][slot%4]
            return Pose(x:d.w*[0.46,0.55,0.45,0.53][slot%4],y:d.h/2+row*h*0.212,transform:CATransform3DMakeRotation(lean,0,0,1),alpha:step == 0 ? 1:0.62)
        case .video:
            let g = group(d),row = CGFloat(k-g.first)-CGFloat(g.count-1)/2
            return Pose(x:d.w/2,y:d.h/2+row*h*0.185)
        default:
            let i = min(4,max(0,step+1))
            let z:CGFloat = [1.95,1,0.47,0.25,0.14][i]
            let y:CGFloat = [1.26,0.63,0.405,0.285,0.215][i]
            let x:CGFloat = [-0.03,0.055,-0.06,0.035,-0.045,0.06][k%6]
            return Pose(x:d.w*(0.5+x*z),y:d.h*y,transform:CATransform3DMakeScale(z,z,1),alpha:[0,1,0.80,0.52,0.28][i],z:CGFloat(4-i))
        }
    }
    private func clear() {
        for l in labels.values {l.removeFromSuperlayer()}
        for l in leaving {l.removeFromSuperlayer()}
        labels.removeAll();leaving.removeAll()
    }
    override func viewDidChangeBackingProperties() {super.viewDidChangeBackingProperties();prior = -1;geometry = .zero}

    func update(_ d:SceneData,_ mode:LyricMode) {
        guard d.w>0,d.h>0,d.unit>0 else {return}
        let size = CGSize(width:d.w,height:d.h),scale = window?.backingScaleFactor ?? 2
        let rebuilt = geometry != size || mode != self.mode || inks != d.inks || d.reduced != reduced || scale != density
        let moving = d.speed>0 && !d.reduced
        guard rebuilt || prior != d.i || text != d.current.text || playing != moving else {return}
        let animate = !rebuilt && moving && playing && prior>=0 && (1...2).contains(d.i-prior)
        let same = !rebuilt && prior == d.i && text == d.current.text
        geometry = size;self.mode = mode;inks = d.inks;reduced = d.reduced;density = scale
        prior = d.i;text = d.current.text;playing = moving
        // Pausing or resuming on the same word changes nothing on screen.
        guard !same else {return}
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        if !animate {clear()}
        let range = visible(d)
        let span = d.i+1<d.score.words.count ? d.score.words[d.i+1].start-d.current.start:0.5
        let time = Motion.time(span,d.speed)
        for (k,label) in labels where !range.contains(k) {
            labels[k] = nil
            exit(label,k,d,time)
        }
        for k in range {
            let hot = k == d.i,word = spec(d,k,hot:hot),goal = pose(d,k)
            let label:CALayer,fresh = labels[k] == nil
            if let old = labels[k] {label = old}
            else {
                guard let art = WordArt.get(word) else {continue}
                label = CALayer()
                label.contents = art.image
                label.bounds = CGRect(origin:.zero,size:art.size)
                label.minificationFilter = .trilinear
                layer?.addSublayer(label);labels[k] = label
            }
            // Poster and Video change ink once a word has been sung.
            if !fresh,mode == .poster || mode == .video,!hot,let art = WordArt.get(word),label.contents as! CGImage? !== art.image {
                if animate {Motion.add(label,"contents",from:label.contents,to:art.image,time*0.7,Motion.carry)}
                label.contents = art.image
            }
            let busy = label.animation(forKey:"position") != nil
            let now = label.presentation() ?? label
            var from = Pose(x:now.position.x,y:now.position.y,transform:now.transform,alpha:now.opacity)
            if fresh {from = entrance(goal,d)}
            label.position = CGPoint(x:goal.x,y:goal.y);label.transform = goal.transform;label.opacity = goal.alpha;label.zPosition = goal.z
            guard animate else {continue}
            let curve = busy || (fresh && hot) ? Motion.carry:Motion.travel
            // A new group waits a moment for the last one to clear.
            let wait = fresh && hot && k == range.lowerBound && (mode == .poster || mode == .video) ? min(0.07,time*0.3):0
            if from.x != goal.x || from.y != goal.y {
                Motion.add(label,"position",from:NSValue(point:CGPoint(x:from.x,y:from.y)),to:NSValue(point:label.position),time,curve,delay:wait)
            }
            if !CATransform3DEqualToTransform(from.transform,goal.transform) {
                Motion.add(label,"transform",from:NSValue(caTransform3D:from.transform),to:NSValue(caTransform3D:goal.transform),time,curve,delay:wait)
            }
            if from.alpha != goal.alpha {Motion.add(label,"opacity",from:from.alpha,to:goal.alpha,time*0.6,Motion.carry,delay:wait)}
        }
        let ahead = d.i..<min(d.i+9,d.score.words.count)
        WordArt.warm(ahead.map {spec(d,$0,hot:true)}+(mode == .poster || mode == .video ? ahead.map {spec(d,$0,hot:false)}:[]))
    }
    private func entrance(_ goal:Pose,_ d:SceneData)->Pose {
        var p = goal
        p.alpha = 0
        switch mode {
        case .lens:p.y += d.h*0.05
        case .rush:p.y -= d.h*0.03;p.transform = CATransform3DScale(goal.transform,0.6,0.6,1)
        default:p.transform = CATransform3DScale(goal.transform,0.86,0.86,1)
        }
        return p
    }
    private func exit(_ label:CALayer,_ k:Int,_ d:SceneData,_ time:Double) {
        let now = label.presentation() ?? label
        let start = Pose(x:now.position.x,y:now.position.y,transform:now.transform,alpha:now.opacity)
        var goal = start
        goal.alpha = 0
        var length = time,curve = Motion.travel
        switch mode {
        case .lens:goal = pose(d,k)
        case .rush:goal = pose(d,k);goal.alpha = 1;length = min(0.17/max(slowest,d.speed),time*0.72);curve = Motion.leave
        default:goal.transform = CATransform3DScale(start.transform,1.05,1.05,1);length = min(0.11/max(slowest,d.speed),time*0.5);curve = Motion.leave
        }
        leaving.insert(label)
        label.zPosition = mode == .rush ? 5:0
        CATransaction.begin();CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self] in label.removeFromSuperlayer();self?.leaving.remove(label) }
        label.position = CGPoint(x:goal.x,y:goal.y);label.transform = goal.transform;label.opacity = 0
        Motion.add(label,"position",from:NSValue(point:now.position),to:NSValue(point:label.position),length,curve)
        Motion.add(label,"transform",from:NSValue(caTransform3D:start.transform),to:NSValue(caTransform3D:goal.transform),length,curve)
        if mode == .rush,let art = WordArt.get(spec(d,k,hot:true)),let streak = art.smear {
            // The sharp word hands over to its own streak as it picks up speed.
            let blur = CALayer()
            blur.contents = streak
            blur.frame = CGRect(x:(art.size.width-art.smearSize.width)/2,y:(art.size.height-art.smearSize.height)/2,width:art.smearSize.width,height:art.smearSize.height)
            blur.opacity = 0
            label.contents = nil;label.addSublayer(blur)
            let sharp = CALayer()
            sharp.contents = art.image;sharp.frame = label.bounds;sharp.opacity = 0
            label.addSublayer(sharp)
            let hold = CAKeyframeAnimation(keyPath:"opacity")
            hold.values = [1,1,0];hold.keyTimes = [0,0.4,1];hold.duration = length*0.75;hold.calculationMode = .linear
            hold.preferredFrameRateRange = CAFrameRateRange(minimum:60,maximum:120,preferred:120)
            sharp.add(hold,forKey:"opacity")
            let light = CAKeyframeAnimation(keyPath:"opacity")
            light.values = [0,0,1,0.75,0];light.keyTimes = [0,0.12,0.5,0.8,1];light.duration = length
            light.preferredFrameRateRange = CAFrameRateRange(minimum:60,maximum:120,preferred:120)
            blur.add(light,forKey:"opacity")
            Motion.add(label,"opacity",from:start.alpha,to:1,length,Motion.travel)
        } else {
            Motion.add(label,"opacity",from:start.alpha,to:0,length*(mode == .lens ? 0.5:1),mode == .lens ? Motion.carry:curve)
        }
        CATransaction.commit()
    }
}
