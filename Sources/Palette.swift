import SwiftUI

// The bitmap has its top row first. EdgeView uses AppKit's bottom-left
// coordinate system, so vertical strips run from the last row to the first.
struct Tones {
    let edges:[[NSColor]]
    var a:Color {Color(nsColor:edges[2][3])}
    var b:Color {Color(nsColor:edges[3][3])}
    static let neutral = Tones(a:.gray,b:.gray)
    init(a:Color,b:Color) {
        let p = NSColor(a).usingColorSpace(.sRGB) ?? .gray
        let q = NSColor(b).usingColorSpace(.sRGB) ?? .gray
        let ramp = (0...6).map{p.blended(withFraction:CGFloat($0)/6,of:q) ?? p}
        edges = [ramp,ramp,Array(repeating:p,count:7),Array(repeating:q,count:7)]
    }
    private init(edges:[[NSColor]]) {self.edges = edges}

    static func sample(_ art:NSImage)->Tones {
        guard let image = art.cgImage(forProposedRect:nil,context:nil,hints:nil) else {return .neutral}
        return sample(image)
    }
    static func sample(_ image:CGImage)->Tones {
        let pixels = CoverCatalog.grid(image)
        let n = 12
        // Average a neighborhood at each anchor. A soft color-distance
        // weight avoids gray seams between two different regions of pigment.
        typealias RGB = SIMD3<Double>
        func swatch(_ u:Double,_ v:Double)->NSColor {
            let x = 1.25+8.5*u,y = 1.25+8.5*v
            var samples = [(RGB,Double)]()
            var mean = RGB.zero,total = 0.0
            for j in 0..<n {
                for i in 0..<n {
                    let dx = Double(i)-x, dy = Double(j)-y
                    let d2 = dx*dx+dy*dy
                    if d2 > 24 {continue}
                    let k = (j*n+i)*4
                    let c = RGB(Double(pixels[k]),Double(pixels[k+1]),Double(pixels[k+2]))/255
                    let weight = exp(-d2/5.5)*(0.18+0.82*c.max())
                    mean += c*weight;total += weight
                    samples.append((c,weight))
                }
            }
            mean /= total
            var rgb = RGB.zero,sum = 0.0
            for (c,w) in samples {
                let d = c-mean
                let weight = w/(0.1+(d*d).sum())
                rgb += c*weight;sum += weight
            }
            rgb /= sum
            // Raise dark artwork proportionally, preserving channel ratios.
            let high = rgb.max()
            if high < 0.035 {rgb = RGB(repeating:0.15)}
            else {rgb *= min(3.4,pow(high,-0.51))}
            return NSColor(srgbRed:rgb.x,green:rgb.y,blue:rgb.z,alpha:1)
        }
        let t = (0...6).map{Double($0)/6}
        return Tones(edges:[t.map{swatch($0,1)},t.map{swatch($0,0)},
                            t.map{swatch(0,1-$0)},t.map{swatch(1,1-$0)}])
    }
}

extension Tones {
    // Paper and ink tints come from the same samples as the rim. Lighten
    // the swatches for large type, keeping channel order and neutral covers.
    var lettering:[NSColor] {
        let all = edges.flatMap{$0}
        func quality(_ c:NSColor)->CGFloat {
            let hi = max(c.redComponent,c.greenComponent,c.blueComponent)
            let lo = min(c.redComponent,c.greenComponent,c.blueComponent)
            return (hi-lo)*1.45+hi*0.5
        }
        let first = all.max{quality($0)<quality($1)} ?? .white
        func separation(_ c:NSColor)->CGFloat {
            abs(c.redComponent-first.redComponent)+abs(c.greenComponent-first.greenComponent)+abs(c.blueComponent-first.blueComponent)
        }
        let second = all.max{quality($0)+separation($0)*0.65 < quality($1)+separation($1)*0.65} ?? .white
        func ink(_ c:NSColor, floor:CGFloat)->NSColor {
            let rgb = [c.redComponent,c.greenComponent,c.blueComponent]
            let peak = max(rgb.max() ?? 1,0.06)
            let luma = (0.2126*rgb[0]+0.7152*rgb[1]+0.0722*rgb[2])/peak
            let mix = min(1,max(floor,(0.77-luma)/max(0.01,1-luma)))
            return NSColor(srgbRed:mix+(1-mix)*rgb[0]/peak,green:mix+(1-mix)*rgb[1]/peak,blue:mix+(1-mix)*rgb[2]/peak,alpha:1)
        }
        return [ink(first,floor:0.17),ink(second,floor:0.36),ink(first,floor:0.88)]
    }
}
