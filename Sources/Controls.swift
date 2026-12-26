import SwiftUI
typealias ViewState<T> = SwiftUI.State<T>

struct Glyph: View {
    var icon:String, label:String, size:CGFloat, box:CGFloat, glass:Bool, active:Bool
    var action:()->Void
    @ViewState private var hover = false
    init(_ name:String,_ label:String,_ size:CGFloat = 16,_ box:CGFloat = 36,glass:Bool = false,active:Bool = false, action:@escaping ()->Void) {
        self.icon = name;self.label = label;self.size = size;self.box = box;self.glass = glass;self.active = active;self.action = action
    }
    var body:some View {
        Button(action:action) {
            Image(systemName:icon).font(.system(size:size,weight:.semibold)).foregroundStyle(active ? .black : .white)
                .frame(width:box,height:box).contentShape(Circle())
                .background(.white.opacity(active ? 0.92 : hover ? 0.23 : glass ? 0.13 : 0),in:RoundedRectangle(cornerRadius:6))
        }.buttonStyle(.plain).onHover { hover = $0 }.animation(.easeOut(duration:0.16),value:hover)
            .help(label).accessibilityLabel(label)
    }
}
struct Bar: View {
    var value:Double
    var height:CGFloat
    var enabled:Bool
    var label:String
    var change:(Double)->Void = {_ in}
    var commit:(Double)->Void
    @ViewState private var hover = false
    @ViewState private var drag:Double?
    var body:some View {
        GeometryReader { g in
            let width = max(1,g.size.width)
            let x = min(1,max(0,drag ?? value)) * width
            let focus = enabled && (hover || drag != nil)
            ZStack(alignment:.leading) {
                Capsule().fill(.white.opacity(0.26)).frame(height:focus ? height+2:height)
                Capsule().fill(.white.opacity(focus ? 1:0.88)).frame(width:x,height:focus ? height+2:height)
                Circle().fill(.white).frame(width:12,height:12).offset(x:x-6).opacity(focus ? 1:0)
            }.frame(height:focus ? height+2:height)
            .frame(maxHeight:.infinity).contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance:0).onChanged { e in
                guard enabled else {return}
                let v = min(1,max(0,e.location.x/width));drag = v;change(v)
            }.onEnded { e in
                if enabled {commit(min(1,max(0,e.location.x/width)))}
                drag = nil
            }).onHover {hover = $0}
            .animation(.easeOut(duration:0.15),value:focus)
        }.frame(height:19).accessibilityElement().accessibilityLabel(label)
        .accessibilityValue("\(Int(min(1,max(0,value))*100))%")
        .accessibilityAdjustableAction { d in if enabled {commit(min(1,max(0,value+(d == .increment ? 0.05 : -0.05))))} }
    }
}
struct Timeline: View {
    @ObservedObject var p:Player
    var scale:CGFloat = 1
    var compact = false
    @ViewState private var scrub:Double?
    var body:some View {
        TimelineView(.periodic(from:.now,by:p.track.playing ? 0.5:60)) { tick in
            let duration = p.track.duration
            let time = scrub ?? p.track.position(tick.date)
            VStack(spacing:0) {
                Bar(value:duration > 0 ? time/duration : 0,height:compact ? 2.6:4*scale,enabled:p.track.seekable,label:"Seek",change:{scrub = $0*duration}) { v in
                    scrub = nil;p.seek(v*duration)
                }
                if !compact {
                    HStack {
                        Text(clockText(time))
                        Spacer()
                        Text(duration > 0 ? "−"+clockText(duration-time) : "LIVE")
                    }.font(.system(size:12*scale,weight:.semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.74))
                }
            }
        }.onChange(of:p.track.id) {scrub = nil}
    }
}
struct Volume: View {
    @ObservedObject var audio:Sound
    var scale:CGFloat = 1
    var body:some View {
        HStack(spacing:9*scale) {
            Glyph(audio.muted ? "speaker.slash.fill":"speaker.fill",audio.muted ? "Unmute":"Mute",12*scale,24*scale) {audio.mute(!audio.muted)}
            Bar(value:audio.muted ? 0 : audio.volume,height:3.5*scale,enabled:audio.adjustable,label:"System volume",change:audio.change,commit:audio.change)
            Image(systemName:"speaker.wave.3.fill").font(.system(size:12*scale)).frame(width:22*scale)
        }.opacity(audio.adjustable ? 0.85:0.38).disabled(!audio.adjustable)
        .help(audio.adjustable ? audio.name:"Use the volume controls on \(audio.name)")
    }
}
struct Devices: View {
    @ObservedObject var sound:Sound
    var body:some View {
        Menu {
            Text("Sound Output")
            ForEach(sound.devices) { d in
                Button {sound.select(d.id)} label: {
                    if d.id == sound.device {Label(d.name,systemImage:"checkmark")} else {Text(d.name)}
                }
            }
        } label: {
            Image(systemName:"airplayaudio").font(.system(size:16,weight:.medium)).frame(width:32,height:32)
        }.menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain).fixedSize().help("Output · \(sound.name)")
    }
}
struct More: View {
    @ObservedObject var p:Player
    var side:CGFloat
    var named = false
    var body:some View {
        Menu {
            if p.track.present {
                Button("Open \(p.source)",action:p.openSource)
                if p.track.shuffle != nil || p.track.commands?.contains(6) == true {
                    Button((p.track.shuffle ?? 1) > 1 ? "Disable Shuffle":"Shuffle") {
                        if let mode = p.track.shuffle {p.command(["shuffle",mode > 1 ? "1":"3"])} else {p.send(6)}
                    }
                }
                if p.track.repeatMode != nil || p.track.commands?.contains(7) == true {
                    Button(p.track.repeatMode == 3 ? "Repeat One" : p.track.repeatMode == 2 ? "Repeat Off" : "Repeat All") {
                        if let mode = p.track.repeatMode {p.command(["repeat",mode == 3 ? "2":mode == 2 ? "1":"3"])} else {p.send(7)}
                    }
                }
                Button("Copy Track Info") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString([p.track.title,p.track.artist].filter{!$0.isEmpty}.joined(separator:" — "),forType:.string)
                }
                Divider()
                Toggle("Online Lyrics for \(p.source)",isOn:Binding(get:{p.granted},set:{_ in p.toggleLyrics()}))
                Button("Load Timed Lyrics…",action:p.file)
                if p.imported {Button("Remove Imported Lyrics",action:p.clearFile)}
                if Follower.supported {
                    Toggle("Match Lyrics to the Singer",isOn:Binding(get:{p.follower.enabled},set:p.matchSinger))
                    if p.follower.enabled && !p.lines.isEmpty {
                        if !p.follower.status.isEmpty {Text(p.follower.status)}
                        if p.follower.locked {Button("Listen Again to This Song",action:p.listenAgain)}
                    }
                }
                if !p.lines.isEmpty {
                    Menu("Lyrics Timing · \(p.timing.label)") {
                        Text("For this song")
                        Button("0.1 s Earlier    ⌘[") {p.adjustTiming(1)}
                        Button("0.1 s Later      ⌘]") {p.adjustTiming(-1)}
                        Button("0.5 s Earlier") {p.adjustTiming(5)}
                        Button("0.5 s Later") {p.adjustTiming(-5)}
                        Divider()
                        Button("Reset This Song    ⌘0") {p.adjustTiming(0)}
                    }
                }
            }
            Menu("Cover Art") {
                Text(p.resolution)
                Toggle("Find HD Covers on Apple Music",isOn:Binding(get:{p.highResolution},set:p.setQuality))
                if let url = p.albumURL {
                    Button("View Album in Apple Music") { NSWorkspace.shared.open(url) }
                }
            }
            Menu("Favorites") {
                if p.saved.isEmpty {Text("Star a track to save it here")}
                ForEach(p.saved,id:\.self) { item in
                    let text = item.components(separatedBy:"\u{1F}").dropFirst().joined(separator:" — ")
                    Menu(text) {
                        Button("Copy Title and Artist") {NSPasteboard.general.clearContents();NSPasteboard.general.setString(text,forType:.string)}
                        Button("Remove") {p.saved.removeAll{$0 == item}}
                    }
                }
            }
            Divider()
            Button("Float Player",action:p.floatPlayer)
            Toggle("Show Controls on Lock Screen",isOn:$p.lockEnabled)
            Button("Reconnect to Now Playing",action:p.start)
            Button("Quit Afterglow") {NSApp.terminate(nil)}
        } label: {
            if named {
                Text("Settings").font(.system(size:side*0.34,weight:.semibold)).padding(.horizontal,side*0.45).frame(height:side).background(.white.opacity(0.1),in:RoundedRectangle(cornerRadius:8))
            } else {
                Image(systemName:"ellipsis").font(.system(size:side*0.44,weight:.medium)).frame(width:side,height:side)
            }
        }.menuStyle(.button).menuIndicator(.hidden).buttonStyle(.plain).fixedSize().accessibilityLabel("Settings").help("Settings")
    }
}
struct Transport:View {
    @ObservedObject var p:Player
    var s:CGFloat
    var compact = false
    func skip(_ forward:Bool) -> some View {
        let native = p.track.allows(forward ? 4:5)
        let allowed = native || p.track.seekable || p.track.allows(forward ? 13:12)
        let name = native ? (forward ? "forward.fill":"backward.fill") : (forward ? "goforward.15":"gobackward.15")
        return Glyph(name,native ? (forward ? "Next":"Previous") : (forward ? "Forward 15 seconds":"Back 15 seconds"),(native ? 25:22)*s,50*s) {p.skip(forward)}
        .disabled(!allowed).opacity(allowed ? 1:0.34)
    }
    var body:some View {
        let t = p.track
        let shuffle = t.shuffle != nil || t.commands?.contains(6) == true
        let loop = t.repeatMode != nil || t.commands?.contains(7) == true
        HStack(spacing:0) {
            if !compact {
                Glyph("shuffle",shuffle ? "Shuffle":"Shuffle unavailable",18*s,33*s,active:(t.shuffle ?? 0)>1) {
                    if t.shuffle != nil {p.command(["shuffle", (t.shuffle ?? 1)>1 ? "1":"3"])} else {p.send(6)}
                }.opacity(shuffle ? 0.82:0).disabled(!shuffle)
                Spacer(minLength:3)
            }
            skip(false)
            Spacer().frame(width:compact ? 3:26*s)
            Glyph(t.playing ? "pause.fill":"play.fill",t.playing ? "Pause":"Play",33*s,60*s,action:p.playPause)
                .disabled(!(t.allows(2) || t.allows(t.playing ? 1:0)))
            Spacer().frame(width:compact ? 3:26*s)
            skip(true)
            if !compact {
                Spacer(minLength:3)
                Glyph(t.repeatMode == 2 ? "repeat.1":"repeat",loop ? "Repeat":"Repeat unavailable",18*s,33*s,active:(t.repeatMode ?? 0)>1) {
                    if let mode = t.repeatMode {p.command(["repeat",mode == 3 ? "2":mode == 2 ? "1":"3"])} else {p.send(7)}
                }.opacity(loop ? 0.82:0).disabled(!loop)
            }
        }
    }
}
