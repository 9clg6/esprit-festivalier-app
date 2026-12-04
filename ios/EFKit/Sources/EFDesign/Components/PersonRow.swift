import SwiftUI

/// A person without photo: initials on `sky` (FR-038). Decorative for VoiceOver, the name is next to it.
public struct PersonAvatar: View {
    private let name: String
    private let size: CGFloat

    public init(name: String, size: CGFloat = 48) {
        self.name = name
        self.size = size
    }

    public var body: some View {
        Text(PersonRow.initials(of: name))
            .font(EFTextStyle.title3.font)
            .foregroundStyle(EFTextColor.accentDark.color)
            // A small circle at every text size: one line, shrunk to fit.
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .padding(.horizontal, size / 10)
            .frame(width: size, height: size)
            .background(EFColorToken.sky.color, in: Circle())
            .accessibilityHidden(true)
    }
}

/// Avatar, name, « @pseudo » and for a friend « · 2 festivals ». One VoiceOver element. At accessibility
/// sizes the avatar sits above the name.
public struct PersonRow: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let name: String
    private let pseudo: String
    private let festivalCount: Int?

    public init(name: String, pseudo: String, festivalCount: Int? = nil) {
        self.name = name
        self.pseudo = pseudo
        self.festivalCount = festivalCount
    }

    /// The first letters of the first two words, upper case.
    public nonisolated static func initials(of name: String) -> String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    public nonisolated static func subtitle(pseudo: String, festivalCount: Int?) -> String {
        "@\(pseudo)" + (count(festivalCount).map { " · \($0)" } ?? "")
    }

    public nonisolated static func accessibilityLabel(name: String, pseudo: String, festivalCount: Int?) -> String {
        "\(name), arobase \(pseudo)" + (count(festivalCount).map { ", va à \($0)" } ?? "")
    }

    private nonisolated static func count(_ count: Int?) -> String? {
        guard let count, count > 0 else { return nil }
        return "\(count) festival" + (count > 1 ? "s" : "")
    }

    public var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            PersonAvatar(name: name)
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .efText(.strongLabel)
                    .foregroundStyle(EFTextColor.ink.color)
                Text(Self.subtitle(pseudo: pseudo, festivalCount: festivalCount))
                    .efText(.bodySecondary)
                    .foregroundStyle(EFTextColor.muted.color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityLabel(name: name, pseudo: pseudo, festivalCount: festivalCount))
    }
}

#Preview("Light") { PersonRowSample() }
#Preview("Dark") { PersonRowSample().preferredColorScheme(.dark) }
#Preview("AX3") { PersonRowSample().dynamicTypeSize(.accessibility3) }

private struct PersonRowSample: View {
    var body: some View {
        VStack(spacing: 16) {
            PersonRow(name: "Léa Martin", pseudo: "lea.rennes", festivalCount: 2)
            PersonRow(name: "Karim B.", pseudo: "karim")
        }
        .padding(16)
        .background(EFColorToken.bg.color)
    }
}
