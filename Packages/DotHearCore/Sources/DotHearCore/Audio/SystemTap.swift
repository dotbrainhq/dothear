import AVFoundation
import CoreAudio

/// "Them": everything the Mac plays, as a stream of 16 kHz mono samples.
/// Uses a Core Audio process tap, so no audio driver is installed.
/// Rebuilds itself when the output device changes.
public final class SystemTap: @unchecked Sendable {
    // All state below is touched on `queue` only.
    private let queue = DispatchQueue(label: "com.dothear.tap")
    private let ioQueue = DispatchQueue(label: "com.dothear.tap.io")
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var procID: AudioDeviceIOProcID?
    private var continuation: AsyncStream<[Float]>.Continuation?
    private var deviceListener: AudioObjectPropertyListenerBlock?

    private var outputDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)

    public init() {}

    /// Starts the tap. The stream ends when `stop()` is called.
    public func start() throws -> AsyncStream<[Float]> {
        try queue.sync {
            guard continuation == nil else { throw AudioError("system audio already started") }
            let (stream, sink) = AsyncStream<[Float]>.makeStream()
            continuation = sink
            do {
                try build()
            } catch {
                tearDown()
                continuation = nil
                throw error
            }
            let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                self?.rebuild()
            }
            deviceListener = listener
            AudioObjectAddPropertyListenerBlock(
                AudioObjectID(kAudioObjectSystemObject), &outputDeviceAddress, queue, listener)
            return stream
        }
    }

    public func stop() {
        queue.sync {
            if let deviceListener {
                AudioObjectRemovePropertyListenerBlock(
                    AudioObjectID(kAudioObjectSystemObject), &outputDeviceAddress, queue,
                    deviceListener)
            }
            deviceListener = nil
            tearDown()
            continuation?.finish()
            continuation = nil
        }
    }

    /// Runs on `queue` when the output device changes.
    private func rebuild() {
        guard continuation != nil else { return }
        tearDown()
        // A device that is mid-switch can refuse once; the next change tries again.
        try? build()
    }

    private func build() throws {
        let description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        description.uuid = UUID()
        description.name = "dotHear"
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
            throw AudioError("tap format not usable")
        }
        let resampler = try Resampler(from: format)

        let outputUID = try defaultOutputUID()
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "dotHear",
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

        let sink = continuation
        try check(
            AudioDeviceCreateIOProcIDWithBlock(&procID, aggregateID, ioQueue) {
                _, inputData, _, _, _ in
                guard
                    let buffer = AVAudioPCMBuffer(
                        pcmFormat: format, bufferListNoCopy: inputData, deallocator: nil)
                else { return }
                sink?.yield(resampler.convert(buffer))
            }, "create IO proc")
        try check(AudioDeviceStart(aggregateID, procID), "start tap device")
    }

    private func tearDown() {
        if aggregateID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateID, procID)
            if let procID { AudioDeviceDestroyIOProcID(aggregateID, procID) }
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
        procID = nil
    }

    private func defaultOutputUID() throws -> String {
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = outputDeviceAddress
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
        guard status == noErr else { throw AudioError("\(step) failed (OSStatus \(status))") }
    }
}
