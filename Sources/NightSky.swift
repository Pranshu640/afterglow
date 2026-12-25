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
        let duration = min(0.33,max(0.09,span*0.82))/max(slowest,d.speed)
        if rebuild {
            ink = gold
            region = first;lastSize = size
            nodes.removeAll();layer?.sublayers = nil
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
                func tween(_ node:CALayer,_ key:String,_ from:Any,_ to:Any,_ name:String) {
                    let a = CABasicAnimation(keyPath:key)
                    a.fromValue = from;a.toValue = to;a.duration = duration
                    a.timingFunction = CAMediaTimingFunction(controlPoints:0.18,0.82,0.27,1)
                    node.add(a,forKey:name)
                }
                if hot {
                    tween(edge,"strokeEnd",0,1,"trace")
                    tween(star,"opacity",0,1,"fade")
                    tween(word,"opacity",0,1,"fade")
                }
                tween(star,"transform",NSValue(caTransform3D:CATransform3DRotate(star.transform,hot ? -1.15:0,0,0,1)),NSValue(caTransform3D:spark),"roll")
                tween(word,"position",NSValue(point:word.position),NSValue(point:end),"flight")
                tween(word,"transform",NSValue(caTransform3D:word.transform),NSValue(caTransform3D:target),"roll")
            } else {
                star.removeAllAnimations();word.removeAllAnimations();edge.removeAllAnimations()
            }
            star.opacity = visible ? 1:0;star.transform = spark
            edge.strokeEnd = visible ? 1:0
            word.position = end;word.transform = target
            word.opacity = hot ? 1:visible ? 0.76:0
        }
        active = d.i
    }
}
