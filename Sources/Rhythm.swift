import Combine
import ScreenCaptureKit
import SwiftUI

// User-initiated, scoped to a single application. No screen or mic output.
final class Rhythm:NSObject,ObservableObject,SCStreamOutput,SCStreamDelegate {
    @Published private(set) var enabled = false
    @Published private(set) var status = ""
    @Published private(set) var detected:Double?
    @Published var manual = 112.0
    @Published private(set) var sourceBPM:Double?
    @Published private(set) var overrideTempo = false
    @Published private(set) var rate = 1.0
    private var taps = [Double]()
    private var stream:SCStream?
    private var bundle = ""
    private var sourceID = ""
    private var request = UUID()
    private let queue = DispatchQueue(label:"local.afterglow.levels",qos:.utility)
    private var meter = TempoMeter()
    private let levels = PassthroughSubject<Double,Never>()
    var pulses:AnyPublisher<Double,Never> {levels.eraseToAnyPublisher()}
    var bpm:Double {overrideTempo ? manual:detected ?? ((sourceBPM ?? manual)*rate)}
    var origin:String {overrideTempo ? "Manual":detected != nil ? "Estimated":sourceBPM != nil ? "Player":"Default"}
    func match(_ track:Track) {
        let speed = track.playing ? max(slowest,track.rate):rate
        if rate != speed {rate = speed}
        if sourceID != track.id {
            sourceID = track.id
            if enabled && bundle != track.bundle {stop()}
            bundle = track.bundle
            detected = nil;sourceBPM = track.bpm;overrideTempo = false;taps = []
            resetAnalysis()
        } else if let value = track.bpm,sourceBPM != value {sourceBPM = value}
    }
    private func resetAnalysis() {
        queue.async {
            self.meter = TempoMeter()
            self.samples = 0;self.blocks = 0;self.sum = 0;self.peak = 0
        }
    }
    func set(_ value:Double) {
        overrideTempo = true;manual = min(220,max(45,value.rounded()))
    }
    func automatic() {overrideTempo = false;manual = 112;taps = []}
    func tap() {
        let now = ProcessInfo.processInfo.systemUptime
        if let last = taps.last,now-last>1.6 {taps = []}
        taps.append(now)
        if taps.count>6 {taps.removeFirst()}
        if let first = taps.first,now>first {set(60*Double(taps.count-1)/(now-first))}
    }
    func stop() {
        request = UUID()
        let old = stream;stream = nil;enabled = false;status = "";detected = nil
        old?.stopCapture(completionHandler:{_ in })
    }
    func start() {
        guard !bundle.isEmpty,!enabled else {return}
        enabled = true;status = "Waiting for access…"
        let stamp = UUID();request = stamp
        Task { @MainActor in
            do {
                let available = try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:false)
                guard stamp == request else {return}
                let apps = available.applications.filter {$0.bundleIdentifier == bundle}
                guard let display = available.displays.first,!apps.isEmpty else {
                    stop();status = "Source unavailable. Use Tap tempo.";return
                }
                let filter = SCContentFilter(display:display,including:apps,exceptingWindows:[])
                let config = SCStreamConfiguration()
                config.capturesAudio = true;config.excludesCurrentProcessAudio = true
                config.captureMicrophone = false;config.sampleRate = 48000;config.channelCount = 1
                config.width = 16;config.height = 16;config.minimumFrameInterval = CMTime(value:1,timescale:1)
                let input = SCStream(filter:filter,configuration:config,delegate:self)
                try input.addStreamOutput(self,type:.audio,sampleHandlerQueue:queue)
                resetAnalysis()
                stream = input
                try await input.startCapture()
                guard request == stamp else {try? await input.stopCapture();return}
                status = "Listening for a steady pulse…"
            } catch {
                if stamp == request {stop();status = "Audio access unavailable. Use Tap tempo."}
            }
        }
    }
    func stream(_ stream:SCStream,didStopWithError error:Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self,self.stream === stream else {return}
            self.stop();self.status = "Live input stopped."
        }
    }
    private var sum = 0.0, peak = 0.0
    private var samples = 0, blocks = 0
    func stream(_ stream:SCStream,didOutputSampleBuffer sample:CMSampleBuffer,of type:SCStreamOutputType) {
        guard type == .audio,sample.isValid,let format = sample.formatDescription,
              let desc = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee,
              desc.mFormatID == kAudioFormatLinearPCM,desc.mBitsPerChannel == 32,
              desc.mFormatFlags & kAudioFormatFlagIsFloat != 0,desc.mChannelsPerFrame == 1,
              let block = sample.dataBuffer else {return}
        var ptr:UnsafeMutablePointer<Int8>?,length = 0
        guard CMBlockBufferGetDataPointer(block,atOffset:0,lengthAtOffsetOut:&length,totalLengthOut:nil,dataPointerOut:&ptr)==0,let ptr else {return}
        let values = UnsafeRawPointer(ptr).assumingMemoryBound(to:Float.self)
        let n = max(1,Int(desc.mSampleRate/100))
        for i in 0..<min(sample.numSamples,length/4) {
            let x = Double(values[i])
            sum += x*x;samples += 1
            if samples == n {
                let value = sqrt(sum/Double(n))
                sum = 0;samples = 0;blocks += 1;peak = max(peak,value)
                let tempo = meter.add(value)
                if blocks%10 == 0 {
                    let strength = min(1,sqrt(peak*3.5));peak = 0
                    DispatchQueue.main.async { [weak self] in
                        guard let self,self.stream === stream else {return}
                        self.levels.send(strength)
                        if let tempo,abs(tempo-(self.detected ?? 0))>=2 {
                            self.detected = tempo;self.status = "Live levels · tempo estimated locally"
                        }
                    }
                }
            }
        }
    }
}

struct TempoControls:View {
    @ObservedObject var rhythm:Rhythm
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Text("\(Int(rhythm.bpm.rounded())) BPM").monospacedDigit().bold()
                Text(rhythm.origin).foregroundStyle(.secondary)
                Spacer()
                Button("Tap tempo",action:rhythm.tap)
                Button("Auto",action:rhythm.automatic)
            }
            Slider(value:Binding(get:{rhythm.bpm},set:rhythm.set),in:45...220,step:1).accessibilityLabel("Tempo")
            Toggle("Live rhythm for this app",isOn:Binding(get:{rhythm.enabled},set:{if $0 {rhythm.start()} else {rhythm.stop()}}))
            Text(rhythm.status.isEmpty ? "Optional system audio access. Analyzes this player’s output locally, including other tabs in the same browser. Nothing is saved." : rhythm.status)
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }
}
