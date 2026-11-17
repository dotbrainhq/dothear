import DotHearCore
import SwiftUI

/// Meetings or Skills: the two things the one main window shows.
struct SectionSwitch: View {
    @Environment(Skills.self) private var skills

    var body: some View {
        HStack(spacing: 2) {
            side("Meetings", isOn: !skills.isShown) { skills.isShown = false }
            side("Skills", isOn: skills.isShown) {
                skills.reload()
                skills.isShown = true
            }
        }
        .padding(2)
        .background(Tokens.lineSoft, in: RoundedRectangle(cornerRadius: 8))
    }

    private func side(_ words: String, isOn: Bool, show: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6)
        return Button(action: show) {
            Text(words)
                .font(Tokens.body)
                .foregroundStyle(isOn ? Tokens.ink : Tokens.ink2)
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                .background(isOn ? Tokens.raised : .clear, in: shape)
                .overlay(shape.strokeBorder(isOn ? Tokens.line : .clear, lineWidth: 1))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .modifier(KeyboardRing(radius: 6))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The strip beside the window's three buttons on Meetings and on Skills, so the switch
/// and Settings stay where they are when the page under them changes.
struct SectionBar<Extra: View>: View {
    @ViewBuilder var extra: Extra

    var body: some View {
        HStack(spacing: 12) {
            SectionSwitch().frame(width: 196)
            Spacer(minLength: 0)
            extra
            SettingsLink {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .medium))
                    .accessibilityLabel("Settings")
            }
            .buttonStyle(QuietButtonStyle(square: true))
            .help("Settings (⌘,)")
        }
        .modifier(WindowBar())
    }
}

/// The bar's place: it clears the window's three buttons on the left.
struct WindowBar: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(EdgeInsets(top: 0, leading: 84, bottom: 0, trailing: 16))
            .frame(height: 50)
            .background(Tokens.shell)
    }
}

/// "On this Mac only", until the person chose an agent as the writer. From then on it
/// says what goes to that agent's company.
struct WhereWordsGo: View {
    @Environment(Skills.self) private var skills

    var body: some View {
        if let provider = skills.rewriter?.sendsTo {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill").font(.system(size: 11)).foregroundStyle(Tokens.ok)
                    Text("Meetings stay on this Mac").font(Tokens.label).foregroundStyle(Tokens.ink)
                }
                Text("Polished dictation goes to \(provider). A summary goes there only when you ask for one.")
                    .font(Tokens.small)
                    .foregroundStyle(Tokens.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        } else {
            Stay()
        }
    }
}

/// Picks the skill for apps that have none of their own.
struct EverywhereSkillPicker: View {
    @Environment(Skills.self) private var skills

    var body: some View {
        @Bindable var skills = skills
        Picker("Skill for apps with no skill of their own", selection: $skills.everywhereID) {
            ForEach(skills.all) { skill in
                Text(skill.name).tag(skill.id)
            }
        }
        .labelsHidden()
        .fixedSize()
    }
}
