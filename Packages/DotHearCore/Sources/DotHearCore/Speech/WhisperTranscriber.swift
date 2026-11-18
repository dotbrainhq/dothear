import Foundation
import WhisperKit

/// Whisper large-v3 turbo through WhisperKit. Runs on this Mac only.
actor WhisperTranscriber: Transcriber {
    /// The 632 MB build of large-v3 turbo.
    private static let variant = "large-v3-v20240930_turbo_632MB"

    /// WhisperKit is a plain class. Every call to it goes through `tail`, one at a time.
    private struct Engine: @unchecked Sendable {
        let kit: WhisperKit
    }

    private let engine: Engine
    private var tail: Task<Void, Never>?

    private init(kit: WhisperKit) {
        engine = Engine(kit: kit)
    }

    static var folder: URL {
        URL.applicationSupportDirectory.appending(
            path: "dotHear/Models/whisper", directoryHint: .isDirectory)
    }

    private static var modelFolder: URL {
        folder.appending(path: "models/argmaxinc/whisperkit-coreml/openai_whisper-\(variant)")
    }

    /// Written last, so a download that stopped halfway does not count.
    private static var finished: URL { folder.appending(path: "downloaded") }

    static var isDownloaded: Bool { FileManager.default.fileExists(atPath: finished.path) }

    /// - Parameter progress: 0 to 1.
    static func download(progress: @escaping @Sendable (Double) -> Void) async throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        _ = try await WhisperKit.download(variant: variant, downloadBase: folder) { update in
            progress(update.fractionCompleted)
        }
        // The word pieces come from a second place. Fetching them now means loading
        // never needs the network.
        _ = try await ModelUtilities.loadTokenizer(for: .largev3, tokenizerFolder: folder)
        try Data().write(to: finished)
    }

    static func load() async throws -> WhisperTranscriber {
        let config = WhisperKitConfig(
            modelFolder: modelFolder.path, tokenizerFolder: folder, verbose: false,
            logLevel: .error, load: true, download: false)
        return WhisperTranscriber(kit: try await WhisperKit(config))
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        let previous = tail
        let engine = engine
        let work = Task {
            await previous?.value
            var options = DecodingOptions()
            // The language is worked out again for every sentence.
            options.detectLanguage = true
            options.skipSpecialTokens = true
            options.withoutTimestamps = true
            let results = try await engine.kit.transcribe(
                audioArray: samples, decodeOptions: options)
            return results.map(\.text).joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        tail = Task { _ = try? await work.value }
        return try await work.value
    }
}
