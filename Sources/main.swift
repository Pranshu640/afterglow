import SwiftUI
import Combine

class LockPanel:NSPanel {
    override var canBecomeKey:Bool {false}
    override var canBecomeMain:Bool {false}
}
class App:NSObject,NSApplicationDelegate,NSWindowDelegate,NSMenuDelegate {
    let player = Player()
    var main:NSWindow!,mini:NSPanel!,lock:LockPanel!
    var status:NSStatusItem!
    private var rim:NSPanel?
    private var rimEvents:AnyCancellable?
    var locked = false, dismissed = false
    var monitor:Any?
    // Windows already have explicit frames and minimum sizes. Skip the
    // three extra SwiftUI size proposals on every content change.
    private func hosted<Content: View>(rootView:Content) -> NSHostingView<Content> {
        let host = NSHostingView(rootView:rootView)
        host.sizingOptions = []
        return host
    }
    func applicationDidFinishLaunching(_ notification:Notification) {
        let screen = NSScreen.main?.visibleFrame.size ?? CGSize(width:1280,height:800)
        let width = min(1230,screen.width*0.88,screen.height*1.36)
        main = NSWindow(contentRect:NSRect(x:0,y:0,width:width,height:width*0.65),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        main.title = "Afterglow"
        main.titleVisibility = .hidden;main.titlebarAppearsTransparent = true
        main.acceptsMouseMovedEvents = true
        main.isMovableByWindowBackground = true
        main.backgroundColor = .black;main.isReleasedWhenClosed = false;main.delegate = self
        main.contentMinSize = CGSize(width:820,height:510)
        main.collectionBehavior = [.fullScreenPrimary]
        main.contentView = hosted(rootView:Stage(p:player,mood:player.mood))
        main.center();main.setFrameAutosaveName("AfterglowStage")
        mini = panel(false); lock = panel(true) as? LockPanel
        mini.setFrameAutosaveName("AfterglowMini")
        player.floatPlayer = { [weak self] in self?.showMini() }
        player.expand = { [weak self] in self?.showMain() }
        player.hideLock = { [weak self] in self?.dismissed = true;self?.hidePanel(self?.lock) }
        player.videoOverlay = { [weak self] in self?.toggleVideo() }
        player.lockChanged = { [weak self] in
            guard let self else {return}
            if self.videoPanel != nil && self.player.track.bundle != self.videoSource {self.stopVideo()}
            self.updateLock()
        }
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName:"waveform.circle.fill",accessibilityDescription:"Afterglow")
        status.button?.toolTip = "Afterglow"
        let menu = NSMenu();menu.delegate = self;status.menu = menu
        setupMenu()
        let center = DistributedNotificationCenter.default()
        center.addObserver(self,selector:#selector(onLock),name:.init("com.apple.screenIsLocked"),object:nil)
        center.addObserver(self,selector:#selector(onUnlock),name:.init("com.apple.screenIsUnlocked"),object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(frontAppChanged),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(reconnect),name:NSWorkspace.didWakeNotification,object:nil)
        monitor = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] e in
            guard let self, e.window == self.main, e.modifierFlags.intersection([.command,.option,.control]).isEmpty, self.player.track.present else {return e}
            if !(self.main.firstResponder is NSTextView) {
                switch e.characters {
                case "[": self.player.adjustTiming(1);return nil
                case "]": self.player.adjustTiming(-1);return nil
                default:break
                }
            }
            switch e.keyCode {
            case 49:if !e.isARepeat {self.player.playPause()}
            case 123:self.player.seek(self.player.track.position()-10)
            case 124:self.player.seek(self.player.track.position()+10)
            default:return e
            }
            return nil
        }
        #if QA
        if CommandLine.arguments.contains("--gallery") {gallery();return}
        if CommandLine.arguments.contains("--motion") {recordDemo();return}
        if CommandLine.arguments.contains("--clip") {recordClip();return}
        if CommandLine.arguments.contains("--qa") {preview();return}
        #endif
        rimEvents = player.$track.map { $0.present && $0.playing }.removeDuplicates()
            .combineLatest(player.mood.$desktop)
            .receive(on:RunLoop.main)
            .sink { [weak self] _ in self?.updateRim() }
        if CommandLine.arguments.contains("--lyrics") {player.select(.lyrics)}
        reconnect();showMain()
    }
    func applicationDidChangeScreenParameters(_ notification:Notification) {updateRim()}
    func updateRim() {
        guard player.mood.desktop,player.track.playing,player.track.present,!locked,
              let screen = NSScreen.screens.first else {
            rim?.orderOut(nil)
            rim = nil
            return
        }
        if let rim {rim.setFrame(screen.frame,display:true);return}
        let panel = LockPanel(contentRect:screen.frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque = false
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        panel.level = .init(rawValue:NSWindow.Level.statusBar.rawValue+1)
        panel.contentView = hosted(rootView:Halo(mood:player.mood,playing:true))
        panel.setFrame(screen.frame,display:true)
        panel.orderFrontRegardless()
        rim = panel
    }
    func panel(_ locked:Bool)->NSPanel {
        let w:CGFloat = locked ? 410:356, h:CGFloat = locked ? 306:128
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1280,height:800)
        let rect = NSRect(x:screen.maxX-w-24,y:screen.maxY-h-32,width:w,height:h)
        let type:NSPanel.Type = locked ? LockPanel.self : NSPanel.self
        let panel = type.init(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.title = locked ? "Afterglow Lock Controls":"Afterglow Mini"
        panel.isReleasedWhenClosed = false;panel.isOpaque = false;panel.backgroundColor = .clear;panel.hasShadow = true
        panel.isMovableByWindowBackground = !locked;panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle,.stationary]
        panel.level = locked ? NSWindow.Level(rawValue:NSWindow.Level.screenSaver.rawValue+1):.floating
        if locked {panel.canBecomeVisibleWithoutLogin = true}
        #if QA
        if CommandLine.arguments.contains("--qa") && CommandLine.arguments.count > 2 {
            mountCompact(panel,locked)
        }
        #endif
        return panel
    }
    func mountCompact(_ panel:NSPanel,_ locked:Bool) {
        if !(panel.contentView is NSHostingView<Compact>) {
            panel.contentView = hosted(rootView:Compact(p:player,mood:player.mood,locked:locked))
        }
    }
    func hidePanel(_ panel:NSPanel?) {
        panel?.orderOut(nil)
        panel?.contentView = nil
    }
    func windowWillClose(_ notification:Notification) {
        if notification.object as? NSWindow === main {main.contentView = nil}
    }
    func setupMenu() {
        let menu = NSMenu()
        let app = NSMenu()
        menu.addItem(withTitle:"Afterglow",action:nil,keyEquivalent:"").submenu = app
        app.addItem(withTitle:"About Afterglow",action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        app.addItem(.separator())
        app.addItem(withTitle:"Hide Afterglow",action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        app.addItem(withTitle:"Quit Afterglow",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let open = NSMenu(title:"Players")
        menu.addItem(withTitle:"Players",action:nil,keyEquivalent:"").submenu = open
        for (id,title) in ["YouTube Music","Apple Music","Spotify"].enumerated() {
            let item = open.addItem(withTitle:title,action:#selector(openApp(_:)),keyEquivalent:"")
            item.tag = id
            item.target = self
        }
        let view = NSMenu(title:"View")
        menu.addItem(withTitle:"View",action:nil,keyEquivalent:"").submenu = view
        view.addItem(withTitle:"Show Player",action:#selector(showMain),keyEquivalent:"1").target = self
        view.addItem(withTitle:"Float Player",action:#selector(showMini),keyEquivalent:"2").target = self
        view.addItem(withTitle:"Toggle Cover Size",action:#selector(toggleCover),keyEquivalent:"e").target = self
        view.addItem(withTitle:"Lyrics",action:#selector(lyrics),keyEquivalent:"l").target = self
        view.addItem(withTitle:"Playing Next",action:#selector(nextPage),keyEquivalent:"j").target = self
        view.addItem(withTitle:"Toggle Full Screen",action:#selector(full),keyEquivalent:"f").target = self
        view.items.last?.keyEquivalentModifierMask = [.command,.control]
        view.addItem(withTitle:"Close",action:#selector(close),keyEquivalent:"w").target = self
        let timing = NSMenu(title:"Lyrics Timing")
        menu.addItem(withTitle:"Lyrics Timing",action:nil,keyEquivalent:"").submenu = timing
        for (title,key,steps) in [("Show Lyrics 0.1 s Earlier","[",1),("Show Lyrics 0.1 s Later","]",-1),("Reset This Song","0",0)] {
            let item = timing.addItem(withTitle:title,action:#selector(changeTiming(_:)),keyEquivalent:key)
            item.target = self
            item.tag = steps
        }
        NSApp.mainMenu = menu
    }
    @objc func changeTiming(_ sender:NSMenuItem) {player.adjustTiming(sender.tag)}
    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        func row(_ s:String,_ action:Selector) {
            menu.addItem(withTitle:s,action:action,keyEquivalent:"").target = self
        }
        if player.track.present {
            menu.addItem(withTitle:String(player.track.title.prefix(40)),action:nil,keyEquivalent:"")
            row(player.track.playing ? "Pause":"Play",#selector(play))
            menu.addItem(.separator())
        }
        if videoPanel != nil {row("Stop Video Lyrics",#selector(showMain))}
        row("Show Afterglow",#selector(showMain))
        row("Float Player",#selector(showMini))
        row("Glow Around Main Display",#selector(toggleRim))
        menu.items.last?.state = player.mood.desktop ? .on:.off
        row("Show Controls on Lock Screen",#selector(toggleLock))
        menu.items.last?.state = player.lockEnabled ? .on:.off
        menu.addItem(.separator())
        row("Reconnect",#selector(reconnect))
        row("Quit Afterglow",#selector(quit))
    }
    @objc func openApp(_ item:NSMenuItem) {
        let sites = ["https://music.youtube.com","https://music.apple.com","https://open.spotify.com"]
        let bundles = ["","com.apple.Music","com.spotify.client"]
        guard sites.indices.contains(item.tag) else {return}
        let target = item.tag == 0 ? nil : NSWorkspace.shared.urlForApplication(withBundleIdentifier:bundles[item.tag])
        NSWorkspace.shared.open(target ?? URL(string:sites[item.tag])!)
    }
    @objc func reconnect() {player.start()}
    @objc func quit() {NSApp.terminate(nil)}
    @objc func toggleRim() {player.mood.desktop.toggle()}
    @objc func toggleLock() {player.lockEnabled.toggle()}
    @objc func play() {player.playPause()}
    @objc func toggleCover() {showMain();player.select(player.page == .artwork ? .album:.artwork)}
    @objc func lyrics() {showMain();player.select(.lyrics)}
    @objc func nextPage() {showMain();player.select(.queue)}
    @objc func full() {main.toggleFullScreen(nil)}
    @objc func close() {if mini.isVisible {hidePanel(mini)} else {main.performClose(nil)}}
    @objc func showMain() {
        guard !locked else {return}
        stopVideo();hidePanel(mini);NSApp.activate(ignoringOtherApps:true)
        if main.contentView == nil {main.contentView = hosted(rootView:Stage(p:player,mood:player.mood))}
        if main.isMiniaturized {main.deminiaturize(nil)}
        main.makeKeyAndOrderFront(nil)
    }
    var videoPanel:LockPanel?
    var videoSource = ""
    var videoAfterExit = false
    @objc func frontAppChanged(_ event:Notification) {
        guard let panel = videoPanel,let app = event.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else {return}
        if !locked && app.bundleIdentifier == videoSource {panel.orderFrontRegardless()}
        else {panel.orderOut(nil)}
    }
    func stopVideo() {
        videoAfterExit = false
        guard let panel = videoPanel else {return}
        panel.orderOut(nil);panel.contentView = nil
        videoPanel = nil;player.overlayShowing = false
    }
    func toggleVideo() {
        if videoPanel != nil {showMain();return}
        guard !locked,player.track.present,!player.lines.isEmpty,
              let screen = main.screen ?? NSScreen.main else {return}
        if main.styleMask.contains(.fullScreen) {
            videoAfterExit = true;main.toggleFullScreen(nil);return
        }
        let area = screen.visibleFrame
        let rect = NSRect(x:area.minX+area.width*0.1,y:area.minY+area.height*0.22,width:area.width*0.8,height:area.height*0.47)
        let panel = LockPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isOpaque = false;panel.hasShadow = false;panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false;panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        panel.level = .floating
        panel.contentView = hosted(rootView:WordStage(p:player,mode:.video,overlay:true).foregroundStyle(.white))
        videoSource = player.track.bundle
        videoPanel = panel;player.overlayShowing = true
        main.orderOut(nil);main.contentView = nil;hidePanel(mini)
        player.openSource()
        panel.orderFrontRegardless()
    }
    var floatAfterExit = false
    @objc func showMini() {
        guard !locked else {return}
        stopVideo()
        if main.styleMask.contains(.fullScreen) {
            floatAfterExit = true;main.toggleFullScreen(nil);return
        }
        main.orderOut(nil);main.contentView = nil
        mountCompact(mini,false);mini.orderFrontRegardless()
    }
    func windowDidExitFullScreen(_ notification:Notification) {
        if videoAfterExit {videoAfterExit = false;toggleVideo();return}
        if floatAfterExit {floatAfterExit = false;showMini()}
    }
    @objc func onLock() {locked = true;player.mood.rhythm.stop();stopVideo();dismissed = false;updateRim();updateLock()}
    @objc func onUnlock() {locked = false;hidePanel(lock);updateRim()}
    func updateLock() {
        guard locked, !dismissed, player.lockEnabled,player.track.present,let frame = NSScreen.screens.first?.frame else {hidePanel(lock);return}
        mountCompact(lock,true)
        lock.setFrameOrigin(NSPoint(x:frame.minX+max(16,frame.width*0.22-lock.frame.width/2),y:frame.midY-lock.frame.height/2))
        lock.orderFrontRegardless()
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool { showMain();return true }
    func applicationWillTerminate(_ notification:Notification) {player.mood.rhythm.stop();player.remote.stop()}
}
// Builds before 1.7 used a local bundle identifier. Carry favorites, timing
// corrections and appearance over once, before anything reads the defaults.
func adoptEarlierSettings() {
    let defaults = UserDefaults.standard
    guard Bundle.main.bundleIdentifier != "local.afterglow.player",
          !defaults.bool(forKey:"adoptedLocalSettings") else {return}
    for (key,value) in defaults.persistentDomain(forName:"local.afterglow.player") ?? [:] where defaults.object(forKey:key) == nil {
        defaults.set(value,forKey:key)
    }
    defaults.set(true,forKey:"adoptedLocalSettings")
}
#if !QA
adoptEarlierSettings()
#endif
let application = NSApplication.shared
let delegate = App()
application.setActivationPolicy(.regular)
application.delegate = delegate
application.run()
