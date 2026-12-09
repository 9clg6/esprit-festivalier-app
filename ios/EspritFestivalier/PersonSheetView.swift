import EFData
import EFDesign
import EFDomain
import SwiftUI

/// E20 « Personne » (STORY-072): by relation, with the block and report flows.
struct PersonSheetView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var model: PersonSheetModel
    @Environment(SocialModel.self) private var social
    @State private var upcoming: [Festival] = []
    @State private var invitable: [Festival] = []
    @State private var inviting: InviteTarget?
    private let environment: AppEnvironment

    init(person: Person, environment: AppEnvironment) {
        self.init(
            model: PersonSheetModel(service: environment.socialService, person: person, isDemo: environment.isDemo),
            environment: environment)
    }

    /// From a friend link: the model already asks `via` the link.
    init(model: PersonSheetModel, environment: AppEnvironment) {
        self.environment = environment
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    PersonAvatar(name: model.person.profile.displayName, size: 80)
                    VStack(spacing: 2) {
                        Text(model.person.profile.displayName)
                            .efText(.title1)
                            .foregroundStyle(EFTextColor.ink.color)
                            .multilineTextAlignment(.center)
                            .accessibilityAddTraits(.isHeader)
                        Text("@\(model.person.profile.pseudo.value)")
                            .efText(.bodySecondary)
                            .foregroundStyle(EFTextColor.muted.color)
                    }
                    .accessibilityElement(children: .combine)
                    if let notice = model.notice {
                        Text(notice).efText(.body).foregroundStyle(EFTextColor.ink2.color)
                    }
                    actions
                    inviteMenu
                    if let message = model.message {
                        Text(message)
                            .efText(.bodySecondary)
                            .foregroundStyle(EFTextColor.ink.color)
                            .onAppear { AccessibilityNotification.Announcement(message).post() }
                    }
                    festivals
                    if let caption = model.demoCaption { DemoCaption(text: caption) }
                }
                .frame(maxWidth: .infinity)
                .padding(16)
            }
            .background(EFColorToken.bg.color)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Fermer")
                }
                ToolbarItem(placement: .primaryAction) { menu }
            }
            .routes(environment)
        }
        .task {
            await model.load()
            #if DEBUG
            // Debug builds only: `-personAction block|report` (screenshots).
            switch UserDefaults.standard.string(forKey: "personAction") {
            case "block": model.choose(.block)
            case "report": model.choose(.report)
            default: break
            }
            #endif
        }
        .task(id: model.festivals) { await loadFestivals() }
        // Again once the invitation is sent: that festival is no longer offered.
        .task(id: "\(model.person.relation)\(inviting == nil)") { await loadInvitable() }
        .inviteSheet($inviting, environment: environment)
        .onChange(of: model.isDismissed) { if model.isDismissed { dismiss() } }
        .confirmsSocialPrompt(
            model.pendingPrompt, confirm: { await model.confirmPrompt() }, cancel: { model.cancelPrompt() })
        .sheet(isPresented: Binding(
            get: { model.reportStep != .idle },
            set: { if !$0 { model.closeReport() } }
        )) { ReportSheet(model: model) }
    }

    @ViewBuilder private var menu: some View {
        if !model.menu.isEmpty {
            Menu {
                ForEach(model.menu, id: \.self) { item in
                    switch item {
                    case .removeFriend: Button("Retirer", systemImage: "person.badge.minus") { model.choose(item) }
                    case .block:
                        Button("Bloquer", systemImage: "hand.raised", role: .destructive) { model.choose(item) }
                    case .report: Button("Signaler", systemImage: "flag") { model.choose(item) }
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("Plus d'actions")
        }
    }

    /// Side by side (Accepter, Refuser); stacked at the accessibility sizes.
    private var actions: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
        return layout { ForEach(model.actions, id: \.self) { action in actionButton(action) } }
    }

    @ViewBuilder private func actionButton(_ action: PersonSheetModel.Action) -> some View {
        switch action {
        case .requestFriend: PrimaryButton("Demander en ami") { run(.requestFriend) }
        case .requestSent: SecondaryButton("Demande envoyée") {}.disabled(true)
        case .cancelRequest:
            Button("Annuler la demande") { run(.cancelRequest) }
                .efText(.strongLabel)
                .foregroundStyle(EFTextColor.accentDark.color)
                .frame(minHeight: 44)
        case .accept: PrimaryButton("Accepter") { run(.accept) }
        case .refuse: SecondaryButton("Refuser") { run(.refuse) }
        }
    }

    /// A friend: the festivals I go to and she does not; the pick opens E21 with her ticked.
    @ViewBuilder private var inviteMenu: some View {
        if !invitable.isEmpty {
            Menu {
                ForEach(invitable) { festival in
                    Button(festival.name) {
                        inviting = InviteTarget(festival: festival, friend: model.person.profile.id)
                    }
                }
            } label: {
                EFButtonLabel("Inviter à un festival")
            }
            .efButtonStyle(prominent: false)
            .frame(maxWidth: .infinity)
        }
    }

    private func run(_ action: PersonSheetModel.Action) { Task { await model.perform(action) } }

    /// Friends only, and the ones still to come; each opens its sheet on this stack.
    @ViewBuilder private var festivals: some View {
        if !upcoming.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader("FESTIVALS À VENIR (\(upcoming.count))")
                ForEach(upcoming) { festival in
                    NavigationLink(value: Route.festival(festival.id)) {
                        FestivalRow(
                            name: festival.name, startDate: festival.startDate, endDate: festival.endDate,
                            city: festival.city, imageURL: festival.imageURL,
                            genres: Array(festival.genres.prefix(2)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 8)
        }
    }

    private func loadInvitable() async {
        guard model.person.relation == .friend,
              let all = try? await environment.festivals.festivals(updatedSince: nil) else { invitable = []; return }
        await social.load()
        invitable = await social.festivalsToInvite(model.person.profile.id, among: all)
    }

    private func loadFestivals() async {
        guard !model.festivals.isEmpty,
              let all = try? await environment.festivals.festivals(updatedSince: nil) else { upcoming = []; return }
        let now = appNow()
        upcoming = all.filter { model.festivals.contains($0.id) && $0.endDate >= now }
            .sorted { $0.startDate < $1.startDate }
    }
}

/// The four reasons, then the thanks and « Bloquer aussi » (FR-046).
private struct ReportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let model: PersonSheetModel
    @State private var reason: ReportReason?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if model.reportStep == .sent { thanks } else { reasons }
                }
                .padding(16)
            }
            .background(EFColorToken.bg.color)
            .navigationTitle("Signaler")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(model.reportStep == .sent ? "Fermer" : "Annuler") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder private var reasons: some View {
        Text("Pourquoi signales-tu \(model.person.profile.displayName) ?")
            .efText(.title3)
            .foregroundStyle(EFTextColor.ink.color)
        ForEach(ReportReason.allCases, id: \.self) { item in
            Button { reason = item } label: {
                HStack {
                    Text(item.title).efText(.body).foregroundStyle(EFTextColor.ink.color)
                    Spacer()
                    Image(systemName: reason == item ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(EFColorToken.accentDark.color)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(reason == item ? .isSelected : [])
        }
        if let message = model.message {
            Text(message)
                .efText(.bodySecondary)
                .foregroundStyle(EFTextColor.ink.color)
                .onAppear { AccessibilityNotification.Announcement(message).post() }
        }
        PrimaryButton("Signaler") {
            if let reason { Task { await model.report(reason) } }
        }
        .disabled(reason == nil)
    }

    @ViewBuilder private var thanks: some View {
        if let thanks = model.reportThanks {
            Text(thanks).efText(.title3).foregroundStyle(EFTextColor.ink.color)
        }
        if let notice = model.reportDemoNotice {
            Text(notice).efText(.bodySecondary).foregroundStyle(EFTextColor.ink2.color)
        }
        SecondaryButton("Bloquer aussi") { Task { await model.blockAfterReport() } }
    }
}
