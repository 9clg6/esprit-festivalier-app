import EFData
import EFDesign
import EFDomain
import SwiftUI

/// Tells whether the page has scrolled past the hero. iOS 18 and later; before that the round buttons stay.
private struct HeroScrollWatcher: ViewModifier {
    let threshold: CGFloat
    @Binding var pastHero: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > threshold } action: { _, new in
                pastHero = new
            }
        } else {
            content
        }
    }
}

struct FestivalDetailContent: View {
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.openURL) var openURL
    @Environment(\.dismiss) var dismiss
    @State var safariURL: SafariItem?
    @State var barIsVisible = false
    let detail: FestivalDetail
    let sheet: FestivalSheet
    /// What `answer` is called with; `sheet.invitationText` says it.
    let invitation: InvitationCardContent?
    let isDemo: Bool
    let storedImage: UIImage?
    let isAvailableOffline: Bool
    let articles: ArticleListModel?
    /// The festival's contest: a card opens it (STORY-046), and whether this account joined.
    let contest: Contest?; let contestJoined: Bool
    let isFavorite: Bool
    let toggleFavorite: () -> Void
    let shareText: String
    let toggleGoing: () -> Void
    /// An anonymous audience event of this festival (STORY-030).
    let track: (AudienceEvent.Kind) -> Void
    /// « J'y vais » / « Non » of the invitation row.
    let answer: (InvitationCardContent, Bool) -> Void
    /// « Inviter des amis »: nil unless I go and have a profile.
    let invite: (() -> Void)?

    var festival: Festival { detail.festival }
    private var heroHeight: CGFloat { 320 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                hero
                VStack(alignment: .leading, spacing: 24) {
                    tiles
                    offerAndContestRows
                    if let text = sheet.invitationText, let card = invitation { invitationRow(text, card) }
                    if let whoGoes = sheet.whoGoes { whoGoesRow(whoGoes) }
                    if sheet.tiles.contains(.going(isOn: true)) { radarRow() }
                    if let invite {
                        Button(action: invite) { Label("Inviter des amis", systemImage: "person.badge.plus") }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(EFTextColor.accentDark.color)
                            .frame(minHeight: 44)
                    }
                    if let summary = sheet.partner?.aboutText ?? detail.summary, !summary.isEmpty {
                        section("À propos") { Text(summary).font(.body).foregroundStyle(EFTextColor.ink.color) }
                    }
                    if let photos = sheet.partner?.extraPhotos, !photos.isEmpty { extraPhotos(photos) }
                    if let count = sheet.artistCountText { lineup(count) }
                    if !sheet.dayCards.isEmpty { timetable }
                    getThere
                    if !detail.practicalInfo.isEmpty {
                        section("Infos pratiques") {
                            ForEach(detail.practicalInfo, id: \.self) { info in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(info.title).font(.headline).foregroundStyle(EFTextColor.ink.color)
                                    Text(info.text).font(.body).foregroundStyle(EFTextColor.ink2.color)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                    if let articles, let slug = festival.siteSlug {
                        FestivalArticlesSection(model: articles, ref: .festival(slug: slug), name: festival.name)
                    }
                    if isAvailableOffline {
                        Label("Disponible hors ligne", systemImage: "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(EFTextColor.ink2.color)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
        // The partner sheet is the dark variant of the sheet.
        .preferredColorScheme(sheet.partner == nil ? nil : .dark)
        .modifier(HeroScrollWatcher(threshold: heroHeight - 120, pastHero: $barIsVisible))
        .ignoresSafeArea(edges: .top)
        // The system bar (back, title, share, favourite) takes over once the hero is gone; up there the round
        // buttons over the photo do its job.
        .toolbar(barIsVisible ? .visible : .hidden, for: .navigationBar)
        .overlay(alignment: .top) { glassButtons }
        .sheet(item: $safariURL) { item in
            SafariView(url: item.url).ignoresSafeArea()
        }
    }

    // MARK: Hero

    private var hero: some View {
        // The text sets the height from `heroHeight` up, so large type grows the hero instead of being clipped.
        heroText
            .frame(maxWidth: .infinity, minHeight: heroHeight, alignment: .bottomLeading)
            .background { Color(EFColorToken.thumb.color).overlay { heroImage.accessibilityHidden(true) } }
            .clipped()
    }

    @ViewBuilder private var heroImage: some View {
        if let storedImage {
            heroPhoto(Image(uiImage: storedImage))
        } else {
            AsyncImage(url: festival.imageURL) { phase in
                if let image = phase.image {
                    heroPhoto(image)
                } else {
                    Image(systemName: "music.note").font(.largeTitle).foregroundStyle(EFTextColor.muted.color)
                }
            }
        }
    }

    private func heroPhoto(_ image: Image) -> some View {
        ZStack {
            // The overlay takes the hero's size: the fill overflow is clipped, not laid out.
            Color.clear.overlay { image.resizable().scaledToFill() }.clipped()
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.15),
                    .init(color: EFColorToken.night.color.opacity(0.8), location: 0.55),
                    .init(color: EFColorToken.night.color.opacity(0.92), location: 1)
                ],
                startPoint: .top, endPoint: .bottom)
        }
    }

    private var heroText: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let partner = sheet.partner { partnerLabel(partner.label) }
            heroTitles
        }
        // The top padding keeps the text under the round buttons when the hero grows.
        .padding(.horizontal, 16).padding(.bottom, 16).padding(.top, 120)
    }

    private var heroTitles: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !festival.genres.isEmpty {
                Text(festival.genres.joined(separator: " · "))
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(EFTextColor.onFill.color)
            }
            Text(festival.name)
                .efText(.title1)
                .foregroundStyle(EFTextColor.onFill.color)
                .accessibilityAddTraits(.isHeader)
            Text("\(festival.whenText) · \(festival.city)")
                .font(.subheadline)
                .foregroundStyle(EFTextColor.onFill.color)
            if let credit = festival.imageCredit {
                Text("Photo : \(credit)")
                    .font(.caption)
                    .foregroundStyle(EFTextColor.onFill.color)
                    .padding(.top, 2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Lineup, timetable, route

    private func lineup(_ count: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header("Programmation") {
                NavigationLink(value: Route.festivalLineup(festival.id)) { linkLabel("\(count) ›") }
                    .accessibilityIdentifier("festival.lineup")
            }
            if isDemo { DemoCaption() }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(sheet.artistAvatars) { artist in
                        NavigationLink(value: Route.artist(artist.id)) {
                            VStack(spacing: 6) {
                                ArtistAvatar(
                                    name: artist.name, photo: artist.photo, size: 80,
                                    identifiers: (
                                        "festival.artist.photo.\(artist.id)", "festival.artist.initials.\(artist.id)"))
                                Text(artist.name)
                                    .font(.caption).foregroundStyle(EFTextColor.ink.color)
                                    .multilineTextAlignment(.center).lineLimit(2)
                                    .frame(width: 80)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(artist.name)
                        .accessibilityIdentifier("festival.artist.\(artist.id)")
                    }
                }
            }
            .scrollClipDisabled()
        }
    }

    private var timetable: some View {
        VStack(alignment: .leading, spacing: 8) {
            header("Timetable") {
                NavigationLink(value: Route.timetable(festival.id)) { linkLabel("Tout voir ›") }
                    .accessibilityIdentifier("festival.timetable.seeAll")
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(sheet.dayCards.enumerated()), id: \.offset) { index, card in
                        dayCard(card, index: index)
                    }
                }
            }
            .scrollClipDisabled()
        }
    }

    private func dayCard(_ card: FestivalSheet.DayCard, index: Int) -> some View {
        NavigationLink(value: Route.timetable(festival.id)) {
            VStack(alignment: .leading, spacing: 4) {
                Text(card.label).font(.subheadline.weight(.bold)).foregroundStyle(EFTextColor.accentDark.color)
                ForEach(card.headliners, id: \.self) { name in
                    Text(name).font(.subheadline).foregroundStyle(EFTextColor.ink.color).lineLimit(1)
                }
                if let more = card.moreText {
                    Text(more).font(.caption).foregroundStyle(EFTextColor.muted.color)
                }
            }
            .padding(12)
            .frame(width: 160, alignment: .leading)
            .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            ([card.label] + card.headliners + [card.moreText].compactMap { $0 }).joined(separator: ", "))
        .accessibilityIdentifier("festival.dayCard.\(index)")
    }

    private var getThere: some View {
        section("Y aller") {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(festival.city).font(.headline).foregroundStyle(EFTextColor.ink.color)
                    if let region = festival.region {
                        Text(region).font(.subheadline).foregroundStyle(EFTextColor.ink2.color)
                    }
                }
                Spacer(minLength: 8)
                Button { openURL(Directions.appleMapsURL(for: festival)) } label: {
                    Label("Itinéraire", systemImage: "arrow.triangle.turn.up.right.diamond")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(EFTextColor.accentDark.color)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("festival.getThere.directions")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: Sections

    private func header<Trailing: View>(_ title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).efText(.title3).foregroundStyle(EFTextColor.ink.color).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing().font(.subheadline).foregroundStyle(EFTextColor.accentDark.color).frame(minHeight: 44)
        }
    }

    /// The whole 44 pt strip is the touch target, not just the words.
    private func linkLabel(_ text: String) -> some View {
        Text(text).frame(minHeight: 44).contentShape(Rectangle())
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header(title) { EmptyView() }
            content()
        }
    }
}
