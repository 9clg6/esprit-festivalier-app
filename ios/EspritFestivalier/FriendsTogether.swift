import EFDesign
import EFDomain
import SwiftUI

/// « On y va ensemble »: the festivals where I go with friends, one card each (Friends tab, variant B).
struct TogetherCarousel: View {
    let cards: [TogetherCard]
    let open: (Festival.ID) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 12) {
                ForEach(cards) { card in
                    Button { open(card.festival.id) } label: { TogetherCardView(card: card) }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(card.festival.name), \(card.dateText), \(card.text)")
                        .accessibilityIdentifier("friends.together.\(card.festival.id)")
                }
            }
            .padding(.horizontal, 16)
        }
        .accessibilityIdentifier("friends.together")
    }
}

private struct TogetherCardView: View {
    let card: TogetherCard

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            EFColorToken.thumb.color
                .frame(height: 96)
                .overlay {
                    AsyncImage(url: card.festival.imageURL) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() }
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    Text(card.dateText)
                        .efText(.caption)
                        .fontWeight(.bold)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(EFColorToken.night.color.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                        .padding(10)
                }
                .clipped()
            VStack(alignment: .leading, spacing: 8) {
                Text(card.festival.name).efText(.strongLabel).foregroundStyle(EFTextColor.ink.color).lineLimit(1)
                HStack(spacing: 6) {
                    avatars
                    Text(card.text).efText(.caption).foregroundStyle(EFTextColor.muted.color).lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
        .frame(width: 220, alignment: .leading)
        .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var avatars: some View {
        HStack(spacing: -8) {
            ForEach(Array(card.avatarNames.enumerated()), id: \.offset) { _, name in
                PersonAvatar(name: name, size: 26)
                    .overlay(Circle().stroke(EFColorToken.card.color, lineWidth: 2))
            }
            if card.overflowCount > 0 {
                Text("+\(card.overflowCount)")
                    .efText(.caption)
                    .foregroundStyle(EFTextColor.accentDark.color)
                    .frame(width: 26, height: 26)
                    .background(EFColorToken.sky2.color, in: Circle())
                    .overlay(Circle().stroke(EFColorToken.card.color, lineWidth: 2))
            }
        }
    }
}

/// E5 in a sheet: it keeps its own path so the festival's links (lineup, participants) push inside the sheet.
struct FestivalDetailSheet: View {
    let id: Festival.ID
    let environment: AppEnvironment
    @Environment(\.dismiss) private var dismiss
    @State private var path: [Route] = []

    var body: some View {
        NavigationStack(path: $path) {
            FestivalDetailView(id: id, environment: environment)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Fermer")
                    }
                }
                .routes(environment)
        }
        .environment(\.pushRoute) { path.append($0) }
    }
}

/// A friend of « Mes amis »: avatar, name and what her summer looks like. One button for VoiceOver.
struct FriendSummaryRow: View {
    let name: String
    let line: String

    var body: some View {
        HStack(spacing: 12) {
            PersonAvatar(name: name, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).efText(.strongLabel).foregroundStyle(EFTextColor.ink.color)
                Text(line).efText(.bodySecondary).foregroundStyle(EFTextColor.muted.color)
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(EFTextColor.muted.color)
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(line)")
    }
}
