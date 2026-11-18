import FluidAudio
import Foundation

/// SenseVoice Small through FluidAudio. Runs on this Mac only.
struct SenseVoiceTranscriber: Transcriber {
    /// The smaller build. It scored the same as the full one on 2026-11-18.
    private static let precision = SenseVoiceEncoderPrecision.int8
    /// Asks the model for punctuation and written numbers ("6" and not "six").
    private static let withPunctuation: Int32 = 14
    /// The model takes 0.2 s to 30 s of audio and fails outside that.
    private static let minimumSamples = 3200
    private static let maximumSamples = 480_000

    private let manager: SenseVoiceManager

    static var folder: URL {
        URL.applicationSupportDirectory
            .appending(path: "FluidAudio/Models")
            .appending(path: Repo.senseVoiceSmall.folderName, directoryHint: .isDirectory)
    }

    static var isDownloaded: Bool {
        SenseVoiceModels.modelsExist(at: folder, precision: precision)
    }

    static func download(progress: @escaping @Sendable (DownloadProgress) -> Void) async throws {
        _ = try await SenseVoiceModels.download(precision: precision, progressHandler: progress)
    }

    static func load(
        progress: @escaping @Sendable (DownloadProgress) -> Void
    ) async throws -> SenseVoiceTranscriber {
        let models = try await SenseVoiceModels.downloadAndLoad(
            precision: precision, progressHandler: progress)
        return SenseVoiceTranscriber(
            manager: SenseVoiceManager(models: models, textNorm: withPunctuation))
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        var audio = Array(samples.prefix(Self.maximumSamples))
        if audio.count < Self.minimumSamples {
            audio.append(contentsOf: [Float](repeating: 0, count: Self.minimumSamples - audio.count))
        }
        return try await manager.transcribe(audio: audio)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
