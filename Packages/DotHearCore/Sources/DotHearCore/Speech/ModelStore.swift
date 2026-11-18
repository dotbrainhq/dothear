import FluidAudio
import Foundation

/// The speech model on disk: is it here, how big is it, fetch it, remove it, load it.
public struct ModelStore: Sendable {
    /// What a first download brings in. Shown before the download starts.
    public static var approximateDownloadBytes: Int { SpeechModel.current().approximateBytes }

    public struct Progress: Sendable {
        /// 0 to 1.
        public var fraction: Double
        /// True once the files are here and the Mac is preparing them, which has no steady pace.
        public var isPreparing: Bool
    }

    /// The loaded speech side, ready for a `Listener`.
    public struct Loaded: Sendable {
        public let transcriber: any Transcriber
        /// Set for Parakeet, the only engine the word model can check.
        let manager: AsrManager?
        let voiceDetector: VadManager
        var checksWordList = true
        public var cutterSettings = UtteranceCutter.Settings()

        /// A transcriber that also checks each sentence for the person's own words. Falls back
        /// to the plain one when the list is empty or the word model is not on this Mac.
        public func transcriber(knowing words: [String]) async -> any Transcriber {
            guard let manager, checksWordList, !words.isEmpty,
                ModelStore().isWordModelDownloaded,
                let models = try? await CtcModels.downloadAndLoad(variant: ModelStore.wordModel),
                let session = try? await VocabularyBoostingSession(
                    vocabulary: CustomVocabularyContext(
                        terms: words.map { CustomVocabularyTerm(text: $0) }),
                    ctcModels: models, thresholds: ModelStore.wordThresholds)
            else { return transcriber }
            return await ParakeetTranscriber(manager: manager, words: session)
        }

        public func makeVoiceDetector() -> any VoiceDetector {
            SileroVoiceDetector(manager: voiceDetector)
        }
    }

    public let model: SpeechModel

    /// The small second model that listens for the words on the person's list.
    static let wordModel = CtcModelVariant.ctc110m
    /// What the word model takes on disk, measured 2026-11-17.
    public static let approximateWordModelBytes = 114_000_000
    /// Tried on 2026-11-17 against seven minutes of read speech with fifteen listed words. The
    /// library's own defaults also changed ordinary words into listed ones ("words" became
    /// "WordPress"); its strict setting left a misheard name and product name alone. These fixed
    /// both and changed no word that was heard right.
    static let wordThresholds = VocabularyBoostingSession.Thresholds(cbw: 2, minSimilarity: 0.6)

    public init(model: SpeechModel = .current()) {
        self.model = model
    }

    /// When the files arrived on this Mac, read from the folder itself.
    public var downloaded: Date? {
        guard isDownloaded else { return nil }
        return (try? folder.resourceValues(forKeys: [.creationDateKey]))?.creationDate
    }

    public var wordModelDownloaded: Date? {
        guard isWordModelDownloaded else { return nil }
        let folder = CtcModels.defaultCacheDirectory(for: Self.wordModel)
        return (try? folder.resourceValues(forKeys: [.creationDateKey]))?.creationDate
    }

    public var folder: URL {
        switch model.engine {
        case .parakeet(let version): AsrModels.defaultCacheDirectory(for: version)
        case .senseVoice: SenseVoiceTranscriber.folder
        case .whisper: WhisperTranscriber.folder
        }
    }

    /// True when every file the model needs is on disk. A half-finished download is false.
    public var isDownloaded: Bool {
        switch model.engine {
        case .parakeet(let version): AsrModels.modelsExist(at: folder, version: version)
        case .senseVoice: SenseVoiceTranscriber.isDownloaded
        case .whisper: WhisperTranscriber.isDownloaded
        }
    }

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
        switch model.engine {
        case .parakeet(let version):
            try await AsrModels.download(version: version) { update in
                progress(Self.progress(from: update))
            }
        case .senseVoice:
            try await SenseVoiceTranscriber.download { update in
                progress(Self.progress(from: update))
            }
            // The first load in an app takes minutes while the Mac prepares the model.
            // Doing it here keeps that wait out of the first meeting.
            progress(Progress(fraction: 1, isPreparing: true))
            _ = try await SenseVoiceTranscriber.load { _ in }
        case .whisper:
            try await WhisperTranscriber.download { progress(Progress(fraction: $0, isPreparing: false)) }
            progress(Progress(fraction: 1, isPreparing: true))
            _ = try await WhisperTranscriber.load()
        }
    }

    public var isWordModelDownloaded: Bool {
        CtcModels.modelsExist(at: CtcModels.defaultCacheDirectory(for: Self.wordModel))
    }

    /// Fetches the word model. Only ever called because the person asked for a word list.
    public func downloadWordModel() async throws {
        try await CtcModels.download(variant: Self.wordModel)
    }

    /// Removes the word model from disk. The word list itself is left alone.
    public func deleteWordModel() throws {
        let folder = CtcModels.defaultCacheDirectory(for: Self.wordModel)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }

    /// Loads the model and the voice detector. Downloads first when something is missing.
    public func load(
        progress: @escaping @Sendable (Progress) -> Void = { _ in }
    ) async throws -> Loaded {
        let transcriber: any Transcriber
        var manager: AsrManager?
        switch model.engine {
        case .parakeet(let version):
            let models = try await AsrModels.downloadAndLoad(version: version) { update in
                progress(Self.progress(from: update))
            }
            let parakeet = AsrManager(config: .default)
            try await parakeet.loadModels(models)
            manager = parakeet
            transcriber = await ParakeetTranscriber(manager: parakeet)
        case .senseVoice:
            transcriber = try await SenseVoiceTranscriber.load { update in
                progress(Self.progress(from: update))
            }
        case .whisper:
            if !WhisperTranscriber.isDownloaded { try await download(progress: progress) }
            progress(Progress(fraction: 1, isPreparing: true))
            transcriber = try await WhisperTranscriber.load(language: WhisperLanguage.current())
        }
        return Loaded(
            transcriber: transcriber, manager: manager,
            voiceDetector: try await VadManager(), checksWordList: model.checksWordList,
            cutterSettings: model.cutterSettings)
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
