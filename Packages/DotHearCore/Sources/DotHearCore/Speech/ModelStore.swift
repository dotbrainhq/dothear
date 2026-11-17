import FluidAudio
import Foundation

/// The speech model on disk: is it here, how big is it, fetch it, remove it, load it.
public struct ModelStore: Sendable {
    /// What a first download brings in, measured 2026-11-17. Shown before the download starts.
    public static let approximateDownloadBytes = 493_000_000

    public struct Progress: Sendable {
        /// 0 to 1.
        public var fraction: Double
        /// True once the files are here and the Mac is preparing them, which has no steady pace.
        public var isPreparing: Bool
    }

    /// The loaded speech side, ready for a `Listener`.
    public struct Loaded: Sendable {
        public let transcriber: ParakeetTranscriber
        let voiceDetector: VadManager

        public func makeVoiceDetector() -> any VoiceDetector {
            SileroVoiceDetector(manager: voiceDetector)
        }
    }

    private let version = AsrModelVersion.v3

    public init() {}

    public var folder: URL { AsrModels.defaultCacheDirectory(for: version) }

    /// True when every file the model needs is on disk. A half-finished download is false.
    public var isDownloaded: Bool { AsrModels.modelsExist(at: folder, version: version) }

    public var bytesOnDisk: Int {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        guard
            let walker = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: keys)
        else { return 0 }
        var total = 0
        for case let item as URL in walker {
            let values = try? item.resourceValues(forKeys: Set(keys))
            if values?.isRegularFile == true { total += values?.totalFileAllocatedSize ?? 0 }
        }
        return total
    }

    /// Fetches the model. Safe to call again after a failure: it carries on from the bytes already here.
    public func download(progress: @escaping @Sendable (Progress) -> Void) async throws {
        try await AsrModels.download(version: version) { update in
            progress(Self.progress(from: update))
        }
    }

    /// Loads the model and the voice detector. Downloads first when something is missing.
    public func load(
        progress: @escaping @Sendable (Progress) -> Void = { _ in }
    ) async throws -> Loaded {
        let models = try await AsrModels.downloadAndLoad(version: version) { update in
            progress(Self.progress(from: update))
        }
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        return Loaded(
            transcriber: await ParakeetTranscriber(manager: manager),
            voiceDetector: try await VadManager())
    }

    /// Removes the model from disk.
    public func delete() throws {
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }

    private static func progress(from update: DownloadProgress) -> Progress {
        if case .compiling = update.phase {
            return Progress(fraction: update.fractionCompleted, isPreparing: true)
        }
        return Progress(fraction: update.fractionCompleted, isPreparing: false)
    }
}
