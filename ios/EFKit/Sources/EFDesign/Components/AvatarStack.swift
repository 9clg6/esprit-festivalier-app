import SwiftUI

/// Up to three initials avatars side by side, overlapping (E5, FR-038). Decorative for VoiceOver: the friends line
/// next to it carries the names.
public struct AvatarStack: View {
    private let names: [String]
    private let size: CGFloat = 32

    public init(names: [String]) { self.names = Self.visibleNames(names) }

    /// The first three, in order.
    public nonisolated static func visibleNames(_ names: [String]) -> [String] { Array(names.prefix(3)) }

    public var body: some View {
        HStack(spacing: -size / 4) {
            ForEach(Array(names.enumerated()), id: \.offset) { _, name in
                PersonAvatar(name: name, size: size)
                    .overlay(Circle().stroke(EFColorToken.bg.color, lineWidth: 2))
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview("Light") { AvatarStackSample() }
#Preview("Dark") { AvatarStackSample().preferredColorScheme(.dark) }
#Preview("AX3") { AvatarStackSample().dynamicTypeSize(.accessibility3) }

private struct AvatarStackSample: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            AvatarStack(names: ["Léa Martin", "Tom", "Karim B.", "Inès"])
            AvatarStack(names: ["Léa"])
        }
        .padding(16)
        .background(EFColorToken.bg.color)
    }
}
