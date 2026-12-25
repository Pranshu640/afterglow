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
                            case .rush,.lens:
                                ZStack {
                                    if mode == .rush && !reduced {
                                        Trails(speed:scene.speed).opacity(gap ? 0.36:0.82)
                                    }
                                    Flight(scene:scene,lens:mode == .lens).id(p.scoreVersion)
                                }.frame(width:w,height:h).contentShape(Rectangle()).accessibilityElement()
                                .accessibilityLabel(scene.current.text)
                            case .chat: MessagesScene(data:scene)
                            case .stars: Sky(data:scene).id(p.scoreVersion).contentShape(Rectangle()).accessibilityElement().accessibilityLabel(scene.current.text)
                            case .poster: Poster(data:scene)
                            case .video: VideoWords(data:scene)
                            case .flow: EmptyView()
                            }
                        }.frame(width:w,height:h)
                        .transition(.opacity.combined(with:.scale(scale:1.08)))
                        .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                            guard !overlay, p.track.seekable else {return}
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
                            } else if mode == .chat {
                                let line = max(0,score.words[index].line-Int(max(0,(h*0.76-tap.location.y)/(h*0.18)).rounded()))
                                p.seek(p.lines[line].time-p.delay);return
                            }
                            p.seek(score.words[target].start-p.delay)
                        })
                }
            }.frame(width:w,height:h).clipped()
        }.task(id:marker) {
            guard !score.words.isEmpty else {return}
            var initial = true
            while !Task.isCancelled {
                let t = track.position()+marker.delay
                let frame = score.frame(at:t)
                let k = frame.index
                let speed = max(slowest,track.rate)
                let snap = (initial && (active < 0 || k < active || abs(t-score.words[max(0,k)].start)>0.12)) || reduced || !track.playing || abs(k-active)>1
                let d = frame.duration/speed
                let anim:Animation
                if frame.interlude {anim = .easeInOut(duration:0.46/speed)}
                else if mode == .rush || mode == .lens {anim = .spring(duration:d,bounce:0)}
                else if mode == .poster || mode == .chat {anim = .spring(duration:d*1.06,bounce:0.24)}
                else {anim = .smooth(duration:d)}
                withAnimation(snap ? nil:anim) {active = k;gap = frame.interlude}
                initial = false
                guard track.playing,track.rate>0 else {return}
                let wake = frame.wake
                guard wake.isFinite,wake>t,track.duration<=0 || wake-marker.delay<=track.duration else {return}
                do {try await Task.sleep(for:.seconds(max(0.008,(wake-t)/speed)))} catch {return}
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
private struct MessagesScene:View {
    let data:SceneData
    var body:some View {
        let line = data.current.line
        let recent = (0...line).reversed().lazy.filter{!data.score.ranges[$0].isEmpty}.prefix(5)
        let indices = Array(recent.reversed())
        return ZStack {
            ForEach(indices,id:\.self) { n in
                Message(data:data,n:n,idx:indices.count-1-(indices.firstIndex(of:n) ?? 0))
            }
        }
    }
}
private struct Message:View {
    let data:SceneData
    let n:Int,idx:Int
    var shown:String {
        let r = data.score.ranges[n]
        let end:Int = data.current.line == n ? data.i+1:r.upperBound
        return data.score.words[r.lowerBound..<end].map(\.text).joined(separator:" ")
    }
    var body:some View {
        let u:CGFloat = data.unit
        let right:Bool = n % 2 == 1
        let fill:Color = right ? Color(red:0.11,green:0.42,blue:0.92):Color(white:0.145)
        let large:CGFloat = 26*u, small:CGFloat = 5*u
        let shape = UnevenRoundedRectangle(topLeadingRadius:large,bottomLeadingRadius:right ? large:small,bottomTrailingRadius:right ? small:large,topTrailingRadius:large,style:.continuous)
        let align:Alignment = right ? .trailing:.leading
        let anchor:UnitPoint = right ? .bottomTrailing:.bottomLeading
        let alpha:Double = idx>=4 ? 0:(idx == 0 ? 1:0.84-Double(idx)*0.12)
        let y:CGFloat = data.h*(0.76-0.18*CGFloat(idx))
        let label = Text(shown).contentTransition(.identity).font(.system(size:27*u,weight:.medium,design:.rounded))
            .lineLimit(2).minimumScaleFactor(0.62)
            .foregroundColor(right ? Color.white:data.accent)
            .padding(.horizontal,21*u).padding(.vertical,12*u)
            .background(fill,in:shape)
        return label.frame(maxWidth:data.w*0.50,alignment:align)
            .frame(width:data.w*0.63,alignment:align)
            .position(x:data.w*0.5,y:y).opacity(alpha)
            .transition(.asymmetric(insertion:.move(edge:.bottom).combined(with:.scale(scale:0.72,anchor:anchor)).combined(with:.opacity),removal:.opacity))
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
private struct Poster:View {
    let data:SceneData
    var body:some View {
        let d = data
        let begin = d.i-(d.current.ordinal%4)
        ZStack {
            ForEach(begin...d.i,id:\.self) { k in
                let slot = k-begin
                let hot = k==d.i
                let size = d.size(k,[118.0,149.0,132.0,137.0][slot]*d.unit,d.w*0.72)
                let x = [0.41,0.59,0.40,0.55][slot]
                Text(d.text(k).uppercased()).font(.system(size:size*0.84,weight:.black,design:slot%2==0 ? .default:.serif))
                    .italic(slot%2==1).tracking(-0.048*size)
                    .foregroundStyle(hot ? Color(nsColor:d.inks[k%2]):Color.white.opacity(0.68))
                    .fixedSize()
                    .overlay(alignment:.topTrailing) {
                        if hot && slot%2==1 {
                            Spark().fill(d.accent).frame(width:size*0.25,height:size*0.25)
                                .offset(x:size*0.20,y:size*0.04).transition(.scale)
                        }
                    }
                    .scaleEffect(hot ? 1:0.8)
                    .rotationEffect(.degrees([ -5.0,2,-2,4 ][slot]))
                    .position(x:d.w*x,y:d.h*(0.5+Double(slot)*0.21-Double(d.i-begin)*0.105))
                    .transition(.asymmetric(insertion:.offset(x:(slot%2 == 0 ? -1:1)*d.w*0.13,y:d.h*0.06).combined(with:.scale(scale:0.55)).combined(with:.opacity),removal:.scale(scale:1.24).combined(with:.opacity)))
            }
        }
    }
}
private struct VideoWords:View {
    let data:SceneData
    var body:some View {
        let d = data
        let start = d.i-d.current.ordinal%3
        VStack(spacing:-3*d.unit) {
            ForEach(start...d.i,id:\.self) { k in
                let size = d.size(k,124*d.unit,d.w*0.72)
                Text(d.text(k).uppercased()).font(.system(size:size*0.90,weight:.black))
                    .tracking(-0.03*size).foregroundStyle(k == d.i ? d.accent:Color.white)
                    .lineLimit(1).minimumScaleFactor(0.55)
                    .shadow(color:.black.opacity(0.86),radius:5,y:3)
                    .shadow(color:.black.opacity(0.58),radius:18,y:2)
                    .scaleEffect(k == d.i ? 1:0.82)
                    .transition(.offset(y:18).combined(with:.scale(scale:0.86)).combined(with:.opacity))
            }
        }.frame(maxWidth:d.w*0.85)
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
