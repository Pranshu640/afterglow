import SwiftUI

struct PlayerKey:View {
    let symbol:String,label:String
    let unit:CGFloat
    var size:CGFloat = 16
    var selected = false
    var primary = false
    var quiet = false
    let action:()->Void
    @ViewState private var over = false
    var body:some View {
        let side:CGFloat = (primary ? 48:36)*unit
        Button(action:action) {
            Image(systemName:symbol)
                .font(.system(size:size*unit,weight:.medium))
                .frame(width:side,height:side)
                .foregroundStyle(primary ? Color(white:0.09):Color.white.opacity(selected || over ? 1:quiet ? 0.66:0.86))
                .background {
                    if primary {Circle().fill(Color(white:over ? 1:0.94))}
                    else {RoundedRectangle(cornerRadius:8*unit).fill(.white.opacity(over ? 0.13:0))}
                }
                .overlay(alignment:.bottom) {
                    if selected {
                        RoundedRectangle(cornerRadius:1).fill(.white)
                            .frame(width:16*unit,height:2).offset(y:-2*unit)
                    }
                }.contentShape(Rectangle())
        }.buttonStyle(.plain).help(label).accessibilityLabel(label)
        .onHover {over = $0}.animation(.easeOut(duration:0.14),value:over)
    }
}

struct PlayerBar:View {
    @ObservedObject var p:Player
    @ObservedObject var mood:Mood
    let s:CGFloat
    @ViewState private var volume = false
    var body:some View {
        let track = p.track
        let split = p.page == .lyrics || p.page == .queue
        VStack(spacing:8*s) {
            ProgressLine(p:p,s:s)
            ZStack {
                HStack(spacing:4*s) {
                    HStack(spacing:12*s) {
                        if p.page == .lyrics && p.lyricMode != .flow && p.timed {
                            Button {p.select(.artwork)} label:{
                                Image(nsImage:p.artwork ?? dusk).resizable().scaledToFill()
                                    .frame(width:44*s,height:44*s).clipShape(RoundedRectangle(cornerRadius:6*s))
                            }.buttonStyle(.plain).help("Show cover")
                        }
                        Button(action:p.openSource) {
                            VStack(alignment:.leading,spacing:4*s) {
                                Text(track.title.isEmpty ? p.source:track.title).font(.system(size:16*s,weight:.semibold))
                                Text(track.artist.isEmpty ? p.source:track.artist).font(.system(size:14*s)).foregroundStyle(.white.opacity(0.68))
                            }.lineLimit(1).contentShape(Rectangle())
                        }.buttonStyle(.plain).help("Open \(p.source)")
                        PlayerKey(symbol:p.isSaved ? "star.fill":"star",label:p.isSaved ? "Remove favorite":"Save favorite",unit:s,quiet:!p.isSaved,action:p.star)
                    }.frame(maxWidth:320*s,alignment:.leading)
                    Spacer()
                    PlayerKey(symbol:"speaker.wave.2",label:"Volume and output",unit:s) {volume.toggle()}
                        .popover(isPresented:$volume,arrowEdge:.top) {
                            HStack {Devices(sound:p.sound);Volume(audio:p.sound)}.frame(width:248).padding(16)
                        }
                    PlayerKey(symbol:"quote.bubble",label:"Lyrics",unit:s,selected:p.page == .lyrics) {
                        p.select(p.page == .lyrics ? .artwork:.lyrics)
                    }
                    PlayerKey(symbol:"list.bullet",label:"Playing next",unit:s,selected:p.page == .queue) {
                        p.select(p.page == .queue ? .artwork:.queue)
                    }
                    PlayerKey(symbol:split ? "rectangle.inset.filled":p.page == .album ? "arrow.up.left.and.arrow.down.right":"arrow.down.right.and.arrow.up.left",
                              label:p.page == .artwork ? "Compact cover":"Expand cover",unit:s) {
                        p.select(p.page == .artwork ? .album:.artwork)
                    }
                    PlayerKey(symbol:"pip.enter",label:"Float player",unit:s,action:p.floatPlayer)
                }
                HStack(spacing:8*s) {
                    if track.seekable || track.allows(12) {jump(false)}
                    if track.allows(5) {PlayerKey(symbol:"backward.fill",label:"Previous",unit:s,size:20){p.send(5)}}
                    PlayerKey(symbol:track.playing ? "pause.fill":"play.fill",label:track.playing ? "Pause":"Play",unit:s,size:20,primary:true,action:p.playPause)
                    if track.allows(4) {PlayerKey(symbol:"forward.fill",label:"Next",unit:s,size:20){p.send(4)}}
                    if track.seekable || track.allows(13) {jump(true)}
                }
            }
        }.padding(.horizontal,40*s).padding(.bottom,24*s)
        .onChange(of:volume) {_,open in p.adjusting = open}
        .onDisappear {if volume {p.adjusting = false}}
    }
    func jump(_ forward:Bool)->some View {
        PlayerKey(symbol:forward ? "goforward.15":"gobackward.15",label:forward ? "Forward 15 seconds":"Back 15 seconds",unit:s,quiet:true) {
            if p.track.seekable {p.seek(p.track.position()+(forward ? 15:-15))}
            else {p.send(forward ? 13:12)}
        }
    }
}

private struct ProgressLine:View {
    @ObservedObject var p:Player
    let s:CGFloat
    @ViewState private var scrub:Double?
    var body:some View {
        TimelineView(.periodic(from:.now,by:p.track.playing ? 0.5:60)) { tick in
            let duration = p.track.duration
            let time = scrub ?? p.track.position(tick.date)
            HStack(spacing:12*s) {
                Text(clockText(time))
                Bar(value:duration>0 ? time/duration:0,height:3*s,enabled:p.track.seekable,label:"Seek",change:{scrub = $0*duration}) { fraction in
                    scrub = nil;p.seek(fraction*duration)
                }
                Text(duration > 0 ? "−"+clockText(duration-time):"Live")
            }.monospacedDigit().font(.system(size:12*s,weight:.medium)).foregroundStyle(.white.opacity(0.74))
        }.onChange(of:p.track.id) {scrub = nil}
    }
}

struct PlayerHeader:View {
    @ObservedObject var p:Player
    @ObservedObject var mood:Mood
    let s:CGFloat
    @ViewState private var lighting = false
    @ViewState private var artwork = false
    var body:some View {
        HStack(spacing:4*s) {
            Spacer()
            if p.page == .lyrics && p.timed {
                if p.lyricMode == .video && !p.lines.isEmpty {
                    Button("Overlay on video",action:p.videoOverlay)
                        .buttonStyle(.plain).font(.system(size:14*s,weight:.medium))
                        .padding(.trailing,16*s)
                }
                Menu {
                    Picker("Lyric style",selection:$p.lyricMode) {
                        ForEach(LyricMode.allCases,id:\.self) { value in
                            Text(value.rawValue).tag(value)
                        }
                    }.pickerStyle(.inline)
                } label:{
                    HStack(spacing:8*s) {
                        Text(p.lyricMode.rawValue).font(.system(size:14*s,weight:.medium))
                        Image(systemName:"chevron.down").font(.system(size:10*s,weight:.semibold))
                    }.frame(height:36*s).contentShape(Rectangle())
                }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
                    .fixedSize().accessibilityLabel("Lyric style").accessibilityValue(p.lyricMode.rawValue).help("Choose lyric style")
                Rectangle().fill(.white.opacity(0.24)).frame(width:1,height:16*s).padding(.horizontal,12*s)
            }
            PlayerKey(symbol:"square.grid.2x2",label:"Poster and cover style",unit:s) {artwork.toggle()}
                .popover(isPresented:$artwork,arrowEdge:.bottom) {
                    VStack(alignment:.leading,spacing:16) {
                        Toggle("Poster behind lyrics",isOn:$mood.poster).toggleStyle(.switch)
                        Picker("Cover style",selection:$mood.finish) {
                            ForEach(Finish.allCases,id:\.self) { f in Text(f.rawValue).tag(f)}
                        }.pickerStyle(.segmented).labelsHidden()
                        if mood.poster {
                            HStack(spacing:12) {Text("Dim poster");Slider(value:$mood.shade,in:0.12...0.85).accessibilityLabel("Dim poster")}
                        }
                    }.frame(width:344).controlSize(.small).padding(20)
                }
            PlayerKey(symbol:"lightbulb",label:"Edge lighting and tempo",unit:s) {lighting.toggle()}
                .popover(isPresented:$lighting,arrowEdge:.bottom) {Lighting(mood:mood)}
            More(p:p,side:36*s)
        }.padding(.horizontal,32*s).padding(.top,16*s)
        .onChange(of:lighting || artwork) {_,open in p.adjusting = open}
        .onDisappear {if lighting || artwork {p.adjusting = false}}
    }
}
