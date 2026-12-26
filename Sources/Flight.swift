import SwiftUI

// Bloom, Rush, Fisheye, Poster and Video share one stage. Each word keeps a
// single layer from the moment it appears until it leaves.
struct Flight:NSViewRepresentable {
    let scene:SceneData
    let mode:LyricMode
    func makeNSView(context:Context)->FlightView {FlightView()}
    func updateNSView(_ view:FlightView,context:Context) {view.update(scene,mode)}
}
final class FlightView:NSView {
    override var isFlipped:Bool {true}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    private var cast = [Int:Actor]()
    var labels:[Int:CALayer] {cast.mapValues(\.layer)}
    private var leaving = Set<CALayer>()
    private let stage = CALayer()
    private var inks = [NSColor]()
    private var prior = -1, text = "", geometry = CGSize.zero, mode = LyricMode.rush
    private var reduced = false, playing = false, density:CGFloat = 0
    private var rows:Rows!, count = -1
    override init(frame:NSRect) {super.init(frame:frame);wantsLayer = true;layer?.addSublayer(stage)}
    required init?(coder:NSCoder){fatalError()}

    // MARK: Where words go

    private func shape(_ mode:LyricMode)->(caps:Bool,widest:Double,tallest:Int) {
        switch mode {
        case .lens:return (false,5.0,1)
        case .poster:return (true,4.2,4)
        case .video:return (true,6.4,3)
        default:return (false,6.2,3)
        }
    }
    // The size of the letters in a row at its biggest.
    private func size(_ d:SceneData,_ r:Int)->Double {
        let row = rows.rows[r],w = Double(d.w),h = Double(min(d.h,d.w*0.62))
        switch mode {
        case .lens:return min(h*0.27,w*0.80/row.width)
        case .poster:return min(h*(rows.pages[page(r)].count>3 ? 0.235:0.28),w*0.66/row.width)
        default:
            // One size for the page, set by its longest row.
            let page = rows.pages[page(r)], longest = page.map {rows.rows[$0].width}.max()!
            return min(h*(mode == .video ? 0.17:0.195)*(page.count == 1 ? 1.2:1),w*0.80/longest)
        }
    }
    private func page(_ r:Int)->Int {rows.pageOf[rows.rows[r].words.lowerBound]}
    private func lens(_ row:Row,_ i:Int)->(Double,Double) {
        let half = row.width/2
        return ((row.centers[i]-row.widths[i]/2)/half,(row.centers[i]+row.widths[i]/2)/half)
    }
    private func spec(_ d:SceneData,_ k:Int,hot:Bool)->WordSpec {
        let cue = d.score.words[k],scale = density
        guard mode != .rush else {
            // Held words lean forward. Everything else stays upright.
            return WordSpec(text:cue.text,size:min(d.h,d.w*0.62)*0.235,maxWidth:d.w*0.66,color:d.inks[0],scale:scale,italic:cue.end-cue.start >= 0.55,smear:!d.reduced)
        }
        let r = rows.rowOf[k],row = rows.rows[r],size = CGFloat(size(d,r)),i = k-row.words.lowerBound
        switch mode {
        case .lens:
            let (lo,hi) = lens(row,i)
            return WordSpec(text:cue.text,size:size,color:d.inks[0],scale:scale,bulge:!d.reduced,lo:lo,hi:hi)
        case .poster:
            let odd = (r-rows.pages[page(r)].lowerBound)%2 == 1
            return WordSpec(text:cue.text.uppercased(),size:size,maxWidth:CGFloat(row.widths[i])*size*1.06,color:hot ? d.inks[odd ? 1:0]:.white,scale:scale,italic:odd,serif:odd)
        case .video:return WordSpec(text:cue.text.uppercased(),size:size,color:hot ? d.inks[0]:.white,scale:scale,shadow:true)
        default:return WordSpec(text:cue.text,size:size,color:d.inks[0],scale:scale)
        }
    }
    private func visible(_ d:SceneData)->Range<Int> {
        if mode == .rush {return d.score.visible(d.i,0,3)}
        let r = rows.rowOf[d.i]
        if mode == .lens {
            return rows.rows[max(0,r-1)].words.lowerBound..<rows.rows[min(rows.rows.count-1,r+1)].words.upperBound
        }
        let p = page(r)
        // Bloom keeps the page before in the background. The others start clean.
        let first = mode == .bloom && p>0 ? p-1:p
        return rows.rows[rows.pages[first].lowerBound].words.lowerBound..<d.i+1
    }
    private func pose(_ d:SceneData,_ k:Int)->Pose {
        var p = place(d,k)
        // The word being sung is a touch larger, but stays on its baseline.
        if mode != .rush,k == d.i {p.y -= (p.tall-1)*0.355*size(d,rows.rowOf[k])}
        return p
    }
    private func place(_ d:SceneData,_ k:Int)->Pose {
        let step = k-d.i,w = Double(d.w),full = Double(d.h),h = Double(min(d.h,d.w*0.62))
        if mode == .rush {
            let i = min(4,max(0,step+1))
            let z = [1.95,1,0.47,0.25,0.14][i], y = [1.26,0.63,0.405,0.285,0.215][i]
            let x = [-0.03,0.055,-0.06,0.035,-0.045,0.06][k%6]
            return Pose(x:w*(0.5+x*z),y:full*y,wide:z,tall:z,alpha:[0,1,0.80,0.52,0.28][i],focus:[1,1,1,0.85,0.7][i],z:Double(4-i))
        }
        let r = rows.rowOf[k],row = rows.rows[r],em = size(d,r),i = k-row.words.lowerBound
        if mode == .lens {
            // Rows sit on a drum. The one being sung faces you.
            let s = r-rows.rowOf[d.i]
            let (lo,hi) = lens(row,i), half = row.width*em/2
            let x = d.reduced ? row.centers[i]*em:WordArt.bend((lo+hi)/2)*half
            guard s != 0 else {
                let hot = step == 0,pop = hot && !d.reduced ? 1.045:1
                return Pose(x:w/2+x,y:full/2,wide:pop,tall:pop,alpha:step>0 ? 0.30:1,z:hot ? 3:2)
            }
            let far = min(2,abs(s)),side = Double(s.signum())
            let small = min(h*(far == 1 ? 0.150:0.09),w*0.62/row.width)/em
            let lean = d.reduced ? 0:side*0.12*small
            return Pose(x:w/2+x*small,y:full/2+side*h*(far == 1 ? 0.225:0.31),wide:small,tall:small*0.76,lean:lean,alpha:far == 1 ? 0.55:0,focus:far == 1 ? 0.9:0.2)
        }
        let p = page(r),pages = rows.pages[p],old = p != page(rows.rowOf[d.i])
        // Stack the rows of the page around its middle.
        let gap = mode == .poster ? 0.93:mode == .video ? 1.02:1.08
        let heights = pages.map {size(d,$0)*gap}, slot = r-pages.lowerBound
        let y = heights[..<slot].reduce(0,+)+heights[slot]/2-heights.reduce(0,+)/2
        let x = row.centers[i]*em,hot = step == 0
        switch mode {
        case .poster:
            let turn = d.reduced ? 0:[-0.022,0.018,-0.016,0.022][slot%4]
            return Pose(x:w/2+x,y:full/2+y+x*turn,wide:hot ? 1.03:1,tall:hot ? 1.03:1,turn:turn,alpha:hot ? 1:0.80,z:hot ? 2:1)
        case .video:return Pose(x:w/2+x,y:full/2+y,wide:hot ? 1.05:1,tall:hot ? 1.05:1,z:hot ? 2:1)
        default:
            if old {
                let small = 0.42
                return Pose(x:w/2+x*small,y:full/2-h*0.37+y*small,wide:small,tall:small,alpha:0.30,focus:0.7)
            }
            // A word lands a touch large and settles when the next one arrives.
            return Pose(x:w/2+x,y:full/2+h*0.05+y,wide:hot ? 1.07:1,tall:hot ? 1.07:1,alpha:hot ? 1:0.90,z:hot ? 2:1)
        }
    }
    private func entrance(_ goal:Pose,_ d:SceneData,_ k:Int)->Pose {
        var p = goal
        p.alpha = 0;p.focus = 0
        switch mode {
        case .lens:p.y += Double(d.h)*0.085*Double((rows.rowOf[k]-rows.rowOf[d.i]).signum())
        case .rush:p.y -= Double(d.h)*0.03;p.wide *= 0.6;p.tall *= 0.6
        default:
            // From just below, small and out of focus.
            let em = size(d,rows.rowOf[k])
            p.y += em*(mode == .poster ? 0.22:0.42);p.wide *= 0.80;p.tall *= 0.80
        }
        return p
    }

    // MARK: Changes

    private func clear() {
        for a in cast.values {a.layer.removeFromSuperlayer()}
        for l in leaving {l.removeFromSuperlayer()}
        cast.removeAll();leaving.removeAll()
    }
    override func viewDidChangeBackingProperties() {super.viewDidChangeBackingProperties();prior = -1;geometry = .zero}

    func update(_ d:SceneData,_ mode:LyricMode) {
        guard d.w>0,d.h>0,d.unit>0,d.score.words.indices.contains(d.i) else {return}
        let size = CGSize(width:d.w,height:d.h),scale = window?.backingScaleFactor ?? 2
        let rebuilt = geometry != size || mode != self.mode || inks != d.inks || d.reduced != reduced || scale != density || count != d.score.words.count
        let moving = d.speed>0 && !d.reduced
        guard rebuilt || prior != d.i || text != d.current.text || playing != moving else {return}
        // A seek far away starts a new scene. Anything closer is a move.
        let near = !rebuilt && prior>=0 && abs(d.i-prior)<=8
        let same = !rebuilt && prior == d.i && text == d.current.text
        if rows == nil || mode != self.mode || count != d.score.words.count {
            let s = shape(mode)
            rows = Rows(d.score,caps:s.caps,widest:s.widest,tallest:s.tallest);count = d.score.words.count
        }
        let started = playing != moving || rebuilt
        geometry = size;self.mode = mode;inks = d.inks;reduced = d.reduced;density = scale
        prior = d.i;text = d.current.text;playing = moving
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        if started {drift(moving,size)}
        // Pausing or resuming on the same word changes nothing on screen.
        guard !same else {return}
        let animate = near && moving, now = CACurrentMediaTime()
        if !animate {clear()}
        let range = visible(d)
        let span = d.i+1<d.score.words.count ? d.score.words[d.i+1].start-d.current.start:0.5
        let speed = max(slowest,d.speed)
        // Fast singing asks for quicker moves, but they always overlap.
        let rate = min(27,max(mode == .rush ? 17:mode == .lens ? 15:19,3.6/max(0.05,span)))*speed
        for (k,actor) in cast where !range.contains(k) {
            cast[k] = nil
            exit(actor,k,d,rate,now)
        }
        for k in range {
            let hot = k == d.i,goal = pose(d,k)
            if let actor = cast[k] {
                if mode == .poster || mode == .video,let art = WordArt.get(spec(d,k,hot:hot)),actor.sharp.contents as! CGImage? !== art.image {
                    let old = actor.sharp.contents
                    actor.wear(art)
                    if animate {Motion.add(actor.sharp,"contents",from:old,to:art.image,0.24/speed,Motion.carry)}
                }
                // A whole page moving away takes its time.
                let slow = mode == .bloom && page(rows.rowOf[k]) != page(rows.rowOf[d.i])
                actor.go(goal,rate:slow ? min(rate,12*speed):rate,at:now)
                continue
            }
            guard let art = WordArt.get(spec(d,k,hot:hot)) else {continue}
            let actor = Actor(art,animate ? entrance(goal,d,k):goal)
            stage.addSublayer(actor.layer);cast[k] = actor
            if animate {
                // Words that arrive as a row follow each other in.
                let wait = mode == .lens ? Double(k-rows.rows[rows.rowOf[k]].words.lowerBound)*0.018/speed:0
                actor.go(goal,rate:rate,at:now,delay:wait)
            }
        }
        let ahead = d.i..<min(d.i+(mode == .lens ? 12:8),d.score.words.count)
        WordArt.warm(ahead.map {spec(d,$0,hot:true)}+(mode == .poster || mode == .video ? ahead.map {spec(d,$0,hot:false)}:[]))
    }
    // The whole stage floats a little, so a long note is never a frozen frame.
    private func drift(_ on:Bool,_ size:CGSize) {
        stage.removeAnimation(forKey:"float");stage.removeAnimation(forKey:"breathe")
        stage.bounds = CGRect(origin:.zero,size:size);stage.position = CGPoint(x:size.width/2,y:size.height/2)
        guard on else {return}
        func sway(_ key:String,_ path:String,_ values:[Any],_ length:Double) {
            let a = CAKeyframeAnimation(keyPath:path)
            a.values = values;a.duration = length;a.calculationMode = .cubic;a.isAdditive = path == "position"
            a.repeatCount = .infinity;a.preferredFrameRateRange = Motion.slow
            stage.add(a,forKey:key)
        }
        let x = size.width*0.0035,y = size.height*0.007
        sway("float","position",[CGPoint(x:0,y:0),CGPoint(x:x,y:-y),CGPoint(x:0,y:-y*0.2),CGPoint(x:-x,y:y),CGPoint(x:0,y:0)].map {NSValue(point:$0)},7.4)
        sway("breathe","transform.scale",[1,1.012,1],5.2)
    }
    private func exit(_ actor:Actor,_ k:Int,_ d:SceneData,_ rate:Double,_ now:Double) {
        let layer = actor.layer
        leaving.insert(layer)
        CATransaction.begin();CATransaction.setDisableActions(true)
        CATransaction.setCompletionBlock { [weak self] in layer.removeFromSuperlayer();self?.leaving.remove(layer) }
        if mode == .rush {fly(actor,k,d,rate)}
        else {
            var goal = actor.pose
            switch mode {
            case .lens:goal = pose(d,k)
            case .bloom:goal.y -= Double(d.h)*0.06
            default:goal.wide *= 1.04;goal.tall *= 1.04
            }
            goal.alpha = 0;goal.focus = 0;goal.z = 0
            actor.go(goal,rate:rate*(mode == .lens ? 1:1.25),at:now)
        }
        CATransaction.commit()
    }
    // Rush: past the camera, handing over to its own streak as it picks up speed.
    private func fly(_ actor:Actor,_ k:Int,_ d:SceneData,_ rate:Double) {
        let label = actor.layer,start = actor.pose,goal = pose(d,k)
        let length = min(0.24/max(slowest,d.speed),4.2/rate)
        let art = WordArt.get(spec(d,k,hot:true))
        label.removeAllAnimations();label.zPosition = 5
        label.position = CGPoint(x:goal.x,y:goal.y);label.transform = goal.transform;label.opacity = 0
        actor.soft.removeAllAnimations();actor.soft.opacity = 0
        Motion.add(label,"position",from:NSValue(point:CGPoint(x:start.x,y:start.y)),to:NSValue(point:label.position),length,Motion.leave)
        Motion.add(label,"transform",from:NSValue(caTransform3D:start.transform),to:NSValue(caTransform3D:goal.transform),length,Motion.leave)
        Motion.add(label,"opacity",from:start.alpha,to:1,length,Motion.travel)
        guard let art,let streak = art.smear else {return}
        let blur = CALayer()
        blur.contents = streak
        blur.frame = CGRect(x:(art.size.width-art.smearSize.width)/2,y:(art.size.height-art.smearSize.height)/2,width:art.smearSize.width,height:art.smearSize.height)
        blur.opacity = 0;label.addSublayer(blur)
        func fade(_ layer:CALayer,_ values:[Double],_ times:[NSNumber]) {
            let a = CAKeyframeAnimation(keyPath:"opacity")
            a.values = values;a.keyTimes = times;a.duration = length;a.calculationMode = .linear
            a.preferredFrameRateRange = Motion.fast
            layer.add(a,forKey:"opacity")
        }
        actor.sharp.opacity = 0
        fade(actor.sharp,[1,1,0,0],[0,0.3,0.75,1]);fade(blur,[0,0,1,0.75,0],[0,0.12,0.5,0.8,1])
    }
}
