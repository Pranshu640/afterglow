import SwiftUI

extension App {
    func preview() {
        let dir = URL(fileURLWithPath:CommandLine.arguments.last!)
        func capture(_ win:NSWindow,_ name:String) {
            guard let v = win.contentView, let bitmap = v.bitmapImageRepForCachingDisplay(in:v.bounds) else {return}
            v.cacheDisplay(in:v.bounds,to:bitmap)
            try? bitmap.representation(using:.png,properties:[:])?.write(to:dir.appendingPathComponent(name+".png"))
        }
        if let cg = dusk.cgImage(forProposedRect:nil,context:nil,hints:nil) {
            for mode in Finish.allCases where mode != .original {
                guard let image = mode.render(cg) else {fatalError("Effect failed")}
                precondition(image.width == 1800)
                let bytes = NSBitmapImageRep(cgImage:image).representation(using:.jpeg,properties:[.compressionFactor:0.9])!
                try! bytes.write(to:dir.appendingPathComponent(mode.rawValue+".jpg"))
            }
        }
        var commands = [[String]]()
        player.remote.intercept = {commands.append($0)}
        for id in ["com.spotify.client","com.apple.Music","com.google.Chrome","com.apple.Safari"] {
            player.accept(Track(["title":"Example","bundleIdentifier":id,"durationMicros":180_000_000,"supportedCommands":[0,1,2,3,4,5,24].map{["id":$0,"enabled":true] as [String:Any]}]))
            player.playPause();player.skip(true);player.skip(false);player.seek(30)
            precondition(commands == [["send","2"],["send","4"],["send","5"],["seek","30000000"]])
            commands.removeAll()
        }
        player.accept(Track(["title":"Example","bundleIdentifier":"com.ardia.browser","durationMicros":180_000_000,"supportedCommands":[0,1,24].map{["id":$0,"enabled":true] as [String:Any]}]))
        player.playPause();player.skip(true);player.skip(false)
        precondition(commands == [["send","0"],["seek","15000000"],["seek","0"]])
        print("19 transport commands matched. No live commands sent.")
        player.accept(Track())
        player.remote.intercept = nil
        main.setFrameAutosaveName("")
        main.setContentSize(.init(width:1120,height:720))
        main.center()
        main.orderBack(nil)
        func after(_ t:Double, _ f:@escaping ()->Void) {DispatchQueue.main.asyncAfter(deadline:.now()+t,execute:f)}
        after(0.6) {
            capture(self.main,"launch")
            self.reconnect()
        }
        after(5.8) {
            capture(self.main,"live")
            print("Source",self.player.source,"duration",self.player.track.duration,"art",self.player.artwork?.size as Any,"commands",self.player.track.commands as Any,"device",self.player.sound.device,"adjustable",self.player.sound.adjustable)
            self.player.remote.stop()
            self.player.accept(Track(["title":"Pacific Crossing","artist":"Afterglow","bundleIdentifier":"local.afterglow.demo","elapsedTimeMicros":55000000,"durationMicros":238000000]))
            self.player.lines = (0...24).map { Line(time:Double($0*10),text:["Amber light on the water","The last ferry turns for home","A line of silver in the clouds","The tide is coming in","Along the evening shore","We watch the sky change colors","As the mountains fade to blue"][$0%7]) }
            self.player.select(.lyrics); self.player.lyrics = .ready
            self.mini.orderBack(nil)
        }
        after(7.1) {
            capture(self.main,"lyrics")
            capture(self.mini,"mini")
            capture(self.lock,"panel")
            self.main.setContentSize(.init(width:1120,height:720))
            self.player.select(.artwork); self.player.lyrics = .off
        }
        after(9.3) {
            capture(self.main,"small")
            self.player.select(.album)
        }
        after(11.5) {
            capture(self.main,"album")
            self.player.select(.artwork)
            self.main.setContentSize(.init(width:820,height:510))
            let image = NSImage(size:NSSize(width:120,height:120))
            image.lockFocus()
            dusk.draw(in:NSRect(x:0,y:0,width:120,height:120))
            image.unlockFocus()
            self.player.accept(Track(["title":"Pacific Crossing","artist":"Afterglow","bundleIdentifier":"local.afterglow.demo","elapsedTimeMicros":55000000,"durationMicros":238000000,"artworkData":image.tiffRepresentation!.base64EncodedString()]))
        }
        after(14.2) {capture(self.main,"fallback");NSApp.terminate(nil)}
    }
}

extension App {
    func demoLines()->[Line] {
        Line.parse("""
        [00:48.00]Amber light on the water
        [00:50.00]The last ferry turns for home
        [00:52.00]A line of silver in the clouds
        [00:54.20]The tide is coming in
        [00:56.20]<00:56.20>Along <00:56.75>the <00:57.00>evening <00:57.77>shore
        [00:58.35]<00:58.35>We <00:58.65>watch <00:59.00>the <00:59.26>sky <00:59.85>change <01:00.30>colors
        [01:00.90]As the mountains fade to blue
        [01:03.10]And one by one the lights come on
        [01:05.30]Across the sleeping bay
        [01:08.00]Until the night is through
        [01:10.00]Amber light on the water
        """)
    }
    func verifyPalette() {
        func swatches(_ blocks:[(UInt8,UInt8,UInt8)])->Tones {
            var grid = [UInt8]()
            for y in 0..<32 {
                for x in 0..<32 {
                    let rgb = blocks[(y/16)*2+x/16]
                    grid += [rgb.0,rgb.1,rgb.2,255]
                }
            }
            let source = CGDataProvider(data:Data(grid) as CFData)!
            let fixture = CGImage(width:32,height:32,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:128,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.noneSkipLast.rawValue),provider:source,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
            return Tones.sample(fixture)
        }
        let test = swatches([(231,38,28),(15,89,235),(45,176,34),(160,30,176)]).edges
        precondition(test[1][0].redComponent > 0.84 && test[1][6].blueComponent > 0.84)
        precondition(test[0][0].greenComponent > 0.79 && test[0][6].blueComponent > 0.75)
        precondition(test[2][0] == test[0][0] && test[2][6] == test[1][0])
        precondition(test[3][6] == test[1][6] && test[3][0] == test[0][6])
        let gray = swatches([(2,2,2),(65,65,65),(128,128,128),(244,244,244)])
        for c in gray.edges.flatMap({$0})+gray.lettering {
            precondition(abs(c.redComponent-c.greenComponent)<0.001 && abs(c.greenComponent-c.blueComponent)<0.001)
        }
        let muted = swatches(Array(repeating:(UInt8(87),UInt8(104),UInt8(115)),count:4)).edges[2][3]
        precondition(abs(muted.redComponent/muted.blueComponent-87.0/115.0)<0.012)
        print("Palette verified for four corners, shared endpoints, neutral and muted art")
    }
    func verifyTimingKeys() {
        var commands = [[String]]()
        player.remote.intercept = { commands.append($0) }
        defer {player.remote.intercept = nil}
        func song(_ title:String) {
            player.accept(Track(["title":title,"artist":"Tests","bundleIdentifier":"local.afterglow.keys","elapsedTimeMicros":59000000,"durationMicros":238000000,"playing":true,"playbackRate":1]))
            player.lines = demoLines()
            player.lyrics = .ready
        }
        func key(_ char:String, _ code:UInt16, command:Bool = true) {
            let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:command ? [.command]:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:main.windowNumber,context:nil,characters:char,charactersIgnoringModifiers:char,isARepeat:false,keyCode:code)!
            if command {precondition(NSApp.mainMenu!.performKeyEquivalent(with:event),"Shortcut missing")}
            else {NSApp.sendEvent(event)}
        }
        song("Timing A")
        key("0",29)
        key("]",30)
        precondition(player.delay == -0.1 && player.toast.contains("later"),"Later key")
        key("]",30,command:false)
        precondition(player.delay == -0.2,"Plain later key")
        key("[",33,command:false)
        precondition(player.delay == -0.1,"Plain earlier key")
        player.accept(player.track)
        precondition(player.delay == -0.1 && player.track.playing,"Metadata refresh")
        song("Timing B")
        key("0",29)
        key("[",33)
        precondition(player.delay == 0.1,"Earlier key")
        song("Timing A")
        precondition(player.delay == -0.1,"Restored first track")
        key("0",29)
        precondition(player.delay == 0 && player.toast.contains("Original"),"Reset key")
        song("Timing B")
        precondition(player.delay == 0.1,"Second track untouched")
        key("0",29)
        precondition(commands.isEmpty && player.track.elapsed == 59 && player.track.playing,"Playback unchanged")
        print("Timing keys, live clock, switch, restore and reset verified on synthetic tracks")
    }
    func gallery() {
        verifyPalette()
        let dir = URL(fileURLWithPath:CommandLine.arguments.last!,isDirectory:true)
        main.setFrameAutosaveName("")
        main.setContentSize(.init(width:1120,height:720))
        main.center();main.orderBack(nil)
        verifyTimingKeys()
        player.accept(Track(["title":"Pacific Crossing","artist":"Afterglow","bundleIdentifier":"local.afterglow.demo","elapsedTimeMicros":59500000,"durationMicros":238000000]))
        player.mood.poster = true
        player.mood.finish = .original
        player.mood.waves = 0.38
        player.lines = demoLines()
        player.lyrics = .ready
        player.select(.lyrics)
        func still(_ name:String) {
            let v = self.main.contentView!
            let bitmap = v.bitmapImageRepForCachingDisplay(in:v.bounds)!
            v.cacheDisplay(in:v.bounds,to:bitmap)
            try! bitmap.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent(name+".png"))
        }
        func step(_ n:Int) {
            let modes = LyricMode.allCases
            if n == modes.count {
                self.player.lyricMode = .chat
                self.player.track.elapsed = 33
                DispatchQueue.main.asyncAfter(deadline:.now()+0.6) {
                    still("Intro")
                    self.player.mood.finish = .dots
                    self.player.track.elapsed = 89
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.6) {
                        still("Break")
                        self.player.mood.poster = false
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.6) {
                            still("NoPoster")
                            step(n+1)
                        }
                    }
                }
                return
            }
            if n == modes.count+1 {
                self.player.mood.poster = true
                self.player.mood.finish = .original
                self.player.select(.artwork)
                self.main.setContentSize(.init(width:820,height:510))
                DispatchQueue.main.asyncAfter(deadline:.now()+0.6) {
                    still("SmallCover")
                    self.player.select(.lyrics)
                    self.player.lyricMode = .lens
                    self.player.track.elapsed = 57.9
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.6) {
                        still("SmallLens")
                        step(n+1)
                    }
                }
                return
            }
            if n == modes.count+2 {
                self.player.lines = []
                self.player.lyrics = .instrumental
                DispatchQueue.main.asyncAfter(deadline:.now()+0.6) {
                    still("InstrumentalLens")
                    self.player.lyricMode = .flow
                    DispatchQueue.main.asyncAfter(deadline:.now()+0.6) {
                        still("InstrumentalFlow")
                        self.player.lines = self.demoLines()
                        self.player.lyrics = .ready
                        self.player.track.elapsed = 89
                        DispatchQueue.main.asyncAfter(deadline:.now()+0.6) {
                            still("FlowBreak")
                            self.player.lyricMode = .lens
                            step(n+1)
                        }
                    }
                }
                return
            }
            if n > modes.count {
                self.toggleVideo()
                precondition(self.videoPanel?.ignoresMouseEvents == true && !self.main.isVisible)
                self.stopVideo()
                precondition(self.videoPanel == nil && !self.player.overlayShowing)
                self.showMain()
                precondition(self.main.contentView is NSHostingView<Stage>)
                self.showMini()
                precondition(self.mini.contentView is NSHostingView<Compact>)
                self.showMain()
                precondition(self.main.contentView is NSHostingView<Stage> && self.mini.contentView == nil)
                print("All eight styles, overlay lifecycle and mini-player return verified.")
                NSApp.terminate(nil)
                return
            }
            self.player.lyricMode = modes[n]
            DispatchQueue.main.asyncAfter(deadline:.now()+0.88) {
                let v = self.main.contentView!
                let bitmap = v.bitmapImageRepForCachingDisplay(in:v.bounds)!
                v.cacheDisplay(in:v.bounds,to:bitmap)
                try! bitmap.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent(modes[n].rawValue+".png"))
                step(n+1)
            }
        }
        step(0)
    }
    // cacheDisplay captures the model layer. Sample the actual presentation
    // for our explicitly animated layers in this QA-only recorder.
    func snapshotMotion(_ view:NSView,_ restore:inout [()->Void]) {
        func sample(_ root:CALayer) {
            if let state = root.presentation() {
                let keys = root.animationKeys() ?? []
                if !keys.isEmpty {
                    let p = root.position,t = root.transform,o = root.opacity
                    let colors = (root as? CAGradientLayer)?.colors
                    restore.append {
                        root.position = p;root.transform = t;root.opacity = o
                        if let colors { (root as? CAGradientLayer)?.colors = colors }
                    }
                }
                if keys.contains("trace"),let edge = root as? CAShapeLayer, let actual = state as? CAShapeLayer {
                    let stroke = edge.strokeEnd;restore.append {edge.strokeEnd = stroke};edge.strokeEnd = actual.strokeEnd
                }
                if keys.contains("exposure") || keys.contains("float") {root.position = state.position;root.transform = state.transform;root.opacity = state.opacity}
                if keys.contains("flight") || keys.contains("travel") || keys.contains(where:{$0.hasPrefix("position")}) {root.position = state.position}
                if keys.contains("colors") || keys.contains("wave"),let g = root as? CAGradientLayer {
                    g.colors = (state as? CAGradientLayer)?.colors
                }
                if keys.contains("roll") || keys.contains("pulse") || keys.contains("zoom") || keys.contains(where:{$0.hasPrefix("transform")}) {root.transform = state.transform}
                if keys.contains("fade") || keys.contains("opacity") || keys.contains("zoom") {root.opacity = state.opacity}
            }
            if let mask = root.mask {sample(mask)}
            for child in root.sublayers ?? [] {sample(child)}
        }
        if view is SkyView || view is FlightView || view is EdgeView || view is TrailView || view is SweepView {
            if let layer = view.layer {sample(layer)}
        } else {
            for child in view.subviews {snapshotMotion(child,&restore)}
        }
    }
    func recordDemo() {
        let dir = URL(fileURLWithPath:CommandLine.arguments.last!,isDirectory:true)
        let v = main.contentView!
        main.setFrameAutosaveName("")
        main.setContentSize(.init(width:1024,height:660))
        main.center()
        main.orderBack(nil)
        player.accept(Track(["title":"Pacific Crossing","artist":"Afterglow","bundleIdentifier":"local.afterglow.demo","elapsedTimeMicros":47350000,"durationMicros":238000000,"playing":true,"playbackRate":1.0/motionScale]))
        player.mood.poster = true
        player.mood.finish = .original
        player.mood.waves = 0.38
        player.lines = demoLines()
        player.lyrics = .ready
        player.lyricMode = .lens
        player.select(.lyrics)
        let start = Date().addingTimeInterval(0.75)
        var marks = [Double]()
        var scene = 0
        let dest = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1024,pixelsHigh:660,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        let timer = Timer(timeInterval:1.0/30,repeats:true) { timer in
            let elapsed = Date().timeIntervalSince(start)/motionScale
            if elapsed < 0 {return}
            if elapsed > 15.4 {
                timer.invalidate()
                // Pick the closest captured frame at each presentation time.
                // Avoid quantizing every duration to the image demuxer's default.
                var candidate = 0
                let movie = dir.appendingPathComponent("timed")
                try! FileManager.default.createDirectory(at:movie,withIntermediateDirectories:true)
                for frame in 0..<462 {
                    let t = Double(frame)/30
                    while candidate+1 < marks.count && abs(marks[candidate+1]-t) < abs(marks[candidate]-t) {candidate += 1}
                    let item = movie.appendingPathComponent("img\(frame).jpg")
                    let data = try! Data(contentsOf:dir.appendingPathComponent("frame\(candidate).jpg"))
                    try! data.write(to:item)
                }
                print("Captured",marks.count,"preview frames")
                NSApp.terminate(nil);return
            }
            let modes:[LyricMode] = [.lens,.rush,.chat,.stars,.poster,.video,.flow]
            let next = [5.2,7.8,9.65,11.2,12.8,14.0].filter{elapsed >= $0}.count
            if next != scene {
                scene = next
                self.player.lyricMode = modes[next]
                self.player.mood.finish = next == 2 ? .dots:.original
            }
            autoreleasepool {
                v.layoutSubtreeIfNeeded()
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                var restore = [()->Void]()
                self.snapshotMotion(v,&restore)
                v.cacheDisplay(in:v.bounds,to:dest)
                restore.forEach {$0()}
                CATransaction.commit()
                let url = dir.appendingPathComponent("frame\(marks.count).jpg")
                try! dest.representation(using:.jpeg,properties:[.compressionFactor:0.94])!.write(to:url)
                marks.append(elapsed)
            }
        }
        RunLoop.main.add(timer,forMode:.common)
    }
}
