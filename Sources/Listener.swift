import AVFoundation
import AppKit
import CoreAudio
import NaturalLanguage
import Speech

// Hears the words of the song in the player's own output, on this Mac.
// The last few seconds stay in memory and nothing is written or sent.
@available(macOS 26,*)
enum Ear {
    // Recognized words begin a little before the sound does.
    private static let early = 0.06
    static func words(_ samples:[Float],rate:Double,locale:Locale) async throws -> [Heard] {
        let model = SpeechTranscriber(locale:locale,transcriptionOptions:[],reportingOptions:[],attributeOptions:[.audioTimeRange,.transcriptionConfidence])
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith:[model]),
              let source = AVAudioFormat(standardFormatWithSampleRate:rate,channels:1),
              let input = AVAudioPCMBuffer(pcmFormat:source,frameCapacity:AVAudioFrameCount(samples.count)),
              let converter = AVAudioConverter(from:source,to:format),
              let output = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(Double(samples.count)*format.sampleRate/rate)+4096)
        else {return []}
        input.frameLength = AVAudioFrameCount(samples.count)
        // A player that is turned down is just as easy to follow.
        let gain = min(60,0.8/max(0.0001,samples.reduce(0) {max($0,abs($1))}))
        for (n,value) in samples.enumerated() {input.floatChannelData![0][n] = value*gain}
        var given = false, problem:NSError?
        converter.convert(to:output,error:&problem) {_,status in
            if given {status.pointee = .endOfStream;return nil}
            given = true;status.pointee = .haveData;return input
        }
        if let problem {throw problem}
        let analyzer = SpeechAnalyzer(modules:[model])
        let (stream,feed) = AsyncStream.makeStream(of:AnalyzerInput.self)
        let reading = Task {
            var found = [Heard]()
            for try await result in model.results {
                for run in result.text.runs {
                    guard let range = run.audioTimeRange else {continue}
                    let tokens = String(result.text[run.range].characters).split(whereSeparator:{$0.isWhitespace})
                    for (n,token) in tokens.enumerated() {
                        let key = WordTimes.key(token), part = range.duration.seconds/Double(tokens.count)
                        if !key.isEmpty {found.append(Heard(key:key,start:range.start.seconds+early+part*Double(n),end:range.start.seconds+part*Double(n+1),confidence:run.transcriptionConfidence ?? 0))}
                    }
                }
            }
            return found
        }
        do {
            try await analyzer.start(inputSequence:stream)
            feed.yield(AnalyzerInput(buffer:output));feed.finish()
            try await analyzer.finalizeAndFinishThroughEndOfInput()
        } catch {feed.finish();reading.cancel();await analyzer.cancelAndFinishNow();throw error}
        return try await reading.value
    }
    // Lyrics are short and repeat a lot, which misleads a single guess for the
    // whole text. Let every different line vote instead.
    static func language(_ lyrics:String,among known:Set<String>)->String {
        var votes = [String:Double]()
        let reader = NLLanguageRecognizer()
        for line in Set(lyrics.split(separator:"\n")) where line.count>=8 {
            reader.reset();reader.processString(String(line))
            for (language,share) in reader.languageHypotheses(withMaximum:4) {
                let code = String(language.rawValue.prefix {$0 != "-"})
                if known.contains(code) {votes[code,default:0] += share*Double(min(40,line.count))}
            }
        }
        return votes.max {$0.value<$1.value}?.key ?? "en"
    }
    // The speech model for the language of the lyrics. macOS keeps it.
    static func prepare(_ lyrics:String) async throws -> Locale? {
        guard SpeechTranscriber.isAvailable else {return nil}
        let known = Set(await SpeechTranscriber.supportedLocales.compactMap {$0.language.languageCode?.identifier})
        let code = language(lyrics,among:known)
        let region = ["en":"US","es":"ES","fr":"FR","de":"DE","pt":"BR","it":"IT","zh":"CN"][code].map {"_"+$0} ?? ""
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo:Locale(identifier:code+region)) else {return nil}
        let model = SpeechTranscriber(locale:locale,transcriptionOptions:[],reportingOptions:[],attributeOptions:[.audioTimeRange])
        if let request = try await AssetInventory.assetInstallationRequest(supporting:[model]) {try await request.downloadAndInstall()}
        return locale
    }
}

// A private tap on one app's output. It never touches the microphone.
@available(macOS 14.4,*)
final class Tap {
    private var tap = AudioObjectID(kAudioObjectUnknown), device = AudioObjectID(kAudioObjectUnknown)
    private var proc:AudioDeviceIOProcID?
    private let queue = DispatchQueue(label:"Afterglow.tap",qos:.userInitiated)
    private let lock = NSLock()
    private var ring = [Float](), clock = 0.0, silent = 0
    private(set) var rate = 48000.0
    private let keep = 26.0

    static func processes(_ bundle:String)->[AudioObjectID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var a = AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyProcessObjectList,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
        var n:UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system,&a,0,nil,&n) == noErr,n>0 else {return []}
        var ids = [AudioObjectID](repeating:0,count:Int(n)/4)
        guard AudioObjectGetPropertyData(system,&a,0,nil,&n,&ids) == noErr else {return []}
        return ids.filter { id in
            var b = AudioObjectPropertyAddress(mSelector:kAudioProcessPropertyBundleID,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
            var name:Unmanaged<CFString>?,size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard withUnsafeMutablePointer(to:&name,{AudioObjectGetPropertyData(id,&b,0,nil,&size,$0)}) == noErr,
                  let found = name?.takeRetainedValue() as String? else {return false}
            // Browsers play sound from a helper process.
            return found == bundle || found.hasPrefix(bundle+".") || (bundle.hasPrefix("com.apple.Safari") && found.hasPrefix("com.apple.WebKit"))
        }
    }
    func start(_ bundle:String)->Bool {
        let list = Self.processes(bundle)
        guard !list.isEmpty else {return false}
        let what = CATapDescription(monoMixdownOfProcesses:list)
        what.uuid = UUID();what.isPrivate = true;what.muteBehavior = .unmuted
        guard AudioHardwareCreateProcessTap(what,&tap) == noErr else {return false}
        var a = AudioObjectPropertyAddress(mSelector:kAudioTapPropertyFormat,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
        var format = AudioStreamBasicDescription(),size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        guard AudioObjectGetPropertyData(tap,&a,0,nil,&size,&format) == noErr,format.mFormatFlags & kAudioFormatFlagIsFloat != 0 else {stop();return false}
        rate = format.mSampleRate
        let plan:[String:Any] = [
            kAudioAggregateDeviceNameKey:"Afterglow",kAudioAggregateDeviceUIDKey:UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey:true,kAudioAggregateDeviceTapAutoStartKey:true,
            kAudioAggregateDeviceTapListKey:[[kAudioSubTapUIDKey:what.uuid.uuidString,kAudioSubTapDriftCompensationKey:false]]]
        guard AudioHardwareCreateAggregateDevice(plan as CFDictionary,&device) == noErr else {stop();return false}
        let status = AudioDeviceCreateIOProcIDWithBlock(&proc,device,queue) { [weak self] _,input,time,_,_ in
            self?.take(input,time.pointee)
        }
        guard status == noErr,AudioDeviceStart(device,proc) == noErr else {stop();return false}
        return true
    }
    private func take(_ list:UnsafePointer<AudioBufferList>,_ time:AudioTimeStamp) {
        guard let buffer = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating:list)).first,let data = buffer.mData else {return}
        let step = max(1,Int(buffer.mNumberChannels)),count = Int(buffer.mDataByteSize)/4/step
        let values = data.assumingMemoryBound(to:Float.self)
        // The moment these samples were played, on the wall clock.
        let age = time.mFlags.contains(.hostTimeValid) ? Double(AudioConvertHostTimeToNanos(AudioGetCurrentHostTime()))/1e9-Double(AudioConvertHostTimeToNanos(time.mHostTime))/1e9:0
        let start = Date().timeIntervalSince1970-age
        lock.lock();defer {lock.unlock()}
        if !ring.isEmpty && abs(start-(clock+Double(ring.count)/rate))>0.08 {ring.removeAll(keepingCapacity:true)}
        if ring.isEmpty {clock = start}
        var loud = false
        for i in 0..<count {let v = values[i*step];if v != 0 {loud = true};ring.append(v)}
        silent = loud ? 0:silent+count
        let limit = Int(keep*rate)
        if ring.count>limit+Int(rate*4) {
            let extra = ring.count-limit
            ring.removeFirst(extra);clock += Double(extra)/rate
        }
    }
    func recent(since:Date)->(samples:[Float],start:Date,rate:Double,silence:Double) {
        lock.lock();defer {lock.unlock()}
        let skip = min(ring.count,max(0,Int((since.timeIntervalSince1970-clock)*rate)))
        return (Array(ring[skip...]),Date(timeIntervalSince1970:clock+Double(skip)/rate),rate,Double(silent)/rate)
    }
    func stop() {
        if device != kAudioObjectUnknown {
            if let proc {AudioDeviceStop(device,proc);AudioDeviceDestroyIOProcID(device,proc)}
            AudioHardwareDestroyAggregateDevice(device)
        }
        if tap != kAudioObjectUnknown {AudioHardwareDestroyProcessTap(tap)}
        proc = nil;device = AudioObjectID(kAudioObjectUnknown);tap = AudioObjectID(kAudioObjectUnknown)
        lock.lock();ring = [];silent = 0;lock.unlock()
    }
    deinit {stop()}
}
