import SwiftUI

struct PlaybackMarker:Equatable {
    let stamp:Date, elapsed:Double, rate:Double, playing:Bool, delay:Double, version:UUID
    var style:LyricMode? = nil
}

// Set one wakeup for the next cue. All the animation between words is
// interpolated by the compositor, with no per-frame timeline scan.
struct WordStage:View {
    @ObservedObject var p:Player
    @ObservedObject var mood:Mood
    let mode:LyricMode
    var overlay = false
    init(p:Player,mode:LyricMode,overlay:Bool = false) {
        self.p = p; self.mood = p.mood; self.mode = mode; self.overlay = overlay
    }
    @ViewState private var active = -1
    @ViewState private var gap = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        let track = p.track
        let marker = PlaybackMarker(stamp:track.timestamp,elapsed:track.elapsed,rate:track.rate,playing:track.playing,delay:p.delay,version:p.scoreVersion,style:mode)
        let score = p.score
        GeometryReader { g in
            let w = g.size.width,h = g.size.height
            let index = min(max(0,active),max(0,score.words.count-1))
            ZStack {
                if active >= 0 && !score.words.isEmpty {
                    let inks = mood.tones.lettering
                    let scene = SceneData(score:score,i:index,w:w,h:h,inks:inks,accent:Color(nsColor:inks[0]),reduced:reduced,holding:gap,speed:track.playing ? track.rate:0)
                    Group {
                            switch mode {
                            case .rush,.lens,.poster,.video:
                                ZStack {
                                    if mode == .rush && !reduced {
                                        Trails(speed:scene.speed).opacity(gap ? 0.36:0.82)
                                    }
                                    Flight(scene:scene,mode:mode).id(p.scoreVersion)
                                }.frame(width:w,height:h).contentShape(Rectangle()).accessibilityElement()
                                .accessibilityLabel(scene.current.text)
                            case .chat: MessagesScene(data:scene) {line in
                                if !overlay && p.track.seekable {p.seek(p.lines[line].time-p.delay)}
                            }
                            case .stars: Sky(data:scene).id(p.scoreVersion).contentShape(Rectangle()).accessibilityElement().accessibilityLabel(scene.current.text)
                            case .flow: EmptyView()
                            }
                        }.frame(width:w,height:h)
                        .transition(.opacity.combined(with:.scale(scale:1.08)))
                        .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                            guard !overlay, mode != .chat, p.track.seekable else {return}
                            if mode == .stars {
                                let range = scene.skyRange
                                for k in range where k <= index {
                                    let pt = scene.point(k)
                                    if hypot(pt.x-tap.location.x,pt.y-tap.location.y) < 42 { p.seek(score.words[k].start-p.delay);return }
                                }
                            }
                            var target = index
                            if mode == .lens {
                                if tap.location.y < h*0.35 {target = max(0,index-1)}
                                if tap.location.y > h*0.65 {target = min(index+1,score.words.count-1)}
                            }
                            p.seek(score.words[target].start-p.delay)
                        })
                }
            }.frame(width:w,height:h).clipped()
        }.task(id:marker) {
            guard !score.words.isEmpty else {return}
            var initial = true
            let speed = max(slowest,track.rate)
            while !Task.isCancelled {
                let t = track.position()+marker.delay+Motion.lead*speed
                let frame = score.frame(at:t)
                let k = frame.index
                let snap = (initial && (active < 0 || k < active || abs(t-score.words[max(0,k)].start)>0.12)) || reduced || !track.playing || abs(k-active)>1
                withAnimation(snap ? nil:Motion.settle) {active = k;gap = frame.interlude}
                initial = false
                guard track.playing,track.rate>0 else {return}
                let wake = frame.wake
                guard wake.isFinite,wake>t,track.duration<=0 || wake-marker.delay<=track.duration else {return}
                do {try await Task.sleep(for:.seconds(max(0.004,(wake-t)/speed)),tolerance:.milliseconds(1))} catch {return}
            }
        }
    }
}

struct SceneData {
    let score:Score,i:Int,w:CGFloat,h:CGFloat,inks:[NSColor],accent:Color,reduced:Bool,holding:Bool,speed:Double
    var current:WordCue {score.words[i]}
    var unit:CGFloat {min(w/1050,h/520)}
    func text(_ k:Int)->String {score.words[k].text}
    func size(_ key:Int,_ target:CGFloat,_ width:CGFloat)->CGFloat {
        let token = text(key) as NSString
        let base = token.size(withAttributes:[.font:NSFont.systemFont(ofSize:100,weight:.heavy)]).width
        return min(target,100*width/max(1,base))
    }
    var skyRange:Range<Int> {
        let start = (i/13)*13
        return start..<min(start+13,score.words.count)
    }
    func point(_ k:Int)->CGPoint {
        let points:[(Double,Double)] = [(0.11,0.48),(0.21,0.26),(0.30,0.58),(0.425,0.40),(0.51,0.68),(0.667,0.62),(0.80,0.79),(0.88,0.43),(0.71,0.23),(0.565,0.34),(0.396,0.17),(0.33,0.79),(0.155,0.74)]
        let q = points[k%13]
        return CGPoint(x:(k/13%2 == 1 ? 1-q.0:q.0)*w,y:q.1*h)
    }
}
// Each bubble opens at the full size of its line and the words fill it in, so
// nothing changes width while you read. A new one pushes the stack up.
private struct MessagesScene:View {
    let data:SceneData
    let seek:(Int)->Void
    var body:some View {
        let line = data.current.line
        let recent = (0...line).reversed().lazy.filter{!data.score.ranges[$0].isEmpty}.prefix(5)
        let shown = Array(recent.reversed())
        VStack(spacing:12*data.unit) {
            ForEach(shown,id:\.self) { n in
                Message(data:data,n:n,age:shown.count-1-(shown.firstIndex(of:n) ?? 0)).onTapGesture {seek(n)}
            }
        }
        .frame(width:data.w*0.76).padding(.bottom,data.h*0.22)
        .frame(width:data.w,height:data.h,alignment:.bottom)
    }
}
private struct Message:View {
    let data:SceneData
    let n:Int,age:Int
    var words:Text {
        let r = data.score.ranges[n]
        let right = n%2 == 1
        return r.reduce(Text("")) { text,k in
            let ink = right ? Color.white:data.accent
            return text+Text((k == r.lowerBound ? "":" ")+data.score.words[k].text).foregroundColor(ink.opacity(k<=data.i ? 1:0))
        }
    }
    var body:some View {
        let u:CGFloat = data.unit
        let right:Bool = n%2 == 1
        let fill:Color = right ? Color(red:0.11,green:0.42,blue:0.92):Color(white:0.145)
        let large:CGFloat = 32*u, small:CGFloat = 8*u
        let shape = UnevenRoundedRectangle(topLeadingRadius:large,bottomLeadingRadius:right ? large:small,bottomTrailingRadius:right ? small:large,topTrailingRadius:large,style:.continuous)
        let anchor:UnitPoint = right ? .bottomTrailing:.bottomLeading
        words.contentTransition(.interpolate).font(.system(size:34*u,weight:.medium))
            .lineLimit(2).minimumScaleFactor(0.62).fixedSize(horizontal:false,vertical:true)
            .padding(.horizontal,26*u).padding(.vertical,15*u)
            .background(fill,in:shape)
            .frame(maxWidth:data.w*0.66,alignment:right ? .trailing:.leading)
            .frame(maxWidth:.infinity,alignment:right ? .trailing:.leading)
            .opacity(age>=4 ? 0:1-Double(age)*0.2)
            .transition(.asymmetric(insertion:.scale(scale:0.5,anchor:anchor).combined(with:.opacity),removal:.opacity))
    }
}
struct Spark:Shape {
    func path(in r:CGRect)->Path {
        var p = Path()
        p.move(to:CGPoint(x:r.midX,y:r.minY))
        for point in [CGPoint(x:r.maxX,y:r.midY),CGPoint(x:r.midX,y:r.maxY),CGPoint(x:r.minX,y:r.midY),CGPoint(x:r.midX,y:r.minY)] {
            p.addQuadCurve(to:point,control:CGPoint(x:r.midX,y:r.midY))
        }
        return p
    }
}
struct PerformancePage:View {
    @ObservedObject var p:Player
    @ObservedObject var mood:Mood
    let w:CGFloat,h:CGFloat,s:CGFloat
    let focus:Bool
    var body:some View {
        let art = mood.processed ?? p.artwork ?? dusk
        let visual = mood.poster
        ZStack {
            if visual {
                ArtField(image:art,blur:p.blur,width:w,height:h,expanded:true)
                if p.lyricMode == .rush && mood.finish == .original {
                    Image(nsImage:p.blur).resizable().scaledToFill().frame(width:w,height:h).clipped().opacity(0.58)
                }
                Color.black.opacity(mood.shade)
                LinearGradient(colors:[.black.opacity(0.32),.black.opacity(0.07),.black.opacity(0.72)],startPoint:.top,endPoint:.bottom)
            } else {
                Color(white:0.019)
            }
            if !p.overlayShowing {
                WordStage(p:p,mode:p.lyricMode).frame(width:w*(focus ? 1:0.95),height:max(1,h-(focus ? 12:176)*s)).offset(y:focus ? 0:-24*s)
                if p.lyricMode == .rush && focus {
                    Text(Date(),style:.time).font(.system(size:53*s,weight:.light,design:.serif))
                        .foregroundStyle(Color.white.opacity(0.82)).position(x:w/2,y:h*0.128)
                }
            }
        }.frame(width:w,height:h)
    }
}
