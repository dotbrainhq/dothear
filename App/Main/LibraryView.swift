import SwiftUI

/// The library window. Only the frame for now: meetings arrive with the next phase.
struct LibraryView: View {
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Meetings")
                    .font(Tokens.sectionTitle)
                    .foregroundStyle(Tokens.ink3)
                Text("None yet")
                    .font(Tokens.body)
                    .foregroundStyle(Tokens.ink2)
                    .padding(.top, 8)
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Tokens.ok)
                    Text("On this Mac only").font(Tokens.label).foregroundStyle(Tokens.ink)
                }
                .accessibilityElement(children: .combine)
            }
            .padding(EdgeInsets(top: 52, leading: 16, bottom: 14, trailing: 16))
            .frame(width: 248, alignment: .leading)
            .frame(maxHeight: .infinity)
            .background(Tokens.shell)

            Divider().overlay(Tokens.line)

            VStack(alignment: .leading, spacing: 10) {
                Sign(state: .notListening)
                Text("No meetings yet")
                    .font(.system(size: 24, weight: .bold))
                    .tracking(-0.4)
                    .foregroundStyle(Tokens.ink)
                    .padding(.top, 10)
                    .accessibilityAddTraits(.isHeader)
                Text("Each meeting dotHear writes down is listed here, and saved as a plain file on this Mac.")
                    .font(.system(size: 15))
                    .lineSpacing(3)
                    .foregroundStyle(Tokens.ink2)
                    .frame(maxWidth: 400, alignment: .leading)
            }
            .padding(36)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Tokens.ground)
        }
        .ignoresSafeArea()
        .frame(minWidth: 900, idealWidth: 1040, minHeight: 528, idealHeight: 648)
    }
}
