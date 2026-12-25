import SwiftUI

struct ArtField:View {
    var image:NSImage
    var blur:NSImage
    var width:CGFloat, height:CGFloat
    var expanded:Bool
    @Environment(\.displayScale) var scale
    @Environment(\.accessibilityReduceMotion) var reduced

    var body:some View {
        let pixels = pixelSize(image)
        let ratio = pixels.width/max(1,pixels.height)
        let available = pixels.height/max(1,scale)
        let h = min(available,expanded ? max(height*1.06,min(height*1.28,width/ratio)) : min(height,width/ratio))
        let w = h*ratio

        let corner:CGFloat = expanded ? 0 : 12
        ZStack {
            Image(nsImage:blur).resizable().scaledToFill().frame(width:width,height:height).clipped()
            if expanded && available < height*0.75 {Color.black.opacity(0.45)}
            if !expanded || h >= height*0.65 {
                let cover = Image(nsImage:image).resizable().interpolation(.high).frame(width:w,height:h)
                ZStack {
                    cover.scaleEffect(x:-1,y:1).offset(x:-w+0.4)
                    cover.scaleEffect(x:-1,y:1).offset(x:w-0.4)
                    cover
                }
                .frame(width:width,height:height)

                .mask {
                    LinearGradient(stops:[.init(color:expanded ? .clear:.white,location:0),.init(color:.white,location:0.16),.init(color:.white,location:0.84),.init(color:expanded ? .clear:.white,location:1)],startPoint:.leading,endPoint:.trailing)
                        .mask(LinearGradient(colors:[h<height ? .clear:.white,.white,.white,.white,.white,h<height ? .clear:.white],startPoint:.top,endPoint:.bottom).frame(height:min(h,height)))
                }
            } else if max(available,w) >= 150 {
                Sleeve(art:image,maxW:width*0.56,maxH:height*0.44).offset(y:-height*0.14)
            }
        }.frame(width:width,height:height)
        .clipShape(RoundedRectangle(cornerRadius:corner,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:corner,style:.continuous).strokeBorder(.white.opacity(expanded ? 0:0.17),lineWidth:1))
    }
}

struct ArtPlayer:View {
    @ObservedObject var p:Player
    @ObservedObject var mood:Mood
    var w:CGFloat,h:CGFloat,s:CGFloat
    @Environment(\.displayScale) var screenScale
    @Environment(\.accessibilityReduceMotion) var reduced
    var body:some View {
        let expanded = p.page == .artwork
        let image = mood.processed ?? p.artwork ?? dusk
        let size = pixelSize(image)
        let edge = min(size.width/screenScale, size.height/screenScale, h*0.60)
        let artW = expanded ? w : min(w*0.6,edge*max(1,size.width/max(1,size.height)))
        let artH = expanded ? h : edge
        let tiny = max(size.width,size.height)/screenScale < 150
        let artY = expanded ? h*0.5:h*0.46
        ZStack {
            Color(white:0.065)
            ArtField(image:image,blur:p.blur,width:artW,height:artH,expanded:expanded)
                .contentShape(Rectangle())
                .onTapGesture {p.select(expanded ? .album:.artwork)}
                .accessibilityAddTraits(.isButton).accessibilityLabel(expanded ? "Collapse cover":"Expand cover")
                .position(x:w/2,y:artY)
            if expanded {
                LinearGradient(stops:[.init(color:.black.opacity(0.14),location:0),.init(color:.clear,location:0.32),.init(color:.black.opacity(0.09),location:0.48),.init(color:.black.opacity(0.68),location:0.84),.init(color:.black.opacity(0.79),location:1)],startPoint:.top,endPoint:.bottom)
                    .allowsHitTesting(false)
                if tiny {Sleeve(art:image,maxW:120,maxH:112).position(x:w/2,y:h*0.35).allowsHitTesting(false)}
            }
        }.frame(width:w,height:h).clipped()
        .animation(reduced ? nil:.easeOut(duration:0.32*motionScale),value:expanded)
    }
}
