import EFData
import EFDesign
import EFDomain
import SwiftUI

/// E5 under « J'y vais » : the friends who go and the total, ONE VoiceOver element that opens E17.
struct GoingSummaryView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let block: GoingBlock
    let festival: Festival.ID

    var body: some View {
        if let label = block.accessibilityLabel {
            VStack(alignment: .leading, spacing: 4) {
                NavigationLink(value: Route.participants(festival)) {
                    HStack(spacing: 12) {
                        lines
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .foregroundStyle(EFTextColor.muted.color)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                if block.showsDemoData { DemoCaption(text: SocialMessage.demoCaption) }
            }
        }
    }

    private var lines: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            if !block.avatarNames.isEmpty { AvatarStack(names: block.avatarNames) }
            VStack(alignment: .leading, spacing: 2) {
                if let friends = block.friendsText {
                    Text(friends).efText(.strongLabel).foregroundStyle(EFTextColor.ink.color)
                }
                if let total = block.totalText {
                    Text(total).efText(.bodySecondary).foregroundStyle(EFTextColor.ink2.color)
                }
            }
        }
    }
}
