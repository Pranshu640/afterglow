import AppKit
import CoreImage
import CoreText

// How one word is drawn. Equal specs share one image.
struct WordSpec:Hashable {
    let text:String, size:CGFloat
    var maxWidth:CGFloat = 100_000
    let color:NSColor, scale:CGFloat
    var italic = false, serif = false, bulge = false, shadow = false, smear = false
    // Where the word starts and ends in its row, from -1 to 1. The lens spans the row.
    var lo = -1.0, hi = 1.0
}

// A word, typeset once. The box is centered on the capitals, so every word
// shares a baseline and a size whatever letters it has.
final class WordArt {
    let image:CGImage, size:CGSize, ink:CGSize
    // The same word out of focus, for arrivals.
    let soft:CGImage?, softSize:CGSize
    // The same word stretched away from the vanishing point, for the exit.
    let smear:CGImage?, smearSize:CGSize

    init?(_ spec:WordSpec) {
        var font = NSFont.systemFont(ofSize:spec.size,weight:spec.serif ? .black:.heavy)
        if spec.serif,let face = font.fontDescriptor.withDesign(.serif) {font = NSFont(descriptor:face,size:spec.size) ?? font}
        if spec.italic {font = NSFontManager.shared.convert(font,toHaveTrait:.italicFontMask)}
        func set(_ font:NSFont)->CTLine {
            CTLineCreateWithAttributedString(NSAttributedString(string:spec.text,attributes:[.font:font,.kern:-0.022*font.pointSize,.foregroundColor:spec.color]))
        }
        var line = set(font),box = CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
        guard !box.isEmpty,box.width.isFinite,box.height.isFinite else {return nil}
        if box.width>spec.maxWidth {
            font = NSFont(descriptor:font.fontDescriptor,size:font.pointSize*spec.maxWidth/box.width) ?? font
            line = set(font);box = CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
        }
        let em = font.pointSize,middle = font.capHeight/2
        let pad = ceil(spec.shadow ? em*0.24:4)
        let half = ceil(max(em*0.60,box.maxY-middle,middle-box.minY))+pad
        let w = ceil(box.width)+pad*2,h = half*2
        guard let ctx = Self.canvas(w,h,spec.scale) else {return nil}
        if spec.shadow {ctx.setShadow(offset:CGSize(width:0,height:-em*0.02),blur:em*0.15*spec.scale,color:NSColor.black.withAlphaComponent(0.72).cgColor)}
        ctx.translateBy(x:w/2-box.midX,y:half-middle)
        if spec.bulge,spec.text.count>1,let shape = Self.lens(line,box,middle,spec.lo,spec.hi) {
            ctx.addPath(shape);ctx.setFillColor(spec.color.cgColor);ctx.fillPath()
        } else {ctx.textPosition = .zero;CTLineDraw(line,ctx)}
        guard let drawn = ctx.makeImage() else {return nil}
        image = drawn;size = CGSize(width:w,height:h);ink = CGSize(width:box.width,height:font.capHeight)
        let r = max(0.1,min(1,spec.scale*0.35)),edge = ceil(em*0.34)
        let wide = CGSize(width:w+edge*2,height:h+edge*2)
        let small = CIImage(cgImage:drawn).transformed(by:.init(scaleX:r/spec.scale,y:r/spec.scale)).transformed(by:.init(translationX:edge*r,y:edge*r))
        soft = Self.filters.createCGImage(small.applyingGaussianBlur(sigma:Double(em*0.085*r)),from:CGRect(x:0,y:0,width:ceil(wide.width*r),height:ceil(wide.height*r)))
        softSize = wide
        guard spec.smear else {smear = nil;smearSize = .zero;return}
        // Half resolution is plenty for something this soft.
        let k = min(1,spec.scale*0.5),room = em*0.9
        let full = CGSize(width:w+room*2,height:h+room*2)
        let source = CIImage(cgImage:drawn).transformed(by:.init(scaleX:k/spec.scale,y:k/spec.scale)).transformed(by:.init(translationX:room*k,y:room*k))
        let zoom = CIFilter(name:"CIZoomBlur",parameters:[kCIInputImageKey:source,
            kCIInputCenterKey:CIVector(x:full.width*k/2,y:(full.height+em*0.6)*k),"inputAmount":9])
        let frame = CGRect(x:0,y:0,width:ceil(full.width*k),height:ceil(full.height*k))
        smear = zoom?.outputImage.flatMap {Self.filters.createCGImage($0,from:frame)};smearSize = full
    }
    var bytes:Int {[image,soft,smear].reduce(0) {$0+($1.map {$0.bytesPerRow*$0.height} ?? 0)}}
    private static let filters = CIContext(options:[.cacheIntermediates:false])
    private static func canvas(_ w:CGFloat,_ h:CGFloat,_ scale:CGFloat)->CGContext? {
        let ctx = CGContext(data:nil,width:Int(ceil(w*scale)),height:Int(ceil(h*scale)),bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedFirst.rawValue|CGBitmapInfo.byteOrder32Little.rawValue)
        ctx?.scaleBy(x:scale,y:scale)
        return ctx
    }
    // Where a point of a row lands under the lens. Both run from -1 to 1.
    static func bend(_ x:Double)->Double {x*(1+0.09*(1-x*x))}
    // Swell the middle letters and turn the outside ones away. Returns nil
    // when a glyph has no outline, such as an emoji.
    private static func lens(_ line:CTLine,_ box:CGRect,_ middle:CGFloat,_ lo:Double,_ hi:Double)->CGPath? {
        let outlines = CGMutablePath()
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
            let n = CTRunGetGlyphCount(run)
            var ids = [CGGlyph](repeating:0,count:n),points = [CGPoint](repeating:.zero,count:n)
            CTRunGetGlyphs(run,CFRange(location:0,length:0),&ids)
            CTRunGetPositions(run,CFRange(location:0,length:0),&points)
            let font = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
            for i in 0..<n {
                guard let glyph = CTFontCreatePathForGlyph(font,ids[i],nil) else {return nil}
                outlines.addPath(glyph,transform:CGAffineTransform(translationX:points[i].x,y:points[i].y))
            }
        }
        func swell(_ p:CGPoint)->CGPoint {
            let x = lo+(p.x-box.minX)/box.width*(hi-lo),y = p.y-middle
            return CGPoint(x:box.midX+(bend(x)-bend((lo+hi)/2))*box.width/(hi-lo),y:middle+y*(1.10-0.22*x*x))
        }
        let shape = CGMutablePath()
        outlines.applyWithBlock { pointer in
            let q = pointer.pointee.points
            switch pointer.pointee.type {
            case .moveToPoint:shape.move(to:swell(q[0]))
            case .addLineToPoint:shape.addLine(to:swell(q[0]))
            case .addQuadCurveToPoint:shape.addQuadCurve(to:swell(q[1]),control:swell(q[0]))
            case .addCurveToPoint:shape.addCurve(to:swell(q[2]),control1:swell(q[0]),control2:swell(q[1]))
            case .closeSubpath:shape.closeSubpath()
            @unknown default:break
            }
        }
        return shape
    }

    // Words are drawn ahead of time on a background queue. Drawing one as it
    // is sung would hold up the very frame that starts its move.
    private final class Key:NSObject {
        let spec:WordSpec
        init(_ spec:WordSpec) {self.spec = spec}
        override var hash:Int {spec.hashValue}
        override func isEqual(_ other:Any?)->Bool {(other as? Key)?.spec == spec}
    }
    private static let shelf = {let c = NSCache<Key,WordArt>();c.countLimit = 48;c.totalCostLimit = 60_000_000;return c}()
    private static let press = DispatchQueue(label:"afterglow.words",qos:.userInitiated)
    static func get(_ spec:WordSpec)->WordArt? {
        let key = Key(spec)
        if let art = shelf.object(forKey:key) {return art}
        guard let art = WordArt(spec) else {return nil}
        shelf.setObject(art,forKey:key,cost:art.bytes)
        return art
    }
    static func warm(_ specs:[WordSpec]) {
        let missing = specs.filter {shelf.object(forKey:Key($0)) == nil}
        guard !missing.isEmpty else {return}
        press.async {for spec in missing {autoreleasepool {_ = get(spec)}}}
    }
}
