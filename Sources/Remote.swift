import AppKit
import AudioToolbox

final class Remote {
    var stream: Process?
    private let commands = DispatchQueue(label:"Afterglow.transport",qos:.userInitiated)
    static func make(_ args:[String]) -> Process {
        let p = Process()
        p.executableURL = URL(fileURLWithPath:"/usr/bin/perl")
        p.arguments = [Bundle.main.resourceURL!.appendingPathComponent("mediaremote-adapter.pl").path, Bundle.main.privateFrameworksURL!.appendingPathComponent("MediaRemoteAdapter.framework").path] + args
        p.standardError = FileHandle.nullDevice
        p.standardInput = FileHandle.nullDevice
        return p
    }
    func stop() {
        let old = stream
        stream = nil
        if old?.isRunning == true { old?.terminate() }
    }
    func listen(_ receive:@escaping (Track?) -> Void) {
        stop()
        let p = Self.make(["stream","--no-diff","--micros","--allow-missing-title","--debounce=70"])
        let output = Pipe()
        p.standardOutput = output
        stream = p
        do { try p.run() } catch {receive(nil);return}
        DispatchQueue.global(qos:.userInitiated).async {
            let file = output.fileHandleForReading
            var buffer = Data()
            while true {
                let data = file.availableData
                if data.isEmpty { break }
                buffer.append(data)
                while let end = buffer.firstIndex(of:10) {
                    let line = buffer[..<end]
                    buffer.removeSubrange(...end)
                    guard let obj = try? JSONSerialization.jsonObject(with:line) as? [String:Any],
                          let payload = obj["payload"] as? [String:Any] else {continue}
                    let track = Track(payload)
                    DispatchQueue.main.async {if self.stream === p { receive(track) }}
                }
            }
            DispatchQueue.main.async {if self.stream === p {receive(nil)}}
        }
    }
    #if QA
    var intercept: (([String])->Void)?
    #endif
    func run(_ args:[String], receive:@escaping (Data?) -> Void) {
        #if QA
        if let intercept {intercept(args);receive(Data());return}
        #endif
        let queue = args.first == "queue" ? DispatchQueue.global(qos:.utility) : commands
        queue.async {
            let p = Self.make(args)
            let pipe = Pipe()
            p.standardOutput = pipe
            do {
                try p.run()
                DispatchQueue.global().asyncAfter(deadline:.now()+4) {if p.isRunning {p.terminate()}}
                let out = pipe.fileHandleForReading.readDataToEndOfFile()
                p.waitUntilExit()
                DispatchQueue.main.async {receive(p.terminationStatus == 0 ? out : nil)}
            } catch {DispatchQueue.main.async {receive(nil)}}
        }
    }
}

struct Output: Identifiable, Equatable {
    var id:AudioObjectID, name:String
}
final class Sound: ObservableObject {
    @Published var devices = [Output]()
    @Published var device:AudioObjectID = 0
    @Published var volume = 0.0
    @Published var muted = false
    @Published var adjustable = false
    private(set) var latency = 0.0
    private var timer:Timer?
    private let system = AudioObjectID(kAudioObjectSystemObject)
    private let output = kAudioDevicePropertyScopeOutput
    private let vol = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
    private let current = kAudioHardwarePropertyDefaultOutputDevice
    var name:String {devices.first(where:{$0.id == device})?.name ?? "Audio output"}
    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval:1.5,repeats:true) { [weak self] _ in self?.refresh() }
    }
    private func address(_ selector:UInt32, _ scope:UInt32 = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        .init(mSelector:selector,mScope:scope,mElement:kAudioObjectPropertyElementMain)
    }
    private func read<T>(_ id:UInt32, _ address: AudioObjectPropertyAddress, _ fallback:T) -> T {
        var item = fallback, a = address, n = UInt32(MemoryLayout<T>.size)
        _ = withUnsafeMutablePointer(to:&item) {AudioObjectGetPropertyData(id,&a,0,nil,&n,$0)}
        return item
    }
    private func set<T>(_ id:UInt32, _ address:AudioObjectPropertyAddress, _ value:T) {
        var a = address, x = value
        _ = withUnsafePointer(to:&x) {AudioObjectSetPropertyData(id,&a,0,nil,UInt32(MemoryLayout<T>.size),$0)}
    }
    func refresh() {
        var list = address(kAudioHardwarePropertyDevices), n:UInt32 = 0
        if AudioObjectGetPropertyDataSize(system,&list,0,nil,&n) == noErr && n > 0 {
            var ids = [UInt32](repeating:0,count:Int(n)/4)
            AudioObjectGetPropertyData(system,&list,0,nil,&n,&ids)
            let all:[Output] = ids.compactMap { id in
                var streams = address(kAudioDevicePropertyStreams,output), size:UInt32 = 0
                guard AudioObjectGetPropertyDataSize(id,&streams,0,nil,&size) == noErr, size > 0,
                      let label = read(id, address(kAudioObjectPropertyName), nil as Unmanaged<CFString>?) else {return nil}
                return Output(id:id,name:label.takeRetainedValue() as String)
            }
            if all != devices {devices = all}
        }
        let id = read(system,address(current),UInt32(0))
        if id != device {device = id}
        var strm = address(kAudioDevicePropertyStreams,output), n2 = UInt32(4), first = UInt32(0)
        _ = AudioObjectGetPropertyData(id,&strm,0,nil,&n2,&first)
        let frames = read(id,address(kAudioDevicePropertyLatency,output),UInt32(0))+read(id,address(kAudioDevicePropertySafetyOffset,output),UInt32(0))
            + read(id,address(kAudioDevicePropertyBufferFrameSize),UInt32(0))+(first == 0 ? 0:read(first,address(kAudioStreamPropertyLatency),UInt32(0)))
        let late = min(0.6,Double(frames)/max(8000,read(id,address(kAudioDevicePropertyNominalSampleRate),Float64(48000))))
        if abs(late-latency)>0.005 {latency = late}
        var a = address(vol,output), can:DarwinBoolean = false
        let ok = AudioObjectIsPropertySettable(id,&a,&can) == noErr && can.boolValue
        if ok != adjustable {adjustable = ok}
        let v = Double(read(id,a,Float(0)))
        if abs(v-volume) > 0.001 {volume = v}
        let m = read(id,address(kAudioDevicePropertyMute,output),UInt32(0)) != 0
        if m != muted {muted = m}
    }
    func select(_ id:UInt32) {set(system,address(current),id); refresh()}
    func mute(_ yes:Bool) {set(device,address(kAudioDevicePropertyMute,output),UInt32(yes ? 1:0));refresh()}
    func change(_ v:Double) {
        guard adjustable else {return}
        volume = min(1,max(0,v))
        set(device,address(vol,output),Float(volume))
        if muted && volume > 0 {mute(false)}
    }
}
