import SwiftUI
import CoreText

// The QA recorder can slow the presentation clock to capture high-density frames.
#if QA
let motionScale = CommandLine.arguments.contains("--motion") || CommandLine.arguments.contains("--clip") ? (Double(ProcessInfo.processInfo.environment["SLOW"] ?? "") ?? 2.5):1.0
// Lets a capture start after the controls have faded.
let focusDelay = ProcessInfo.processInfo.environment["FOCUS"] == nil ? 3.1:0.05
#else
let motionScale = 1.0
let focusDelay = 3.1
#endif

// Slowest playback rate the word and light animations follow.
let slowest = 0.1/motionScale

enum Finish:String,CaseIterable {
    case original = "Original", dots = "Halftone", type = "ASCII", weave = "Stitch", scan = "Scanlines"
    func render(_ input:CGImage) -> CGImage? {
        let cols = self == .dots ? 167 : self == .type ? 144 : self == .scan ? 300 : 112
        let aspect = Double(input.height)/Double(input.width)
        let rows = max(1,Int(Double(cols)*aspect*(self == .type ? 0.63:1)))
        let rgb = CGColorSpace(name:CGColorSpace.sRGB)!
        let flags = CGImageAlphaInfo.noneSkipLast.rawValue
        guard let source = CGContext(data:nil,width:cols,height:rows,bitsPerComponent:8,bytesPerRow:cols*4,space:rgb,bitmapInfo:flags),
              let dest = CGContext(data:nil,width:1800,height:max(1,Int(1800*aspect)),bitsPerComponent:8,bytesPerRow:0,space:rgb,bitmapInfo:flags) else {return nil}
        source.interpolationQuality = .high
        source.draw(input,in:CGRect(x:0,y:0,width:cols,height:rows))
        defer { withExtendedLifetime(source) {} }
        let ptr = source.data!.assumingMemoryBound(to:UInt8.self)
        let sx = 1800.0/Double(cols), sy = Double(dest.height)/Double(rows)
        dest.setFillColor(gray:0.016,alpha:1)
        dest.fill(CGRect(x:0,y:0,width:1800,height:dest.height))
        dest.setLineCap(.round)
        dest.setLineWidth(sx*0.24)
        let typeface = CTFontCreateWithName("Menlo-Bold" as CFString,sx*1.65,nil)
        let ramp = Array(" .:-=+*#%@$".utf16)
        var glyphs = Array(repeating:CGGlyph(),count:ramp.count)
        CTFontGetGlyphsForCharacters(typeface,ramp,&glyphs,ramp.count)
        for row in 0..<rows {
            if Task.isCancelled {return nil}
            for col in 0..<cols {
                let i = 4*((rows-row-1)*cols+col)
                let r = CGFloat(ptr[i])/255, g = CGFloat(ptr[i+1])/255, b = CGFloat(ptr[i+2])/255
                let v = 0.24*r+0.62*g+0.14*b
                let gain:CGFloat = self == .type ? 1.75 : 1.25
                let x = Double(col)*sx,y = Double(row)*sy
                dest.setFillColor(red:min(1,r*gain),green:min(1,g*gain),blue:min(1,b*gain),alpha:1)
                switch self {
                case .dots:
                    let d = sx*(0.48+0.49*sqrt(v))
                    dest.fillEllipse(in:CGRect(x:x+(sx-d)/2,y:y+(sy-d)/2,width:d,height:d))
                case .type:
                    var glyph = glyphs[min(ramp.count-1,Int(sqrt(v)*Double(ramp.count)))]
                    var pos = CGPoint(x:x,y:y+sy*0.13)
                    CTFontDrawGlyphs(typeface,&glyph,&pos,1,dest)
                case .weave:
                    dest.setStrokeColor(red:min(1,r*1.45),green:min(1,g*1.45),blue:min(1,b*1.45),alpha:1)
                    dest.strokeLineSegments(between:[CGPoint(x:x+sx*0.16,y:y+sy*0.16),CGPoint(x:x+sx*0.84,y:y+sy*0.84),CGPoint(x:x+sx*0.16,y:y+sy*0.84),CGPoint(x:x+sx*0.84,y:y+sy*0.16)])
                case .scan:
                    dest.fill(CGRect(x:x,y:y,width:sx+0.2,height:sy*0.78))
                default:break
                }
            }
        }
        return dest.makeImage()
    }
}
final class Mood:ObservableObject {
    #if QA
    private static let defaults = UserDefaults(suiteName:"local.afterglow.test")!
    #else
    private static let defaults = UserDefaults.standard
    #endif
    let rhythm = Rhythm()
    @Published var waves = defaults.object(forKey:"waveHeight") as? Double ?? 0.26 {didSet {Self.defaults.set(waves,forKey:"waveHeight")}}
    @Published var showWaves = !defaults.bool(forKey:"wavesOff") {didSet {Self.defaults.set(!showWaves,forKey:"wavesOff")}}
    @Published var poster = !defaults.bool(forKey:"hidePoster") {didSet {Self.defaults.set(!poster,forKey:"hidePoster")}}
    @Published var shade = defaults.object(forKey:"posterShade") as? Double ?? 0.43 {didSet {Self.defaults.set(shade,forKey:"posterShade")}}
    @Published var desktop = defaults.bool(forKey:"displayLight") {didSet {Self.defaults.set(desktop,forKey:"displayLight")}}
    @Published var intensity = defaults.object(forKey:"lightLevel") as? Double ?? 0.82 { didSet {Self.defaults.set(intensity,forKey:"lightLevel")} }
    @Published var thickness = defaults.object(forKey:"lightWidth") as? Double ?? 3.4 {didSet {Self.defaults.set(thickness,forKey:"lightWidth")}}
    @Published var motion = !defaults.bool(forKey:"still") {didSet {Self.defaults.set(!motion,forKey:"still")}}
    @Published var custom = defaults.bool(forKey:"fixedColors") {didSet {Self.defaults.set(custom,forKey:"fixedColors")}}
    @Published var primary = defaults.object(forKey:"toneA") as? Double ?? 0.73 {didSet {Self.defaults.set(primary,forKey:"toneA")}}
    @Published var secondary = defaults.object(forKey:"toneB") as? Double ?? 0.94 {didSet {Self.defaults.set(secondary,forKey:"toneB")}}
    @Published var finish = Finish(rawValue:defaults.string(forKey:"coverEffect") ?? "") ?? .original {
        didSet {Self.defaults.set(finish.rawValue,forKey:"coverEffect");draw()}
    }
    @Published var palette = Tones.sample(dusk)
    @Published var processed:NSImage?
    var tones:Tones {custom ? Tones(a:Color(hue:primary,saturation:0.83,brightness:1),b:Color(hue:secondary,saturation:0.83,brightness:1)) : palette}
    private var job:Task<Void,Never>?
    private var input:NSImage = dusk
    func change(_ image:NSImage) {
        input = image
        palette = Tones.sample(image)
        draw()
    }
    private func draw() {
        job?.cancel()
        processed = nil
        let style = finish
        guard style != .original,let img = input.cgImage(forProposedRect:nil,context:nil,hints:nil),img.width>=100,img.height>=60,img.height<=img.width*2 else {return}
        job = Task.detached(priority:.userInitiated) { [weak self] in
            guard let raster = style.render(img),!Task.isCancelled else {return}
            await MainActor.run { [weak self] in
                if !Task.isCancelled {self?.processed = NSImage(cgImage:raster,size:.zero)}
            }
        }
    }
}

struct Lighting:View {
    @ObservedObject var mood:Mood
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text("Edge lighting").font(.headline)
                Spacer()
                HStack(spacing:4) {
                    ForEach(0..<7,id:\.self) { index in
                        Circle().fill(Color(nsColor:mood.tones.edges[2][6-index])).frame(width:12,height:12)
                    }
                }.accessibilityHidden(true)
            }
            Grid(horizontalSpacing:13,verticalSpacing:10) {
                GridRow {Text("Glow");Slider(value:$mood.intensity,in:0...1).accessibilityLabel("Glow")}
                GridRow {Text("Width");Slider(value:$mood.thickness,in:1...9).accessibilityLabel("Width")}
            }
            Toggle("Animate during playback",isOn:$mood.motion)
            Toggle("Side waveforms",isOn:$mood.showWaves)
            if mood.showWaves {
                HStack {Text("Wave height");Slider(value:$mood.waves,in:0.08...1).accessibilityLabel("Wave height")}
            }
            TempoControls(rhythm:mood.rhythm)
            Divider()
            Toggle("Glow around main display",isOn:$mood.desktop)
            Picker("Colors",selection:$mood.custom) {
                Text("From cover").tag(false)
                Text("Custom").tag(true)
            }.pickerStyle(.segmented)
            if mood.custom {
                ForEach(0..<2,id:\.self) { i in
                    let hue = i == 0 ? $mood.primary:$mood.secondary
                    HStack {
                        Circle().fill(Color(hue:hue.wrappedValue,saturation:0.84,brightness:1)).frame(width:16,height:16)
                        Slider(value:hue,in:0...1).accessibilityLabel(i == 0 ? "First hue":"Second hue")
                    }
                }
            }
        }.toggleStyle(.switch).controlSize(.small).padding(18).frame(width:314)
    }
}
