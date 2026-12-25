import SwiftUI

let dusk = NSImage(contentsOf:Bundle.main.url(forResource:"Dusk",withExtension:"jpg")!)!
struct Backdrop:View {
    let art:NSImage, blur:NSImage, wide:Bool
    var centered = false
    var body:some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let image = Image(nsImage:art).resizable().scaledToFill()
            ZStack(alignment:.leading) {
                Image(nsImage:blur).resizable().scaledToFill().frame(width:w,height:h).clipped()
                Color.black.opacity(0.38)
                let width = centered ? w : w*0.59
                if !wide || centered {
                image.frame(width:width,height:h).clipped()
                    .mask(LinearGradient(stops:[.init(color:.white,location:0),.init(color:.white,location:centered ? 1:0.59),.init(color:centered ? .white:.clear,location:1)],startPoint:.leading,endPoint:.trailing))
                }
                LinearGradient(stops:[.init(color:.black.opacity(0.18),location:0),.init(color:.clear,location:0.23),.init(color:.black.opacity(0.05),location:0.44),.init(color:.black.opacity(0.55),location:0.82),.init(color:.black.opacity(0.64),location:1)],startPoint:.top,endPoint:.bottom)
            }.frame(width:w,height:h).clipped()
        }.allowsHitTesting(false)
    }
}
struct Pill:View {
    var text:String, icon:String
    var bright = false
    var action:()->Void
    @ViewState private var hover = false
    var body:some View {
        Button(action:action) {
            Label(text,systemImage:icon).font(.system(size:14,weight:.semibold)).foregroundStyle(bright ? Color.black:.white)
                .padding(.horizontal,16).frame(height:40).background(.white.opacity(bright ? (hover ? 1:0.92) : (hover ? 0.20:0.10)),in:RoundedRectangle(cornerRadius:8))
        }.buttonStyle(.plain).onHover {hover = $0}
    }
}
struct LyricsPane: View {
    @ObservedObject var p:Player
    var s:CGFloat
    var body:some View {
        switch p.lyrics {
        case .ready:
            if p.lines.isEmpty {
                ScrollView {
                    Text(p.plain).font(.system(size:27*s,weight:.bold)).lineSpacing(10*s).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled).padding(.vertical,36)
                }.scrollIndicators(.hidden).mask(fade)
            } else { TimedText(p:p,s:s).id(p.track.id) }
        case .instrumental: EmptyView()
        case .loading:
            HStack(spacing:12) {ProgressView().controlSize(.small);Text("Finding lyrics…").font(.headline)}
        case .off: prompt("Live Lyrics","Follow along with the music. Send titles and artists from \(p.source) to LRCLIB to find synced lyrics.",false)
        case .error(let reason): prompt(reason,"Try again or choose a timed lyrics file for this track.",true)
        }
    }
    func prompt(_ title:String,_ body:String,_ retry:Bool) -> some View {
        VStack(alignment:.leading,spacing:0) {
            Image(systemName:"quote.bubble.fill").font(.system(size:32*s)).padding(.bottom,20*s)
            Text(title).font(.system(size:32*s,weight:.semibold))
            Text(body).font(.system(size:16*s,weight:.regular)).foregroundStyle(.white.opacity(0.72)).lineSpacing(4).fixedSize(horizontal:false,vertical:true).padding(.top,8*s)
            HStack(spacing:9) {
                Pill(text:retry ? "Retry":"Enable Lyrics",icon:retry ? "arrow.clockwise":"waveform",bright:true) {
                    if retry {p.loadLyrics()} else {p.toggleLyrics()}
                }
                Pill(text:"Open LRC",icon:"folder",action:p.file)
            }.padding(.top,25*s)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}
var fade:LinearGradient {
    LinearGradient(stops:[.init(color:.clear,location:0),.init(color:.white,location:0.06),.init(color:.white,location:0.78),.init(color:.clear,location:1)],startPoint:.top,endPoint:.bottom)
}
struct TimedText:View {
    @ObservedObject var p:Player
    var s:CGFloat
    @ViewState private var active = -1
    @ViewState private var hover:Int?
    @ViewState private var scrolling = false
    @ViewState private var resume:Task<Void,Never>?
    @Environment(\.accessibilityReduceMotion) private var reduced
    func current() -> Int {
        let t = p.track.position()+p.delay
        return p.lines.lastIndex(where:{$0.time <= t && !Score.isBreak($0.text)}) ?? -1
    }
    func follow(_ proxy:ScrollViewProxy,_ animated:Bool) {
        withAnimation(animated && !reduced ? .spring(duration:0.58*motionScale,bounce:0.08) : nil) {
            proxy.scrollTo(max(0,active),anchor:UnitPoint(x:0,y:0.30))
        }
    }
    var body:some View {
        GeometryReader { g in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment:.leading,spacing:0) {
                        Color.clear.frame(height:g.size.height*0.30)
                        ForEach(p.lines.indices,id:\.self) { i in
                            let line = p.lines[i]
                            let focused = i == active || i == hover
                            Button {
                                p.seek(line.time-p.delay);scrolling = false;active = i;follow(proxy,true)
                            } label: {
                                KaraokeLine(line:line,next:i+1 < p.lines.count ? p.lines[i+1].time : (p.track.duration > 0 ? p.track.duration:line.time+4),
                                            track:p.track,offset:p.delay,active:i == active,hover:i == hover,scrolling:scrolling,distance:abs(i-active),scale:s)
                                    .font(.system(size:32*s,weight:.semibold))
                                    .multilineTextAlignment(.leading).lineSpacing(4*s)
                                    .fixedSize(horizontal:false,vertical:true)
                                    .frame(maxWidth:.infinity,alignment:.leading).padding(.vertical,12*s)
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain).disabled(!p.track.seekable).id(i)
                            .onHover {on in if on {hover = i} else if hover == i {hover = nil}}
                            .animation(.easeInOut(duration:0.28*motionScale),value:focused)
                        }
                        Color.clear.frame(height:g.size.height*0.68)
                    }
                }.scrollIndicators(.hidden).mask(fade)
                .onAppear {active = current();DispatchQueue.main.async {follow(proxy,false)}}
                .task(id:PlaybackMarker(stamp:p.track.timestamp,elapsed:p.track.elapsed,rate:p.track.rate,playing:p.track.playing,delay:p.delay,version:p.scoreVersion)) {
                    while !Task.isCancelled {
                        let position = p.track.position()+p.delay
                        let i = current()
                        if i != active {active = i;if !scrolling {follow(proxy,true)}}
                        guard p.track.playing,p.track.rate>0 else {return}
                        let wake = p.lines.dropFirst(i+1).first(where:{$0.time>position && !Score.isBreak($0.text)})?.time ?? Double.infinity
                        guard wake.isFinite else {return}
                        let delta = wake-position
                        guard p.track.duration<=0 || p.track.position()<p.track.duration else {return}
                        do {try await Task.sleep(for:.seconds(max(0.01,delta/p.track.rate)))} catch {return}
                    }
                }
                .onScrollPhaseChange { _,phase in
                    if phase == .interacting || phase == .tracking {resume?.cancel();scrolling = true}
                    if phase == .idle && scrolling {
                        resume?.cancel()
                        resume = Task { @MainActor in
                            try? await Task.sleep(for:.seconds(4))
                            if !Task.isCancelled {scrolling = false;follow(proxy,true)}
                        }
                    }
                }
                .onDisappear {resume?.cancel()}
                .overlay(alignment:.bottom) {
                    if scrolling {Pill(text:"Follow",icon:"waveform") {scrolling = false;follow(proxy,true)}}
                }
            }
        }
    }
}
struct QueuePane:View {
    @ObservedObject var p:Player
    var s:CGFloat
    var body:some View {
        VStack(alignment:.leading,spacing:16*s) {
            HStack {
                Text("Playing Next").font(.system(size:28*s,weight:.semibold))
                Spacer()
                Glyph("arrow.clockwise","Refresh queue",14*s,30*s,glass:true,action:p.loadQueue)
            }
            HStack(spacing:16*s) {
                Sleeve(art:p.artwork ?? dusk,maxW:54*s,maxH:54*s)
                VStack(alignment:.leading,spacing:4) {
                    Text(p.track.title).bold().lineLimit(1)
                    Text(p.track.artist).opacity(0.67).lineLimit(1)
                }.font(.system(size:16*s))
                Spacer()
                Image(systemName:p.track.playing ? "waveform":"pause.fill")
            }
            Divider()
            if let n = p.track.total,let i = p.track.index,n>0 && i>=0 && i<n {Text("Track \(i+1) of \(n)").opacity(0.7)}
            if p.fetchingQueue {ProgressView().controlSize(.small)}
            else if p.upcoming.isEmpty {
                Text("\(p.source) hasn’t shared its queue").font(.system(size:16*s,weight:.regular)).opacity(0.72)
                Pill(text:"Open \(p.source)",icon:"arrow.up.right",action:p.openSource)
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment:.leading,spacing:20*s) {
                        ForEach(p.upcoming.indices,id:\.self) { i in
                            HStack(spacing:16) {
                                Text("\(i+1)").monospacedDigit().opacity(0.48)
                                VStack(alignment:.leading,spacing:3) {
                                    Text(p.upcoming[i].title).bold()
                                    Text(p.upcoming[i].artist).opacity(0.64)
                                }.lineLimit(1)
                            }.frame(maxWidth:.infinity,alignment:.leading)
                        }
                    }.font(.system(size:16*s))
                }.scrollIndicators(.hidden)
            }
        }.padding(.top,16*s)
    }
}
struct Launch:View {
    @ObservedObject var p:Player
    var s:CGFloat
    var body:some View {
        VStack(alignment:.leading,spacing:16*s) {
            Text(p.connected ? "Choose a player":"Connection lost").font(.system(size:28*s,weight:.semibold))
            Text(p.connected ? "Play a track here or in a browser tab that shares Now Playing." : "Reconnect to your Mac’s Now Playing session.")
                .font(.system(size:16*s,weight:.regular)).lineSpacing(4).foregroundStyle(.white.opacity(0.76)).fixedSize(horizontal:false,vertical:true).padding(.bottom,8*s)
            if p.connected {
                launch("YouTube Music","play.circle.fill",.red,"https://music.youtube.com")
                launch("Apple Music","music.note",.pink,"https://music.apple.com","com.apple.Music")
                launch("Spotify","waveform",.green,"https://open.spotify.com","com.spotify.client")
            } else {Pill(text:"Reconnect",icon:"arrow.clockwise",bright:true,action:p.start)}
        }.frame(maxWidth:420,alignment:.leading)
    }
    func launch(_ name:String,_ icon:String,_ tint:Color,_ url:String,_ bundle:String = "") -> some View {
        let app = bundle.isEmpty ? nil:NSWorkspace.shared.urlForApplication(withBundleIdentifier:bundle)
        return Button {
            NSWorkspace.shared.open(app ?? URL(string:url)!)
        } label: {
            HStack(spacing:12*s) {
                if let app {
                    Image(nsImage:NSWorkspace.shared.icon(forFile:app.path)).resizable().frame(width:36*s,height:36*s)
                } else {
                    Image(systemName:icon).font(.system(size:20*s,weight:.bold)).foregroundStyle(.white).frame(width:30*s,height:30*s).background(tint,in:Circle()).padding(3*s)
                }
                Text(name).font(.system(size:16*s,weight:.semibold))
                Spacer()
                Image(systemName:"arrow.up.right").opacity(0.62)
            }.padding(.horizontal,16*s).frame(height:56*s).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:8*s))
        }.buttonStyle(.plain)
    }
}

// Only the defocused color field fills the window. Artwork stays inside its
// available pixel budget even when a window moves to a Retina display.
struct Sleeve:View {
    let art:NSImage
    let maxW:CGFloat, maxH:CGFloat
    @Environment(\.displayScale) var displayScale
    var body:some View {
        let pixels = pixelSize(art)
        let factor = min(1/max(1,displayScale),maxW/max(1,pixels.width),maxH/max(1,pixels.height))
        let width = pixels.width*factor, height = pixels.height*factor
        let corners = RoundedRectangle(cornerRadius:min(12,min(width,height)*0.04),style:.continuous)
        Image(nsImage:art).resizable().interpolation(.high)
            .frame(width:width,height:height)
            .clipShape(corners)
            .overlay(corners.strokeBorder(.white.opacity(0.13),lineWidth:0.8))
            .shadow(color:.black.opacity(0.3),radius:min(32,width*0.075),y:min(18,width*0.045))
            .accessibilityLabel("Album art")
    }
}
struct Duo:View {
    @ObservedObject var p:Player
    @ObservedObject var mood:Mood
    let w:CGFloat,h:CGFloat,s:CGFloat
    @Environment(\.displayScale) var scale
    var body:some View {
        let art = mood.processed ?? p.artwork ?? dusk
        let left = w*0.36
        let room = max(96,h-224*s)
        ZStack {
            if p.page == .lyrics {
                if mood.poster {
                    ArtField(image:art,blur:p.blur,width:w,height:h,expanded:true)
                    Color.black.opacity(mood.shade)
                } else {Color(white:0.019)}
            } else {
                Image(nsImage:p.blur).resizable().scaledToFill().frame(width:w,height:h).clipped()
            }
            LinearGradient(colors:[.black.opacity(0.38),.black.opacity(0.61),.black.opacity(0.77)],startPoint:.topLeading,endPoint:.bottomTrailing)
            HStack(spacing:w*0.088) {
                Button {p.select(.artwork)} label:{
                    Sleeve(art:art,maxW:left,maxH:room)
                }.buttonStyle(.plain).help("Expand cover · \(p.resolution)")
                    .frame(width:left)
                if p.page == .queue || p.lyrics != .instrumental {
                    Group {
                        if p.page == .queue {QueuePane(p:p,s:s)}
                        else {LyricsPane(p:p,s:s)}
                    }.frame(width:0.405*w,height:h-184*s)
                }
            }.offset(y:-24*s)
        }
    }
}
struct Stage:View {
    @ViewState private var watching = false
    @ViewState private var fadeJob:DispatchWorkItem?
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    private func reveal() {
        fadeJob?.cancel()
        if watching {watching = false}
        guard p.track.playing, p.page == .lyrics, p.timed, p.lyricMode != .flow, !voiceOver else {return}
        let job = DispatchWorkItem { watching = true }
        fadeJob = job
        DispatchQueue.main.asyncAfter(deadline:.now()+focusDelay*motionScale,execute:job)
    }
    @ObservedObject var p:Player
    @ObservedObject var mood:Mood
    @Environment(\.accessibilityReduceMotion) var reduced
    var body:some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height, s = max(0.72,min(1.52,min(w/1100,h/710)))
            let focus = !p.adjusting && watching && p.track.playing && p.page == .lyrics && p.timed && p.lyricMode != .flow && !voiceOver
            let split = p.page == .lyrics || p.page == .queue
            ZStack {
                Color.black
                if p.track.present {
                    if p.page == .lyrics && p.timed && p.lyricMode != .flow {
                        PerformancePage(p:p,mood:mood,w:w,h:h,s:s,focus:focus)
                    } else if split {
                        Duo(p:p,mood:mood,w:w,h:h,s:s)
                            .transition(.opacity.combined(with:.scale(scale:0.965)))
                    } else {
                        ArtPlayer(p:p,mood:mood,w:w,h:h,s:s)
                            .transition(.opacity.combined(with:.scale(scale:1.035)))
                    }
                    if !focus {
                        VStack(spacing:0) {
                            PlayerHeader(p:p,mood:mood,s:s)
                                .background(LinearGradient(colors:[.black.opacity(0.52),.clear],startPoint:.top,endPoint:.bottom).padding(.bottom,-40*s).allowsHitTesting(false))
                            Spacer()
                            PlayerBar(p:p,mood:mood,s:s)
                                .background(LinearGradient(colors:[.clear,.black.opacity(0.70),.black.opacity(0.83)],startPoint:.top,endPoint:.bottom).padding(.top,-88*s).allowsHitTesting(false))
                        }.transition(.opacity)
                    }
                } else {
                    Backdrop(art:dusk,blur:duskBlur,wide:false)
                    HStack {
                        VStack(alignment:.leading,spacing:10*s) {
                            Image(systemName:"waveform").font(.system(size:34*s,weight:.semibold))
                            Text("Afterglow").font(.system(size:48*s,weight:.semibold)).tracking(-1*s)
                            Text("Waiting for playback").font(.system(size:19*s,weight:.medium)).opacity(0.74)
                        }.frame(maxHeight:.infinity,alignment:.bottomLeading).padding(.bottom,h*0.16)
                        Spacer()
                        Launch(p:p,s:s).frame(width:w*0.39)
                    }.padding(.horizontal,w*0.073)
                    VStack {Spacer();More(p:p,side:40*s,named:true)}.padding(.bottom,20*s)
                }
                if !p.toast.isEmpty {
                    VStack {
                        Text(p.toast).font(.body).padding(.horizontal,16).frame(height:40).background(Color(white:0.13),in:RoundedRectangle(cornerRadius:8))
                        Spacer()
                    }.padding(.top,30*s)
                }
                Halo(mood:mood,playing:p.track.playing).allowsHitTesting(false)
            }.frame(width:w,height:h).clipped()
            .onContinuousHover { phase in
                if case .active = phase, p.page == .lyrics && p.lyricMode != .flow {reveal()}
            }
            .onChange(of:p.page,initial:true) {reveal()}
            .onChange(of:p.track.playing) {reveal()}
            .onChange(of:p.lyricMode) {reveal()}
            .onChange(of:p.scoreVersion) {reveal()}
            .onChange(of:p.overlayShowing) {reveal()}
            .onChange(of:p.adjusting) {reveal()}
            .onDisappear {fadeJob?.cancel()}
            .animation(reduced ? nil:.easeInOut(duration:0.34*motionScale),value:focus)
            .animation(reduced ? nil:.smooth(duration:0.41*motionScale),value:split)
            .animation(reduced ? nil:.easeInOut(duration:0.35*motionScale),value:p.track.id)
            .animation(reduced ? nil:.easeInOut(duration:0.33*motionScale),value:ObjectIdentifier(p.blur))
        }.foregroundStyle(.white).preferredColorScheme(.dark).ignoresSafeArea()
    }
}
