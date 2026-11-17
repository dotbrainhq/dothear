import AVFoundation
import FluidAudio
import Foundation

// Throwaway proof of concept: mic ("Me") and system audio ("Them") to live text.

setvbuf(stdout, nil, _IOLBF, 0)

struct Options {
    var seconds: Double?
    var file: String?
    var model = "v3"
    var voiceProcessing = false
    var micThreshold: Float = 0.012
    var systemThreshold: Float = 0.004

    init(_ arguments: [String]) {
        var rest = arguments.dropFirst().makeIterator()
        while let flag = rest.next() {
            switch flag {
            case "--seconds": seconds = rest.next().flatMap(Double.init)
            case "--file": file = rest.next()
            case "--model": model = rest.next() ?? model
            case "--vp": voiceProcessing = true
            case "--mic-threshold": micThreshold = rest.next().flatMap(Float.init) ?? micThreshold
            case "--sys-threshold":
                systemThreshold = rest.next().flatMap(Float.init) ?? systemThreshold
            default: note("unknown option \(flag)")
            }
        }
    }
}

func note(_ text: String) {
    FileHandle.standardError.write(Data("  \(text)\n".utf8))
}

func stamp(_ date: Date = Date()) -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm:ss"
    return formatter.string(from: date)
}

func folderBytes(_ url: URL) -> Int {
    let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
    guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys)
    else { return 0 }
    var total = 0
    for case let item as URL in walker {
        let values = try? item.resourceValues(forKeys: Set(keys))
        if values?.isRegularFile == true { total += values?.totalFileAllocatedSize ?? 0 }
    }
    return total
}

struct Job {
    let speaker: String
    let event: Segmenter.Event
    let sequence: Int
}

/// Newest sequence number handed out per speaker, so stale partials can be skipped.
final class Sequencer: @unchecked Sendable {
    private let lock = NSLock()
    private var latest: [String: Int] = [:]

    func next(_ speaker: String) -> Int {
        lock.lock()
        defer { lock.unlock() }
        latest[speaker, default: 0] += 1
        return latest[speaker]!
    }

    func isLatest(_ speaker: String, _ sequence: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return latest[speaker] == sequence
    }
}

struct Stats {
    var delays: [Double] = []
    var asrTimes: [Double] = []
    var partialDelays: [Double] = []
    var audioSeconds = 0.0
    var lines: [String: Int] = [:]

    static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        return values.sorted()[values.count / 2]
    }
}

let options = Options(CommandLine.arguments)

let version: AsrModelVersion
switch options.model {
case "ultra": version = .ultra
case "redux": version = .redux
default: version = .v3
}

let modelFolder = AsrModels.defaultCacheDirectory(for: version)
let alreadyHere = FileManager.default.fileExists(atPath: modelFolder.path)
note("model \(options.model): \(alreadyHere ? "found on disk" : "downloading") at \(modelFolder.path)")
let loadStart = Date()
let models = try await AsrModels.downloadAndLoad(version: version)
let manager = AsrManager(config: .default)
try await manager.loadModels(models)
let megabytes = Double(folderBytes(modelFolder)) / 1_000_000
note(
    String(
        format: "model ready in %.1f s, %.0f MB on disk", Date().timeIntervalSince(loadStart),
        megabytes))

let sequencer = Sequencer()
let (jobs, jobSink) = AsyncStream<Job>.makeStream()

func makeSegmenter(_ speaker: String, threshold: Float) -> Segmenter {
    Segmenter(threshold: threshold) { event in
        jobSink.yield(Job(speaker: speaker, event: event, sequence: sequencer.next(speaker)))
    }
}

let me = makeSegmenter("Me", threshold: options.micThreshold)
let them = makeSegmenter("Them", threshold: options.systemThreshold)
let mic = MicCapture()
var keepAlive: [Any] = []
let tap = SystemTap()

if let file = options.file {
    // Plays a file into the "Them" path at real speed, to test without any permission.
    let audio = try AVAudioFile(forReading: URL(fileURLWithPath: file))
    let resampler = try Resampler(from: audio.processingFormat)
    let rate = audio.processingFormat.sampleRate
    Thread.detachNewThread {
        while let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 1024),
            (try? audio.read(into: buffer)) != nil, buffer.frameLength > 0
        {
            them.push(resampler.convert(buffer))
            Thread.sleep(forTimeInterval: Double(buffer.frameLength) / rate)
        }
        them.push([Float](repeating: 0, count: 16_000))
        Thread.sleep(forTimeInterval: 1.5)
        jobSink.finish()
    }
} else {
    guard await AVCaptureDevice.requestAccess(for: .audio) else {
        note("microphone permission refused. Allow it in System Settings, Privacy, Microphone.")
        exit(1)
    }
    let micQueue = DispatchQueue(label: "com.dothear.poc.mic")
    let micFormat = try mic.start(voiceProcessing: options.voiceProcessing) { samples in
        micQueue.async { me.push(samples) }
    }
    let tapFormat = try tap.start { samples in them.push(samples) }
    note("Me: microphone, \(micFormat). Them: process tap, \(tapFormat). Ctrl+C to stop.")

    let meter = DispatchSource.makeTimerSource(queue: .global())
    meter.schedule(deadline: .now() + 10, repeating: 10)
    meter.setEventHandler {
        note(String(format: "loudest so far: Me %.4f, Them %.4f", me.peak, them.peak))
    }
    meter.resume()

    signal(SIGINT, SIG_IGN)
    signal(SIGTERM, SIG_IGN)
    let stop: @Sendable () -> Void = {
        mic.stop()
        tap.stop()
        jobSink.finish()
    }
    let stoppers = [SIGINT, SIGTERM].map { number in
        let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
        source.setEventHandler(handler: stop)
        source.resume()
        return source
    }
    keepAlive = [meter, stoppers]
    if let seconds = options.seconds {
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds, execute: stop)
    }
}

var stats = Stats()
let minimum = ASRConstants.minimumRequiredSamples(forSampleRate: 16_000)
let layers = await manager.decoderLayerCount

for await job in jobs {
    var samples: [Float]
    let reference: Date
    let isFinal: Bool
    switch job.event {
    case .partial(let audio, let captured):
        guard sequencer.isLatest(job.speaker, job.sequence) else { continue }
        (samples, reference, isFinal) = (audio, captured, false)
    case .final(let audio, let speechEnded):
        (samples, reference, isFinal) = (audio, speechEnded, true)
    }
    let audioSeconds = Double(samples.count) / 16_000
    if samples.count < minimum {
        samples.append(contentsOf: [Float](repeating: 0, count: minimum - samples.count))
    }

    let started = Date()
    var state = TdtDecoderState.make(decoderLayers: layers)
    guard let result = try? await manager.transcribe(samples, decoderState: &state) else { continue }
    let text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { continue }
    let asr = Date().timeIntervalSince(started)
    let delay = Date().timeIntervalSince(reference)
    let name = job.speaker.padding(toLength: 4, withPad: " ", startingAt: 0)

    if isFinal {
        stats.delays.append(delay)
        stats.asrTimes.append(asr)
        stats.audioSeconds += audioSeconds
        stats.lines[job.speaker, default: 0] += 1
        print(
            String(
                format: "%@  %@  %@   [audio %.1f s, model %.2f s, delay %.2f s]", stamp(), name,
                text, audioSeconds, asr, delay))
    } else {
        stats.partialDelays.append(delay)
        print("\(stamp())  \(name)  … \(text)")
    }
}

let modelTotal = stats.asrTimes.reduce(0, +)
print("")
print("Summary")
print("  lines: Me \(stats.lines["Me", default: 0]), Them \(stats.lines["Them", default: 0])")
print(
    String(
        format: "  delay from end of speech to final text: median %.2f s, worst %.2f s",
        Stats.median(stats.delays), stats.delays.max() ?? 0))
print(
    String(
        format: "  delay from capture to partial text: median %.2f s",
        Stats.median(stats.partialDelays)))
print(
    String(
        format: "  model time per line: median %.2f s, %.0fx faster than real time",
        Stats.median(stats.asrTimes), modelTotal > 0 ? stats.audioSeconds / modelTotal : 0))
print(String(format: "  model on disk: %.0f MB (%@)", megabytes, options.model))
exit(0)
