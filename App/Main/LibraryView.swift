import DotHearCore
import SwiftUI

/// The main window. It opens on home (`HomeView`). A meeting, heard or saved, then takes
/// the whole window, with one button back.
struct LibraryView: View {
    @Environment(MeetingSession.self) private var session
    @Environment(Library.self) private var library
    @Environment(DictationSession.self) private var dictation

    var body: some View {
        VStack(spacing: 0) {
            bar
            Divider().overlay(Tokens.line)
            VStack(spacing: 0) {
                if session.showsProblem || library.trouble != nil || library.wordModel != .ready
                    || dictation.needsPasteAccess
                {
                    VStack(spacing: 8) {
                        ProblemBlocks(roomy: true)
                        if dictation.needsPasteAccess { PasteAccessBlock(roomy: true) }
                        if library.wordModel == .downloading {
                            AlertBlock(
                                icon: "arrow.down.to.line", title: "Downloading the word model",
                                text: "Your word list counts from the first meeting after it finishes.",
                                roomy: true
                            ) {}
                        } else if library.wordModel == .failed {
                            AlertBlock(
                                icon: "arrow.down.to.line",
                                title: "The word model could not be downloaded",
                                text: "Check the internet connection. Meetings still work, without your word list.",
                                roomy: true
                            ) {
                                Button("Try again") { library.downloadWordModel() }
                                    .buttonStyle(LineButtonStyle())
                            }
                        }
                        if let trouble = library.trouble {
                            AlertBlock(
                                icon: "folder", title: trouble,
                                text: "Check that \(library.store.folder.shortPath) is there and can be written to.",
                                roomy: true
                            ) {
                                Button("OK") { library.trouble = nil }
                                    .buttonStyle(LineButtonStyle())
                            }
                        }
                    }
                    .padding(EdgeInsets(top: 16, leading: 16, bottom: 0, trailing: 16))
                }
                page
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Tokens.ground)
        }
        .ignoresSafeArea()
        .frame(minWidth: 900, idealWidth: 1040, minHeight: 528, idealHeight: 648)
    }

    // MARK: The bar

    /// The strip beside the window's three buttons: where you are, and the way back.
    private var bar: some View {
        @Bindable var library = library
        return HStack(spacing: 12) {
            if showsLive || library.reading != nil {
                Button {
                    library.showsLive = false
                    library.isReading = false
                } label: {
                    Labeled("Meetings", icon: "chevron.left")
                }
                .buttonStyle(LineButtonStyle())
                .keyboardShortcut("[", modifiers: .command)
                .help("Back to all meetings (⌘[)")
                Spacer(minLength: 0)
            } else {
                SectionSwitch().frame(width: 196)
                Spacer(minLength: 0)
                SearchField(prompt: "Search all meetings", text: $library.query)
                    .frame(width: 250)
                SettingsLink {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 12, weight: .medium))
                        .accessibilityLabel("Settings")
                }
                .buttonStyle(QuietButtonStyle(square: true))
                .help("Settings (⌘,)")
            }
        }
        // The left side clears the window's three buttons.
        .padding(EdgeInsets(top: 0, leading: 84, bottom: 0, trailing: 16))
        .frame(height: 50)
        .background(Tokens.shell)
    }

    /// The window shows the meeting being heard, or what became of it when nothing was
    /// said. A saved meeting takes the page back by being picked.
    private var showsLive: Bool {
        library.showsLive && (session.phase != .idle || session.outcome == .nothingHeard)
    }

    // MARK: The page

    @ViewBuilder private var page: some View {
        if showsLive {
            LiveView()
        } else if let saved = library.reading {
            MeetingPage(saved: saved).id(saved.url)
        } else {
            HomeView()
        }
    }
}
