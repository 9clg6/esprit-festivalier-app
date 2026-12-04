import SwiftUI

/// « Léa t'invite » to a festival, with « J'y vais ! » and « Pas cette fois » (E9; the banner of E5, FR-044).
/// The text part reads as one sentence and, when `open` is given (E9), opens the festival; the two buttons follow.
/// At accessibility sizes the buttons stack.
public struct InvitationCard: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let names: [String]
    private let festival: String
    private let dates: String
    private let open: (() -> Void)?
    private let accept: () -> Void
    private let decline: () -> Void

    public init(
        names: [String], festival: String, dates: String,
        open: (() -> Void)? = nil, accept: @escaping () -> Void, decline: @escaping () -> Void
    ) {
        self.names = names
        self.festival = festival
        self.dates = dates
        self.open = open
        self.accept = accept
        self.decline = decline
    }

    /// « Léa t'invite », « Léa et Karim t'invitent », « Léa, Karim et 1 autre ami t'invitent ».
    public nonisolated static func title(names: [String]) -> String {
        switch names.count {
        case 0, 1: return "\(names.first ?? "") t'invite"
        case 2: return "\(names[0]) et \(names[1]) t'invitent"
        default:
            let others = names.count - 2
            let plural = others > 1 ? "s" : ""
            return "\(names[0]), \(names[1]) et \(others) autre\(plural) ami\(plural) t'invitent"
        }
    }

    public nonisolated static let acceptTitle = GoingButton.title(isGoing: false)
    public nonisolated static let declineTitle = "Pas cette fois"

    public nonisolated static func accessibilityLabel(names: [String], festival: String, dates: String) -> String {
        "\(title(names: names)), \(festival), \(dates)"
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Group {
                if let open { Button(action: open) { header }.buttonStyle(.plain) } else { header }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Self.accessibilityLabel(names: names, festival: festival, dates: dates))
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                GoingButton(isGoing: false, action: accept)
                SecondaryButton(Self.declineTitle, action: decline)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var header: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            PersonAvatar(name: names.first ?? "", size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(Self.title(names: names)).efText(.strongLabel).foregroundStyle(EFTextColor.ink.color)
                Text("\(festival) · \(dates)").efText(.bodySecondary).foregroundStyle(EFTextColor.ink2.color)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

#Preview("Light") { InvitationCardSample() }
#Preview("Dark") { InvitationCardSample().preferredColorScheme(.dark) }
#Preview("AX3") { InvitationCardSample().dynamicTypeSize(.accessibility3) }

private struct InvitationCardSample: View {
    var body: some View {
        VStack(spacing: 16) {
            InvitationCard(
                names: ["Léa"], festival: "Hellfest", dates: "17–20 juin 2027", open: {}, accept: {}, decline: {})
            InvitationCard(
                names: ["Léa", "Karim", "Mano"], festival: "Trans Musicales", dates: "3–5 décembre 2026",
                open: {}, accept: {}, decline: {})
        }
        .padding(16)
        .background(EFColorToken.bg.color)
    }
}
