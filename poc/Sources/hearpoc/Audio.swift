import AVFoundation
import CoreAudio

let targetFormat = AVAudioFormat(
    commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false)!

struct PocError: Error, CustomStringConvertible {
    let description: String
    init(_ text: String) { description = text }
}

/// Converts buffers of one fixed input format to 16 kHz mono Float32.
final class Resampler {
    private let converter: AVAudioConverter
    private let ratio: Double

    init(from format: AVAudioFormat) throws {
        guard let made = AVAudioConverter(from: format, to: targetFormat) else {
            throw PocError("no converter from \(format)")
        }
        converter = made
        ratio = 16_000 / format.sampleRate
    }

    func convert(_ input: AVAudioPCMBuffer) -> [Float] {
        let capacity = AVAudioFrameCount(Double(input.frameLength) * ratio) + 32
        guard input.frameLength > 0,
            let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity)
        else { return [] }
        var fed = false
        var failure: NSError?
        converter.convert(to: output, error: &failure) { _, status in
            if fed {
                status.pointee = .noDataNow
                return nil
            }
            fed = true
            status.pointee = .haveData
            return input
        }
        guard failure == nil, let channel = output.floatChannelData else { return [] }
        return Array(UnsafeBufferPointer(start: channel[0], count: Int(output.frameLength)))
    }
}

/// "Me": the default input device through AVAudioEngine.
final class MicCapture {
    private let engine = AVAudioEngine()

    func start(voiceProcessing: Bool, onSamples: @escaping ([Float]) -> Void) throws -> String {
        let input = engine.inputNode
        if voiceProcessing { try input.setVoiceProcessingEnabled(true) }
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { throw PocError("no microphone input format") }
        let resampler = try Resampler(from: format)
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { buffer, _ in
            onSamples(resampler.convert(buffer))
        }
        engine.prepare()
        try engine.start()
        return "\(Int(format.sampleRate)) Hz, \(format.channelCount) ch"
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }
}

/// "Them": everything the Mac plays, through a Core Audio process tap. No audio driver.
final class SystemTap {
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "com.dothear.poc.tap")

    func start(onSamples: @escaping ([Float]) -> Void) throws -> String {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.uuid = UUID()
        description.name = "dotHear proof of concept"
        description.isPrivate = true
        description.muteBehavior = .unmuted
        try check(AudioHardwareCreateProcessTap(description, &tapID), "create process tap")

        var asbd = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioTapPropertyFormat,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        try check(
            AudioObjectGetPropertyData(tapID, &address, 0, nil, &size, &asbd), "read tap format")
        guard let format = AVAudioFormat(streamDescription: &asbd) else {
            throw PocError("tap format not usable")
        }
        let resampler = try Resampler(from: format)

        let outputUID = try defaultOutputUID()
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "dotHear POC tap",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [
                [
                    kAudioSubTapDriftCompensationKey: true,
                    kAudioSubTapUIDKey: description.uuid.uuidString,
                ]
            ],
        ]
        try check(
            AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID),
            "create aggregate device")

        try check(
            AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, queue) {
                _, inputData, _, _, _ in
                guard
                    let buffer = AVAudioPCMBuffer(
                        pcmFormat: format, bufferListNoCopy: inputData, deallocator: nil)
                else { return }
                onSamples(resampler.convert(buffer))
            }, "create IO proc")
        try check(AudioDeviceStart(aggregateID, procID), "start tap device")
        return "\(Int(format.sampleRate)) Hz, \(format.channelCount) ch"
    }

    func stop() {
        if aggregateID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateID, procID)
            if let procID { AudioDeviceDestroyIOProcID(aggregateID, procID) }
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
    }

    private func defaultOutputUID() throws -> String {
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        try check(
            AudioObjectGetPropertyData(
                AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &deviceID),
            "find output device")
        var uid: CFString = "" as CFString
        size = UInt32(MemoryLayout<CFString>.size)
        address.mSelector = kAudioDevicePropertyDeviceUID
        try withUnsafeMutablePointer(to: &uid) { pointer in
            try check(
                AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, pointer),
                "read output device UID")
        }
        return uid as String
    }

    private func check(_ status: OSStatus, _ step: String) throws {
        guard status == noErr else { throw PocError("\(step) failed (OSStatus \(status))") }
    }
}
