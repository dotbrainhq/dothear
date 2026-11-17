import Foundation

#if canImport(FoundationModels)
    import FoundationModels
#endif

/// The model that ships with macOS (Apple Intelligence). Nothing is downloaded by dotHear
/// and nothing leaves the Mac.
///
/// Chosen 2026-11-17 after a trial on a 15 minute test meeting (1,000 words) on an M3 Pro:
/// the summary took 8 s and read well, the action items took 5 s in a pass of their own.
/// Asked for both at once it found two actions of nine, which is why `isSmall` is true.
public struct LocalWriter: Writing {
    public enum State: Sendable, Equatable {
        case ready
        /// macOS before 26, or a Mac that cannot run the model.
        case notOnThisMac
        /// Apple Intelligence is turned off in System Settings.
        case turnedOff
        /// macOS is still fetching the model.
        case gettingReady
    }

    public init() {}

    public static var state: State {
        #if canImport(FoundationModels)
            if #available(macOS 26.0, *) {
                switch SystemLanguageModel.default.availability {
                case .available: return .ready
                case .unavailable(.appleIntelligenceNotEnabled): return .turnedOff
                case .unavailable(.modelNotReady): return .gettingReady
                case .unavailable: return .notOnThisMac
                }
            }
        #endif
        return .notOnThisMac
    }

    public var name: String { "The local model" }
    public var sendsTo: String? { nil }
    /// The model holds 8,192 tokens, about 3.5 characters each in a transcript. This leaves
    /// room for the rules and the answer.
    public var roomForText: Int { 16_000 }
    public var isSmall: Bool { true }

    public func write(rules: String, text: String) async throws -> String {
        #if canImport(FoundationModels)
            if #available(macOS 26.0, *) {
                // The transcript is the person's own words, so the looser guard for rewriting
                // given text applies. The strict one refuses ordinary meetings now and then.
                let model = SystemLanguageModel(
                    useCase: .general, guardrails: .permissiveContentTransformations)
                guard model.availability == .available else { throw Rewriter.Failed() }
                let session = LanguageModelSession(model: model, instructions: rules)
                do {
                    let answer = try await session.respond(
                        to: text, options: GenerationOptions(temperature: 0.2))
                    return answer.content
                } catch {
                    throw Rewriter.Failed()
                }
            }
        #endif
        throw Rewriter.Failed()
    }
}
