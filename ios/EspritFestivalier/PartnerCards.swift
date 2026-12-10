import EFDesign
import EFDomain
import SwiftUI

/// « À la une · Partenaires » (STORY-094): a card per upcoming partner, soonest first; nothing without partner.
struct PartnerCards: View {
    let festivals: [Festival]
    let isDemo: Bool
    let open: (Festival.ID) -> Void
    @ScaledMetric(relativeTo: .title2) private var cardHeight = 260

    var body: some View {
        if !festivals.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("À la une").efText(.title2).foregroundStyle(EFTextColor.ink.color)
                        .accessibilityAddTraits(.isHeader)
                    Text("Partenaires").font(.subheadline).foregroundStyle(EFTextColor.muted.color)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(festivals) { festival in
                            Button { open(festival.id) } label: { card(festival) }
                                .buttonStyle(.plain)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(label(festival))
                                .accessibilityIdentifier("partner.card.\(festival.id)")
                        }
                    }
                }
                .scrollClipDisabled()
                if isDemo {
                    DemoCaption(text: "Données de démonstration : les offres sont simulées.")
                        .accessibilityIdentifier("partner.demoCaption")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("partner.cards")
        }
    }

    private func dates(_ festival: Festival) -> String {
        "\(FestivalDates.text(from: festival.startDate, to: festival.endDate)) · \(festival.city)"
    }

    private func label(_ festival: Festival) -> String {
        "\(festival.name), \(dates(festival)), Partenaire"
    }

    private func card(_ festival: Festival) -> some View {
        // The text sets the height from `cardHeight` up, so large type grows the card instead of being clipped.
        VStack(alignment: .leading, spacing: 4) {
            Text(festival.name).efText(.title2).foregroundStyle(EFTextColor.onFill.color)
            Text(dates(festival)).font(.subheadline).foregroundStyle(EFTextColor.onFill.color)
        }
        .padding(16).padding(.top, 48)
        .frame(width: 270, alignment: .leading)
        .frame(minHeight: cardHeight, alignment: .bottomLeading)
        .background {
            Color(EFColorToken.thumb.color)
                .overlay {
                    Color.clear.overlay {
                        AsyncImage(url: festival.imageURL) { phase in
                            if let image = phase.image { image.resizable().scaledToFill() }
                        }
                    }
                    .clipped()
                }
                .overlay {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.2),
                            .init(color: EFColorToken.night.color.opacity(0.8), location: 0.6),
                            .init(color: EFColorToken.night.color.opacity(0.92), location: 1)
                        ],
                        startPoint: .top, endPoint: .bottom)
                }
        }
        .overlay(alignment: .topLeading) {
            Text("Partenaire").font(.caption.weight(.semibold)).foregroundStyle(.white)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(.black.opacity(0.7), in: Capsule())
                .padding(12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
