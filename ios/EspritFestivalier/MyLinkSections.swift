import CoreImage.CIFilterBuiltins
import EFData
import EFDesign
import EFDomain
import SwiftUI

/// The « Mon QR » segment of E19 (STORY-074): my link as a QR code, shared with the iOS share sheet, or reset.
/// The app has no scanner: the iPhone camera reads the code and opens the link.
struct MyLinkSections: View {
    let model: MyLinkModel
    let showsSignIn: () -> Void
    let showsProfileForm: () -> Void

    var body: some View {
        switch model.screen {
        case .loading:
            SkeletonBlock(cornerRadius: 16).frame(height: 200).listRowBackground(Color.clear)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Chargement")
        case .ready:
            ready
        case .signedOut:
            EmptyState(
                systemImage: "qrcode", title: "Connecte-toi pour avoir ton lien",
                message: "Ton QR code t'attend après la connexion.", actionTitle: "Se connecter",
                action: showsSignIn)
                .listRowBackground(Color.clear)
        case .noProfile:
            EmptyState(
                systemImage: "person.crop.circle.badge.plus", title: "Choisis un pseudo pour avoir ton lien",
                message: "Tes amis te trouveront avec ce pseudo.", actionTitle: "Créer mon profil",
                action: showsProfileForm)
                .listRowBackground(Color.clear)
        case .failed:
            EmptyState(
                systemImage: "wifi.exclamationmark", title: "Impossible d'afficher ton lien",
                message: "Vérifie ta connexion, puis réessaie.", actionTitle: "Réessayer") {
                    Task { await model.load() }
                }
                .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder private var ready: some View {
        Section {
            VStack(spacing: 12) {
                if let payload = model.qrPayload { QRCodeImage(payload: payload) }
                VStack(spacing: 2) {
                    Text(model.displayName ?? "")
                        .efText(.title2)
                        .foregroundStyle(EFTextColor.ink.color)
                        .multilineTextAlignment(.center)
                    Text(model.pseudoText ?? "")
                        .efText(.bodySecondary)
                        .foregroundStyle(EFTextColor.muted.color)
                }
                .accessibilityElement(children: .combine)
                Text("Ton ami scanne ce code avec l'appareil photo de son iPhone.")
                    .efText(.bodySecondary)
                    .foregroundStyle(EFTextColor.ink2.color)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .listRowBackground(Color.clear)
        }
        Section {
            if let text = model.shareText {
                ShareLink(item: text) {
                    Text("Partager mon lien")
                        .efText(.strongLabel)
                        .foregroundStyle(EFTextColor.onFill.color)
                        .padding(.horizontal, 24)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(EFColorToken.accentFill.color, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            Button("Réinitialiser mon lien") { model.askReset() }
                .efText(.strongLabel)
                .foregroundStyle(EFTextColor.accentDark.color)
                .frame(maxWidth: .infinity, minHeight: 44)
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
    }
}

/// Black on white in light and dark, so the camera reads it; scaled by whole pixels, never smoothed.
private struct QRCodeImage: View {
    let payload: String

    var body: some View {
        Group {
            if let image = Self.image(for: payload) {
                Image(uiImage: image).interpolation(.none).resizable().scaledToFit()
            }
        }
        .frame(width: 200, height: 200)
        .padding(12)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel("QR code de mon lien d'ami")
    }

    private static func image(for payload: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        // One module is one pixel: ×10 keeps the edges sharp at 200 pt on any screen.
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        guard let cgImage = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
