import SwiftUI

/// Soft capsule button (native `.bordered`): `accentDark` text on a light `accentFill` tint.
public struct SecondaryButton: View {
    private let title: String
    private let layout: ButtonLayout
    private let action: () -> Void

    public init(_ title: String, layout: ButtonLayout = .inline, action: @escaping () -> Void) {
        self.title = title
        self.layout = layout
        self.action = action
    }

    public var body: some View {
        Button(action: action) { EFButtonLabel(title, layout: layout) }
            .efButtonStyle(prominent: false, layout: layout)
    }
}

#Preview("Light") { SecondaryButtonSample() }
#Preview("Dark") { SecondaryButtonSample().preferredColorScheme(.dark) }
#Preview("AX3") { SecondaryButtonSample().dynamicTypeSize(.accessibility3) }

private struct SecondaryButtonSample: View {
    var body: some View {
        VStack(spacing: 16) {
            SecondaryButton("Voir la carte") {}
            SecondaryButton("Itinéraire", layout: .large) {}
            SecondaryButton("Indisponible") {}.disabled(true)
        }
        .padding(16)
        .background(EFColorToken.bg.color)
    }
}
