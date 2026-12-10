import EFData
import EFDesign
import EFDomain
import Observation
import SwiftUI

@MainActor @Observable
final class TimetableModel {
    enum State {
        case loading, failed
        case loaded(FestivalDetail, artists: [Artist])
    }

    private(set) var state = State.loading
    private let id: Festival.ID
    private let festivals: any FestivalSource
    private let artists: any ArtistSource

    init(id: Festival.ID, festivals: any FestivalSource, artists: any ArtistSource) {
        self.id = id
        self.festivals = festivals
        self.artists = artists
    }

    func load() async {
        do {
            let detail = try await festivals.festival(id: id)
            // An artist that cannot load shows as "Artiste à confirmer", the timetable still opens.
            let found = (try? await artists.artists(ids: detail.performances.map(\.artistId))) ?? []
            state = .loaded(detail, artists: found)
        } catch is CancellationError {
            // Leaving the screen cancels the load.
        } catch {
            state = .failed
        }
    }
}

/// E6: the festival's sets by day and stage; ☆/★ picks a set, the star in the header shows only the picked ones.
struct TimetableView: View {
    @Environment(PicksModel.self) private var picks
    @State private var model: TimetableModel
    @State private var day: Date?
    @State private var onlyMine = false
    private let isDemo: Bool

    init(id: Festival.ID, environment: AppEnvironment) {
        isDemo = environment.isDemo
        #if DEBUG
        // Debug builds only: `-onlyMine YES` starts with the star filter on (screenshots).
        _onlyMine = State(initialValue: UserDefaults.standard.bool(forKey: "onlyMine"))
        #endif
        _model = State(initialValue: TimetableModel(
            id: id, festivals: environment.festivals, artists: environment.artists
        ))
    }

    var body: some View {
        Group {
            switch model.state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed:
                EmptyState(
                    systemImage: "wifi.exclamationmark", title: "Impossible de charger la timetable",
                    message: "Vérifie ta connexion, puis réessaie.", actionTitle: "Réessayer"
                ) { Task { await model.load() } }
                .frame(maxHeight: .infinity)
            case .loaded(let detail, let artists):
                // Re-evaluated every minute for "Maintenant".
                TimelineView(.everyMinute) { context in
                    content(TimetablePage(
                        detail: detail, artists: artists, picks: picks.ids, onlyMine: onlyMine, selectedDay: day,
                        calendar: AppEnvironment.calendar, now: appNow(context.date)
                    ), detail)
                }
            }
        }
        .background(EFColorToken.bg.color)
        .navigationTitle("Timetable")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
    }

    @ViewBuilder
    private func content(_ page: TimetablePage, _ detail: FestivalDetail) -> some View {
        if page.days.isEmpty {
            EmptyState(
                systemImage: "music.note.list", title: "Pas encore d'horaires",
                message: "La timetable de ce festival n'est pas encore publiée."
            )
            .frame(maxHeight: .infinity)
        } else {
            let performances = Dictionary(
                detail.performances.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    header(page.days)
                    if let empty = page.emptyText {
                        Text(empty)
                            .efText(.bodySecondary)
                            .foregroundStyle(EFTextColor.ink2.color)
                            .padding(.top, 24)
                            .accessibilityIdentifier("timetable.empty")
                    }
                    ForEach(page.stages) { stage in
                        Text(stage.name)
                            .efText(.sectionHeader)
                            .foregroundStyle(EFTextColor.ink2.color)
                            .padding(.top, 16)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("timetable.stage.\(stage.id)")
                        VStack(spacing: 0) {
                            ForEach(stage.slots) { slot in
                                row(slot) { performances[slot.id].map(picks.toggle) }
                            }
                        }
                        .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    // The demo times are invented, even for real festivals.
                    if isDemo {
                        DemoCaption(text: "Horaires d'exemple")
                            .padding(.top, 8)
                            .accessibilityIdentifier("timetable.demoCaption")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
        }
    }

    private func header(_ days: [TimetablePage.DayChip]) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, chip in
                GenreChip(chip.label, isSelected: chip.isSelected) { day = chip.date }
                    // The label stays « Jeu »; the full date is the hint.
                    .accessibilityHint(chip.accessibilityLabel)
                    .accessibilityIdentifier("timetable.day.\(index)")
            }
            Spacer(minLength: 0)
            Button { onlyMine.toggle() } label: {
                Image(systemName: onlyMine ? "star.fill" : "star")
                    .font(.title3)
                    .foregroundStyle(EFColorToken.accentDark.color)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Seulement mes concerts")
            .accessibilityAddTraits(onlyMine ? .isSelected : [])
            .accessibilityIdentifier("timetable.onlyMine")
        }
        .padding(.top, 8)
    }

    private func row(_ slot: TimetablePage.Slot, toggle: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                NavigationLink(value: Route.artist(slot.artistId)) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(slot.timeText)
                            .efText(.bodySecondary).foregroundStyle(EFTextColor.ink2.color).monospacedDigit()
                        VStack(alignment: .leading, spacing: 2) {
                            Text(slot.artistName).efText(.body).foregroundStyle(EFTextColor.ink.color)
                                .fixedSize(horizontal: false, vertical: true)
                            if let conflict = Self.conflictText(slot.conflictNames) {
                                Text("⚠\u{FE0E} \(conflict)").efText(.caption).foregroundStyle(EFTextColor.ink2.color)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(slot.artistName), \(slot.timeText)")
                .accessibilityHint(Self.conflictText(slot.conflictNames) ?? "")
                .accessibilityIdentifier("timetable.slot.\(slot.id)")
                if slot.isNow {
                    // Under the row, so the name keeps the width.
                    Badge("Maintenant").padding(.bottom, 8).accessibilityIdentifier("timetable.now.\(slot.id)")
                }
            }
            Button(action: toggle) {
                Image(systemName: slot.isPicked ? "star.fill" : "star")
                    .font(.title3)
                    .foregroundStyle(EFColorToken.accentDark.color)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: slot.isPicked)
            .accessibilityLabel(slot.isPicked ? "Retirer de ma timetable" : "Ajouter à ma timetable")
            .accessibilityAddTraits(slot.isPicked ? .isSelected : [])
            .accessibilityIdentifier("timetable.pick.\(slot.id)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
    }

    /// "En même temps que X", "qu'Orelsan", "que X et Y".
    private static func conflictText(_ names: [String]) -> String? {
        guard let first = names.first else { return nil }
        let list = ListFormatter()
        list.locale = Locale(identifier: "fr_FR")
        let joined = list.string(from: names) ?? names.joined(separator: ", ")
        let elides = first.first.map { "aeiouyàâéèêëîïôûüAEIOUYÀÂÉÈÊËÎÏÔÛÜ".contains($0) } ?? false
        return "En même temps \(elides ? "qu'" : "que ")\(joined)"
    }
}

#Preview("Light") { TimetablePreview() }
#Preview("Dark") { TimetablePreview().preferredColorScheme(.dark) }
#Preview("AX3") { TimetablePreview().dynamicTypeSize(.accessibility3) }

private struct TimetablePreview: View {
    var body: some View {
        let environment = AppEnvironment(kind: .mock)
        NavigationStack {
            TimetableView(id: "trans-musicales", environment: environment)
        }
        .environment(environment.picks)
    }
}
