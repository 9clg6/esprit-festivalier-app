import EFData
import EFDesign
import SwiftUI

/// A festival link that leads nowhere (STORY-085), laid out like the dead friend link of `FriendLinkSheet`.
struct FestivalLinkNoticeSheet: View {
    let environment: AppEnvironment

    var body: some View {
        NavigationStack {
            EmptyState(
                systemImage: "link.badge.plus", title: environment.festivalOpener.notice ?? "",
                message: "Cherche-le dans la liste des festivals."
            )
            .padding(.top, 48)
            .frame(maxHeight: .infinity, alignment: .top)
            .background(EFColorToken.bg.color)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { environment.festivalOpener.dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Fermer")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(EFColorToken.accentFill.color)
    }
}
