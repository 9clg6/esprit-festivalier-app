import SwiftUI

/// Size and width of a button. Default `.inline`: native regular size, intrinsic width.
/// `.large` is the same width with the large control size (the one main action of a screen).
/// `.bottom` is large and full width: only for the action that ends a flow, at the bottom of the screen.
public enum ButtonLayout: Sendable {
    case inline, large, bottom
}

/// The label of an Esprit Festivalier button: brand font, width per layout, and a hit target of 44 pt or more:
/// the native regular size adds about 13 pt of padding to the label, large is already above 44 pt.
/// Use with `efButtonStyle`, on a `Button`, `NavigationLink`, `ShareLink` or `Menu`.
public struct EFButtonLabel: View {
    private let title: String
    private let layout: ButtonLayout

    public init(_ title: String, layout: ButtonLayout = .inline) {
        self.title = title
        self.layout = layout
    }

    public var body: some View {
        Text(title)
            .efText(.strongLabel)
            .multilineTextAlignment(.center)
            .frame(maxWidth: layout == .bottom ? .infinity : nil, minHeight: layout == .inline ? 31 : nil)
    }
}

public extension View {
    /// Native capsule button: `.borderedProminent` (white text on `accentFill`) or `.bordered` (`accentDark` text).
    /// The system draws the pressed and disabled states.
    @ViewBuilder func efButtonStyle(prominent: Bool, layout: ButtonLayout = .inline) -> some View {
        Group {
            if prominent {
                self.buttonStyle(.borderedProminent).foregroundStyle(EFTextColor.onFill.color)
            } else {
                self.buttonStyle(.bordered).foregroundStyle(EFTextColor.accentDark.color)
            }
        }
        .buttonBorderShape(.capsule)
        .tint(EFColorToken.accentFill.color)
        .controlSize(layout == .inline ? .regular : .large)
    }
}
