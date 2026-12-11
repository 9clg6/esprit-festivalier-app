import EFData
import EFDesign
import EFDomain
import SwiftUI

/// The tiles, the invitation row, « Qui y va » and the round buttons over the photo (STORY-093).
extension FestivalDetailContent {
    var glassButtons: some View {
        HStack(spacing: 12) {
            glassButton("chevron.backward", label: "Retour") { dismiss() }
            Spacer()
            ShareLink(item: shareText) { glassIcon("square.and.arrow.up") }
                .accessibilityLabel("Partager")
            glassButton(
                isFavorite ? "heart.fill" : "heart", label: isFavorite ? "Retirer des favoris" : "Ajouter aux favoris",
                action: toggleFavorite)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .opacity(barIsVisible ? 0 : 1)
        .allowsHitTesting(!barIsVisible)
        .accessibilityHidden(barIsVisible)
    }

    private func glassButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { glassIcon(symbol) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }

    private func glassIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 44, height: 44)
            .background(.ultraThinMaterial.opacity(0.9), in: Circle())
            .background(Color.black.opacity(0.25), in: Circle())
            .contentShape(Circle())
    }

    var tiles: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            ForEach(Array(sheet.tiles.enumerated()), id: \.offset) { _, tile in tileView(tile) }
        }
    }

    @ViewBuilder private func tileView(_ tile: FestivalSheet.Tile) -> some View {
        switch tile {
        case .tickets(let url):
            tileButton("ticket", "Billets", id: "tickets", filled: true, label: "Billets, site externe") {
                track(.ticketClick)
                safariURL = SafariItem(url: url)
            }
        case .going(let isOn):
            tileButton(
                isOn ? "checkmark.circle.fill" : "plus.circle", "J'y vais", id: "going", selected: isOn,
                action: toggleGoing)
        case .directions:
            tileButton("arrow.triangle.turn.up.right.diamond", "Itinéraire", id: "directions") {
                openURL(Directions.appleMapsURL(for: festival))
            }
        case .website(let url):
            tileButton("globe", "Site", id: "website") { safariURL = SafariItem(url: url) }
        }
    }

    private func tileButton(
        _ symbol: String, _ title: String, id: String, filled: Bool = false, selected: Bool = false,
        label: String? = nil, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle((filled ? EFTextColor.onFill : EFTextColor.accentDark).color)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(
                (filled ? EFColorToken.accentFill : EFColorToken.sky).color,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label ?? title)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("festival.tile.\(id)")
    }

    // MARK: Partner (STORY-094)

    func partnerLabel(_ label: String) -> some View {
        Text(label)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(.black.opacity(0.45), in: Capsule())
            .accessibilityIdentifier("festival.partner.label")
    }

    /// One plain row: icon, title and detail, chevron when it has a link.
    func offerRow(_ offer: PartnerOffer) -> some View {
        let row = HStack(spacing: 12) {
            Image(systemName: "gift").font(.title3).foregroundStyle(EFTextColor.accentDark.color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(offer.title).font(.subheadline.weight(.semibold)).foregroundStyle(EFTextColor.ink.color)
                Text(offer.detail).font(.footnote).foregroundStyle(EFTextColor.ink2.color)
            }
            Spacer(minLength: 8)
            if offer.url != nil {
                Image(systemName: "chevron.right").foregroundStyle(EFTextColor.muted.color).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        return Group {
            if let url = offer.url {
                Button { track(.discountUse); safariURL = SafariItem(url: url) } label: { row }.buttonStyle(.plain)
            } else {
                row
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(offer.title), \(offer.detail)")
        .accessibilityAddTraits(offer.url == nil ? [] : .isButton)
        .accessibilityIdentifier("festival.partner.offer")
    }

    /// The partner's offer and the festival's contest (STORY-046): the offer a plain row, the contest a card.
    @ViewBuilder var offerAndContestRows: some View {
        if let offer = sheet.partner?.offer { offerRow(offer) }
        if let contest {
            ContestCard(
                contest: contest, festival: festival.name, isParticipating: contestJoined, minHeight: 200,
                identifier: "festival.contest")
        }
    }

    func extraPhotos(_ photos: [URL]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(photos, id: \.self) { url in
                    AsyncImage(url: url) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else {
                            Color(EFColorToken.thumb.color)
                        }
                    }
                    .frame(width: 240, height: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .accessibilityHidden(true)
                }
            }
        }
        .scrollClipDisabled()
    }

    // MARK: Invitation and « Qui y va »

    func invitationRow(_ text: String, _ card: InvitationCardContent) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(EFTextColor.ink.color)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 8) }
            HStack(spacing: 4) {
                textAction("J'y vais", id: "accept", strong: true) { answer(card, true) }
                textAction("Non", id: "decline", strong: false) { answer(card, false) }
            }
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(text)
        .accessibilityIdentifier("festival.invitation")
    }

    private func textAction(_ title: String, id: String, strong: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(strong ? .bold : .regular))
                .foregroundStyle(strong ? EFTextColor.accentDark.color : EFTextColor.ink2.color)
                .padding(.horizontal, 8)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("festival.invitation.\(id)")
    }

    func whoGoesRow(_ row: FestivalSheet.WhoGoes) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NavigationLink(value: Route.participants(festival.id)) {
                HStack(spacing: 12) {
                    if !row.avatarNames.isEmpty { AvatarStack(names: row.avatarNames) }
                    Text(row.text).font(.subheadline.weight(.semibold)).foregroundStyle(EFTextColor.ink.color)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .foregroundStyle(EFTextColor.muted.color).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(row.accessibilityLabel)
            .accessibilityIdentifier("festival.whoGoes")
            if row.showsDemoData { DemoCaption(text: SocialMessage.demoCaption) }
        }
    }

    /// STORY-089: only when I go.
    func radarRow() -> some View {
        NavigationLink(value: Route.radar) {
            HStack(spacing: 12) {
                Label("Radar", systemImage: "dot.radiowaves.left.and.right")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(EFTextColor.ink.color)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundStyle(EFTextColor.muted.color).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("festival.radar")
    }
}
