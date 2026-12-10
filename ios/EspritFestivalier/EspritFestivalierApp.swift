import EFData
import EFDesign
import SwiftUI
import UIKit

/// Receives the APNs token and sends it to the Worker (STORY-009); a failure is ignored, the next launch retries.
final class AppDelegate: NSObject, UIApplicationDelegate {
    @MainActor static var registrar: HTTPDeviceRegistrar?

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        guard let registrar = Self.registrar else { return }
        Task { try? await registrar.register(token) }
    }
}

@main
struct EspritFestivalierApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    private let environment = AppEnvironment()

    init() {
        EFFonts.register()
        AppDelegate.registrar = environment.deviceRegistrar
        environment.notifications.install()
        Self.styleTabBar()
        // Large titles in Chivo, like the design system's titles.
        if let large = UIFont(name: "Chivo-Black", size: 34), let inline = UIFont(name: "Chivo-Bold", size: 17) {
            let accent = UIColor(EFTextColor.accentDark.color)
            UINavigationBar.appearance().largeTitleTextAttributes = [.font: large, .foregroundColor: accent]
            UINavigationBar.appearance().titleTextAttributes = [.font: inline]
        }
    }

    /// An opaque tab bar whose unselected items are `muted` (the system grey is 3.1:1): text that scrolls under it
    /// is then read against a readable bar.
    private static func styleTabBar() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(EFColorToken.bg.color)
        let muted = UIColor(EFTextColor.muted.color)
        for item in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance,
                     appearance.compactInlineLayoutAppearance] {
            item.normal.iconColor = muted
            item.normal.titleTextAttributes = [.foregroundColor: muted]
        }
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
    }

    var body: some Scene {
        WindowGroup {
            RootView(environment: environment)
        }
    }
}
