import SwiftUI

/// "J'y vais !" (FR-037): prominent when off, bordered with a tick when on. The tick is in the text, so the state
/// never rests on colour alone. VoiceOver reads "J'y vais" in both states, plus "Sélectionné" when on.
public struct GoingButton: View {
    private let isGoing: Bool
    private let action: () -> Void

    public init(isGoing: Bool, action: @escaping () -> Void) {
        self.isGoing = isGoing
        self.action = action
    }

    public nonisolated static func title(isGoing: Bool) -> String { isGoing ? "✓ J'y vais" : "J'y vais !" }

    public nonisolated static let accessibilityLabel = "J'y vais"

    public var body: some View {
        Button(action: action) { EFButtonLabel(Self.title(isGoing: isGoing)) }
            .efButtonStyle(prominent: !isGoing)
            .accessibilityLabel(Self.accessibilityLabel)
            .accessibilityAddTraits(isGoing ? .isSelected : [])
    }
}

#Preview("Light") { GoingButtonSample() }
#Preview("Dark") { GoingButtonSample().preferredColorScheme(.dark) }
#Preview("AX3") { GoingButtonSample().dynamicTypeSize(.accessibility3) }

private struct GoingButtonSample: View {
    var body: some View {
        VStack(spacing: 16) {
            GoingButton(isGoing: false) {}
            GoingButton(isGoing: true) {}
        }
        .padding(16)
        .background(EFColorToken.bg.color)
    }
}
