import DotHearCore
import SwiftUI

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
