import AppKit
import DotHearCore
import SwiftUI

/// The person's summary templates, the one used for every meeting, and the one on screen.
@Observable
final class Templates {
    static let everyKey = "summaryTemplate"

    private(set) var store: TemplateStore
    private(set) var own: [SummaryTemplate] = []
    /// True while the main window shows templates.
    var isShown = false
    /// True while one template is the page; false on the list.
    var isEditing = false
    var selection = SummaryTemplate.standard.id
    /// Set when a template file could not be written or removed. Shown once, in plain words.
    var trouble: String?
    /// The template for summaries nobody picked one for.
    var everyID: String {
        didSet { UserDefaults.standard.set(everyID, forKey: Self.everyKey) }
    }

    init() {
        let defaults = UserDefaults.standard
        var folder = Library.companion("Templates", of: Library.chosenFolder)
        #if DEBUG
            // `-templatesFolder <path>` keeps a check away from the person's own templates.
            if let path = defaults.string(forKey: "templatesFolder") {
                folder = URL(filePath: path, directoryHint: .isDirectory)
            }
        #endif
        store = TemplateStore(folder: folder)
        everyID = defaults.string(forKey: Self.everyKey) ?? SummaryTemplate.standard.id
        reload()
        #if DEBUG
            // `-show templates` opens on the list; `-templateFile <file>` on one template.
            isShown = defaults.string(forKey: "show") == "templates"
            if let picked = defaults.string(forKey: "templateFile") {
                selection = picked
                isShown = true
                isEditing = true
            }
        #endif
    }

    var all: [SummaryTemplate] { own + SummaryTemplate.builtIn }
    var selected: SummaryTemplate { template(selection) }
    var every: SummaryTemplate { template(everyID) }

    /// The template with this id, or Standard when its file is gone.
    func template(_ id: String?) -> SummaryTemplate { SummaryTemplate.pick(id, from: all) }

    /// The template a summary was written with, when it is still here under that name.
    func template(named name: String?) -> SummaryTemplate? {
        guard let name else { return nil }
        return all.first { $0.name == name }
    }

    /// The meetings folder changed, and templates live beside the meetings.
    func follow(_ meetings: URL) {
        #if DEBUG
            if UserDefaults.standard.string(forKey: "templatesFolder") != nil { return }
        #endif
        store = TemplateStore(folder: Library.companion("Templates", of: meetings, from: store.folder))
        isEditing = false
        reload()
    }

    /// Reads the folder again: the files can be edited in any other app.
    func reload() {
        own = store.all()
    }

    func create() {
        do {
            open(try store.create(named: "New template"))
        } catch {
            trouble = "The template could not be created."
        }
    }

    func copy(_ template: SummaryTemplate) {
        do {
            open(try store.copy(of: template))
        } catch {
            trouble = "The template could not be copied."
        }
    }

    func save(_ template: SummaryTemplate) {
        do {
            try store.save(template)
            reload()
        } catch {
            trouble = "The template could not be saved."
        }
    }

    func moveToTrash(_ template: SummaryTemplate) {
        do {
            try store.moveToTrash(template)
            if everyID == template.id { everyID = SummaryTemplate.standard.id }
            selection = SummaryTemplate.standard.id
            isEditing = false
            reload()
        } catch {
            trouble = "The template could not be moved to the Trash."
        }
    }

    func showFolder() {
        try? FileManager.default.createDirectory(at: store.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(store.folder)
    }

    private func open(_ template: SummaryTemplate) {
        reload()
        selection = template.id
        isEditing = true
    }
}
