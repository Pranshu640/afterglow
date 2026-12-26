import SwiftUI

struct Sky:NSViewRepresentable {
    let data:SceneData
    func makeNSView(context:Context)->SkyView {SkyView()}
    func updateNSView(_ v:SkyView,context:Context) {v.drawScene(data)}
}
final class SkyView:NSView {
    override var isFlipped:Bool {true}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    private var region = -1,active = -1
    private var ink = NSColor.clear
    private var lastSize = CGSize.zero
    private var nodes = [(star:CAShapeLayer,label:CATextLayer,line:CAShapeLayer)]()
    override init(frame:NSRect) {super.init(frame:frame);wantsLayer = true}
    required init?(coder:NSCoder) {fatalError()}
    func drawScene(_ d:SceneData) {
        let size = CGSize(width:d.w,height:d.h)
        let first = d.skyRange.lowerBound
        let rebuild = ink != NSColor(d.accent) || lastSize != size || region != first || nodes.count != d.skyRange.count
        guard d.unit>0,rebuild || active != d.i else {return}
        CATransaction.begin();CATransaction.setDisableActions(true)
        defer {CATransaction.commit()}
        let gold = NSColor(d.accent)
        let animate = active+1 == d.i && active>=0 && d.speed>0 && !d.reduced && !rebuild
        let span = d.i+1 < d.score.words.count ? d.score.words[d.i+1].start-d.current.start:0.5
        let duration = Motion.time(span,d.speed)
        let fade = active+1 == d.i && active>=0 && d.speed>0 && !d.reduced && ink == gold && lastSize == size
        if rebuild {
            ink = gold
            lastSize = size
            nodes.removeAll()
            // The finished constellation clears quickly while the next one starts.
            let fading = region>=0 && fade ? layer?.sublayers ?? []:[]
            for l in layer?.sublayers ?? [] where !fading.contains(l) {l.removeFromSuperlayer()}
            if !fading.isEmpty {
                CATransaction.begin();CATransaction.setDisableActions(true)
                CATransaction.setCompletionBlock {fading.forEach {$0.removeFromSuperlayer()}}
                for l in fading {
                    let from = (l.presentation() ?? l).opacity
                    l.removeAllAnimations();l.opacity = 0
                    Motion.add(l,"opacity",from:from,to:0,0.16,Motion.carry)
                }
                CATransaction.commit()
            }
            region = first
            let dust = CAShapeLayer(),points = CGMutablePath()
            for i in 1...150 {
                let x = (sin(Double(i)*7.83)+1)*0.5*d.w,y = (cos(Double(i)*13.22)+1)*0.5*d.h
                let side = i%6 == 0 ? 2.1:1.15
                points.addEllipse(in:CGRect(x:x,y:y,width:side,height:side))
            }
            dust.path = points;dust.fillColor = NSColor.white.withAlphaComponent(0.27).cgColor
            layer?.addSublayer(dust)
            for k in d.skyRange {
                let point = d.point(k)
                let edge = CAShapeLayer()
                if k>first {
                    let path = CGMutablePath()
                    path.move(to:d.point(k-1));path.addLine(to:point)
                    edge.path = path;edge.strokeColor = gold.withAlphaComponent(0.65).cgColor
                    edge.lineWidth = 1.25*d.unit;edge.lineCap = .round
                }
                layer?.addSublayer(edge)
                let star = CAShapeLayer(),r = 19*d.unit
                star.path = Spark().path(in:CGRect(x:-r,y:-r,width:2*r,height:2*r)).cgPath
                star.fillColor = gold.cgColor;star.position = point
                star.shadowColor = gold.cgColor;star.shadowOpacity = 0.8;star.shadowRadius = 8*d.unit
                star.shadowOffset = .zero;star.shadowPath = star.path;star.zPosition = 1
                layer?.addSublayer(star)
                let word = CATextLayer(),font = d.size(k,55*d.unit,d.w*0.21)
                let value = NSAttributedString(string:d.text(k),attributes:[.font:NSFont.systemFont(ofSize:font,weight:.semibold),.foregroundColor:gold])
                word.bounds = CGRect(x:0,y:0,width:ceil(value.size().width)+6,height:ceil(value.size().height)+2)
                word.contentsScale = window?.backingScaleFactor ?? 2
                word.string = value;word.alignmentMode = .center;word.zPosition = 2
                layer?.addSublayer(word)
                nodes.append((star,word,edge))
            }
        }
        for k in d.skyRange where !animate || k == active || k == d.i {
            let (star,word,edge) = nodes[k-first]
            let hot = k == d.i,visible = k <= d.i
            let point = d.point(k)
            let big = word.bounds.height
            let scale = min(1,23*d.unit/big)
            let sign:CGFloat = k%3 == 0 ? 1:-1
            let end = CGPoint(x:point.x,y:point.y+sign*(hot ? 20*d.unit+big*0.48:21*d.unit))
            let target = CATransform3DMakeScale(hot ? 1:scale,hot ? 1:scale,1)
            let spark = CATransform3DMakeScale(hot ? 1:0.38,hot ? 1:0.38,1)
            if animate {
                // Start from what is on screen, so a fast run of words never jumps.
                let seen = word.presentation() ?? word,glow = star.presentation() ?? star
                let curve = seen.animation(forKey:"position") == nil && !hot ? Motion.travel:Motion.carry
                if hot {
                    Motion.add(edge,"strokeEnd",from:0,to:1,duration*0.8,curve)
                    Motion.add(star,"opacity",from:0,to:1,duration*0.4,curve)
                    Motion.add(word,"opacity",from:0,to:1,duration*0.5,curve)
                } else {Motion.add(word,"opacity",from:seen.opacity,to:0.72,duration,curve)}
                Motion.add(star,"transform",from:NSValue(caTransform3D:hot ? CATransform3DMakeScale(0.1,0.1,1):glow.transform),to:NSValue(caTransform3D:spark),duration,curve)
                Motion.add(word,"position",from:NSValue(point:hot ? CGPoint(x:end.x,y:end.y+12*d.unit):seen.position),to:NSValue(point:end),duration,curve)
                Motion.add(word,"transform",from:NSValue(caTransform3D:hot ? CATransform3DMakeScale(0.74,0.74,1):seen.transform),to:NSValue(caTransform3D:target),duration,curve)
            } else {
                star.removeAllAnimations();word.removeAllAnimations();edge.removeAllAnimations()
            }
            star.opacity = visible ? 1:0;star.transform = spark
            edge.strokeEnd = visible ? 1:0
            word.position = end;word.transform = target
            word.opacity = hot ? 1:visible ? 0.72:0
        }
        active = d.i
    }
}
