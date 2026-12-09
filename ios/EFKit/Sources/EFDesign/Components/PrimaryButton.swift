import SwiftUI

/// Prominent capsule button (native `.borderedProminent`): white text on `accentFill`; `accent` itself is never a
/// text background.
public struct PrimaryButton: View {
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
            .efButtonStyle(prominent: true, layout: layout)
    }
}

#Preview("Light") { PrimaryButtonSample() }
#Preview("Dark") { PrimaryButtonSample().preferredColorScheme(.dark) }
#Preview("AX3") { PrimaryButtonSample().dynamicTypeSize(.accessibility3) }

private struct PrimaryButtonSample: View {
    var body: some View {
        VStack(spacing: 16) {
            PrimaryButton("Voir le festival") {}
            PrimaryButton("Billets ↗\u{FE0E}", layout: .large) {}
            PrimaryButton("Indisponible") {}.disabled(true)
            PrimaryButton("Trouve ton prochain festival", layout: .bottom) {}
        }
        .padding(16)
        .background(EFColorToken.bg.color)
    }
}
