import SwiftUI
import CoreText

// Each word is typeset once. Project the outlines onto a convex surface
// before rasterizing at display resolution. Core Text handles shaping first.
struct LensType {
    let image:CGImage
    let size:CGSize

    init?(_ d:SceneData,at k:Int,lens:Bool,scale:CGFloat) {
        let cue = d.score.words[k]
        let word = cue.text
        let emphasis = cue.end-cue.start >= 0.49 || word.count >= 6
        let beat = (cue.line*3 + cue.ordinal) % 5
        let short = word.count < 4
        let width:NSFont.Width = word.count>=8 ? .compressed:word.count>=6 ? .condensed:short || beat==2 ? .expanded:.standard
        let base = NSFont.systemFont(ofSize:128,weight:emphasis || beat%2 == 0 ? .black:.heavy,width:width)
        var face = base
        if beat == 1 || (beat == 4 && emphasis) {
            if let descriptor = base.fontDescriptor.withDesign(.serif),
               let serif = NSFont(descriptor:descriptor,size:128) {
                face = NSFontManager.shared.convert(serif,toHaveTrait:[.boldFontMask,.italicFontMask])
            }
        } else if beat == 3,let rounded = base.fontDescriptor.withDesign(.rounded) {
            face = NSFontManager.shared.convert(NSFont(descriptor:rounded,size:128) ?? base,toHaveTrait:.boldFontMask)
        }
        let color = d.inks[[0,2,1,2,0][beat]]
        let attr = NSAttributedString(string:word,attributes:[.font:face,.kern:-3.0,.foregroundColor:color])
        let line = CTLineCreateWithAttributedString(attr)
        let runs = CTLineGetGlyphRuns(line) as! [CTRun]
        let outlines = CGMutablePath()
        var vector = true
        for run in runs {
            let n = CTRunGetGlyphCount(run)
            var ids = [CGGlyph](repeating:0,count:n)
            var points = [CGPoint](repeating:.zero,count:n)
            CTRunGetGlyphs(run,CFRange(location:0,length:0),&ids)
            CTRunGetPositions(run,CFRange(location:0,length:0),&points)
            let attributes = CTRunGetAttributes(run) as NSDictionary
            let font = attributes[kCTFontAttributeName] as! CTFont
            for i in 0..<n {
                guard let glyph = CTFontCreatePathForGlyph(font,ids[i],nil) else {vector = false;continue}
                outlines.addPath(glyph,transform:CGAffineTransform(translationX:points[i].x,y:points[i].y))
            }
        }
        let fallback = CTLineGetBoundsWithOptions(line,[.useGlyphPathBounds])
        let rect = outlines.boundingBoxOfPath
        let usePath = vector && !rect.isEmpty && rect.width > 0
        let box = usePath ? rect:fallback
        guard !box.isEmpty,box.width.isFinite,box.height.isFinite else {return nil}
        let bulge:CGFloat = lens && !d.reduced && word.count>1 ? 1:0
        let target = CGMutablePath()
        func bend(_ point:CGPoint)->CGPoint {
            let x = (point.x-box.midX)/(0.5*box.width)
            let y = point.y-box.midY
            // Expand the center and turn the outside letters back into the lens.
            let across = x*(1+bulge*0.105*(1-x*x))
            let above = y*(1+bulge*(0.16-0.34*x*x))
            return CGPoint(x:across*box.width/2,y:above-bulge*box.height*0.065*x*x)
        }
        if usePath {
            outlines.applyWithBlock { pointer in
                let e = pointer.pointee,q = e.points
                switch e.type {
                case .moveToPoint:target.move(to:bend(q[0]))
                case .addLineToPoint:target.addLine(to:bend(q[0]))
                case .addQuadCurveToPoint:target.addQuadCurve(to:bend(q[1]),control:bend(q[0]))
                case .addCurveToPoint:target.addCurve(to:bend(q[2]),control1:bend(q[0]),control2:bend(q[1]))
                case .closeSubpath:target.closeSubpath()
                @unknown default:break
                }
            }
        }
        let projected = usePath ? target.boundingBoxOfPath:box
        let maxHeight = d.h*(lens ? (emphasis ? 0.35:0.319):0.23)
        let maxWidth = d.w*(lens ? 0.79:0.69)
        let ratio = min(maxHeight/max(1,projected.height),maxWidth/max(1,projected.width),d.unit*(lens ? 2.05:1.42))
        let w = ceil(projected.width*ratio+6),h = ceil(projected.height*ratio+6)
        let resolution = min(scale,3200/max(w,h))
        guard let ctx = CGContext(data:nil,width:Int(ceil(w*resolution)),height:Int(ceil(h*resolution)),bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else {return nil}
        ctx.scaleBy(x:resolution,y:resolution)
        ctx.translateBy(x:w/2,y:h/2)
        ctx.scaleBy(x:ratio,y:ratio)
        ctx.translateBy(x:-projected.midX,y:-projected.midY)
        if usePath {
            ctx.addPath(target);ctx.setFillColor(color.cgColor)
            ctx.setStrokeColor(color.cgColor)
            ctx.setLineJoin(.round)
            ctx.setLineWidth(lens ? 1.55:0.7)
            ctx.drawPath(using:.fillStroke)
        } else {
            ctx.textPosition = .zero;CTLineDraw(line,ctx)
        }
        guard let result = ctx.makeImage() else {return nil}
        image = result;size = CGSize(width:w,height:h)
    }
}
