import EFData
import EFDesign
import EFDomain
import SwiftUI

/// What the E21 sheet opens on: a festival, and optionally a friend already ticked (from E20).
struct InviteTarget: Identifiable {
    let festival: Festival
    var friend: SocialProfile.ID?
    var id: Festival.ID { festival.id }
}

extension View {
    /// E21 as a sheet, then « Invitation envoyée » for a moment on this screen.
    func inviteSheet(_ target: Binding<InviteTarget?>, environment: AppEnvironment) -> some View {
        modifier(InviteSheetModifier(target: target, environment: environment))
    }
}

private struct InviteSheetModifier: ViewModifier {
    @Binding var target: InviteTarget?
    let environment: AppEnvironment
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var confirmation: String?

    func body(content: Content) -> some View {
        content
            .sheet(item: $target) { target in
                InviteView(target: target, environment: environment) { confirmation = $0 }
            }
            .overlay(alignment: .bottom) {
                if let confirmation {
                    Text(confirmation)
                        .efText(.strongLabel)
                        .foregroundStyle(EFTextColor.onFill.color)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(EFColorToken.deep.color, in: Capsule())
                        .padding(.bottom, 24)
                        .transition(.opacity)
                        .allowsHitTesting(false)
                        .onAppear { AccessibilityNotification.Announcement(confirmation).post() }
                }
            }
            .animation(reduceMotion ? nil : .default, value: confirmation)
            .task(id: confirmation) {
                guard confirmation != nil else { return }
                try? await Task.sleep(for: .seconds(3))
                confirmation = nil
            }
    }
}

/// E21 « Inviter des amis » (STORY-076): my friends for one festival; those who go or are invited are greyed.
struct InviteView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var model: InviteModel
    @State private var showsAddFriend = false
    private let target: InviteTarget
    private let environment: AppEnvironment
    private let sent: (String) -> Void

    init(target: InviteTarget, environment: AppEnvironment, sent: @escaping (String) -> Void) {
        self.target = target
        self.environment = environment
        self.sent = sent
        _model = State(initialValue: InviteModel(
            service: environment.socialService, festival: target.festival, isDemo: environment.isDemo))
    }

    var body: some View {
        NavigationStack {
            content
                .safeAreaInset(edge: .top, spacing: 0) {
                    Text(model.subtitle)
                        .efText(.bodySecondary)
                        .foregroundStyle(EFTextColor.ink2.color)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                }
                .background(EFColorToken.bg.color)
                .navigationTitle(model.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Fermer")
                    }
                }
                .routes(environment)
        }
        .addFriendSheet($showsAddFriend, environment: environment) { await model.load() }
        .task {
            await model.load()
            if let friend = target.friend { model.toggle(friend) }
        }
        .onChange(of: model.isDone) {
            guard model.isDone, let confirmation = model.confirmation else { return }
            sent(confirmation)
            dismiss()
        }
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.medium, .large])
    }

    @ViewBuilder private var content: some View {
        switch model.screen {
        case .loading:
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(0..<3, id: \.self) { _ in SkeletonBlock(cornerRadius: 16).frame(height: 72) }
                }
                .padding(16)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Chargement")
        case .failed:
            ScrollView {
                EmptyState(
                    systemImage: "wifi.exclamationmark", title: "Impossible de charger tes amis",
                    message: "Vérifie ta connexion, puis réessaie.", actionTitle: "Réessayer"
                ) { Task { await model.load() } }
                .padding(.top, 48)
            }
        case .noFriends, .nobodyToInvite:
            ScrollView {
                EmptyState(
                    systemImage: "person.2", title: model.emptyMessage ?? "", message: "",
                    actionTitle: model.emptyActionTitle
                ) { showsAddFriend = true }
                .padding(.top, 48)
            }
        case .list:
            list
        }
    }

    private var list: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(model.rows) { row in rowButton(row) }
                if let caption = model.demoCaption { DemoCaption(text: caption).padding(.top, 4) }
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { sendBar }
    }

    private var sendBar: some View {
        VStack(spacing: 8) {
            if let message = model.message {
                Text(message)
                    .efText(.bodySecondary)
                    .foregroundStyle(EFTextColor.ink.color)
                    .multilineTextAlignment(.center)
                    .onAppear { AccessibilityNotification.Announcement(message).post() }
            }
            PrimaryButton(model.sendTitle, layout: .bottom) { Task { await model.send() } }
                .disabled(!model.canSend)
            if let footer = model.footer {
                Text(footer)
                    .efText(.caption)
                    .foregroundStyle(EFTextColor.ink2.color)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(EFColorToken.bg.color)
    }

    private func rowButton(_ row: InviteModel.Row) -> some View {
        let isTicked = model.selected.contains(row.id)
        let isAvailable = row.availability == .available
        return Button { model.toggle(row.id) } label: {
            HStack(spacing: 8) {
                PersonRow(name: row.profile.displayName, pseudo: row.profile.pseudo.value)
                    .opacity(isAvailable ? 1 : 0.55)
                if let status = row.statusText {
                    Text(status).efText(.bodySecondary).foregroundStyle(EFTextColor.muted.color)
                } else {
                    Image(systemName: isTicked ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(EFColorToken.accentDark.color)
                }
            }
            .padding(.horizontal, 12)
            .background(EFColorToken.card.color, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isAvailable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([row.profile.displayName, row.statusText].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(isTicked ? .isSelected : [])
    }
}
