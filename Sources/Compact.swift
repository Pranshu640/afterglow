import SwiftUI

struct Compact:View {
    @ObservedObject var p:Player
    @ObservedObject var mood:Mood
    var locked:Bool
    @ViewState private var details = 0
    var body:some View {
        let art = mood.processed ?? p.artwork ?? dusk
        ZStack {
            GeometryReader { g in
                Image(nsImage:p.blur).resizable().scaledToFill().frame(width:g.size.width,height:g.size.height)
                    .clipped()
            }
            Color.black.opacity(0.56)
            VStack(spacing:9) {
                HStack(spacing:15) {
                    Sleeve(art:art,maxW:80,maxH:80).frame(width:80,height:80)
                    VStack(alignment:.leading,spacing:3) {
                        Text(p.track.present ? (p.track.title.isEmpty ? p.source:p.track.title) : "Afterglow").font(.system(size:16,weight:.bold)).lineLimit(1)
                        Text(p.track.present ? (p.track.artist.isEmpty ? p.source:p.track.artist) : "Waiting for media").opacity(0.7).font(.system(size:13,weight:.medium)).lineLimit(1)
                        Transport(p:p,s:0.6,compact:true).disabled(!p.track.present).padding(.top,1)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    VStack(spacing:9) {
                        Glyph("xmark","Hide",11,24,glass:true) {if locked {p.hideLock()} else {if let app = NSApp.delegate as? App {app.hidePanel(app.mini)}}}
                        if !locked {Glyph("arrow.up.left.and.arrow.down.right","Expand",12,24,glass:true,action:p.expand)}
                        else {Glyph(details == 0 ? "list.bullet":"quote.bubble.fill","Switch lyrics and queue",12,24,glass:true) {details = 1-details;if details == 1 {p.loadQueue()}}}
                    }
                }
                Timeline(p:p,compact:true).padding(.vertical,-6)
                if locked {
                    Volume(audio:p.sound,scale:0.95)
                    Divider()
                    Group {
                        if details == 0 {
                            if p.lines.isEmpty {
                                VStack(spacing:5) {
                                    Image(systemName:"waveform").font(.title)
                                    Text(p.source).font(.headline)
                                    Text(p.track.album).lineLimit(1).opacity(0.7)
                                }
                            } else {
                                TimelineView(.periodic(from:.now,by:p.track.playing ? 0.5:60)) { tick in
                                    let index = p.lines.lastIndex(where:{$0.time <= p.track.position(tick.date)+p.delay}) ?? 0
                                    VStack(alignment:.leading,spacing:5) {
                                        ForEach(-1...1,id:\.self) { pos in
                                            if p.lines.indices.contains(index+pos) {
                                                let line = p.lines[index+pos]
                                                Button {p.seek(line.time-p.delay)} label:{
                                                    Text(line.text).font(.system(size:pos == 0 ? 19:15,weight:.bold))
                                                        .foregroundStyle(.white.opacity(pos == 0 ? 1:0.52))
                                                        .lineLimit(pos == 0 ? 2:1).multilineTextAlignment(.leading)
                                                        .frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                                                }.buttonStyle(.plain).disabled(!p.track.seekable)
                                            }
                                        }
                                    }
                                }
                            }
                        } else {
                            VStack(alignment:.leading,spacing:8) {
                                Text("Playing Next").font(.headline).opacity(0.72)
                                if p.upcoming.isEmpty {Text(p.fetchingQueue ? "Loading…" : "No upcoming tracks shared")}
                                ForEach(0..<min(3,p.upcoming.count),id:\.self) { i in
                                    Text(p.upcoming[i].title).lineLimit(1).font(.system(size:15,weight:.semibold))
                                }
                            }.frame(maxWidth:.infinity,alignment:.leading)
                        }
                    }.frame(height:112)
                }
            }.padding(.horizontal,18).padding(.vertical,13)
        }.foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius:23))
        .overlay(RoundedRectangle(cornerRadius:23).strokeBorder(.white.opacity(0.17)))
        .overlay(Halo(mood:mood,playing:p.track.playing,small:true))
        .preferredColorScheme(.dark)
        .onChange(of:p.track.id) { if locked && details == 1 { p.loadQueue() } }
    }
}
