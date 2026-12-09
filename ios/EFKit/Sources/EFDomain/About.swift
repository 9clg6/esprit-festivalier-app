import Foundation

extension SiteLink {
    /// The site's Recrutements page: where the « Rejoindre la rédaction » insert of the Profile leads.
    public static let recruitmentsAddress = URL(string: "https://\(siteHost)/recrutements/")!
}

public enum AppVersion {
    /// « Version 0.1.0 (1) »; without a build number only the version; « Version inconnue » without a version.
    public static func label(version: String?, build: String?) -> String {
        guard let version, !version.isEmpty else { return "Version inconnue" }
        guard let build, !build.isEmpty else { return "Version \(version)" }
        return "Version \(version) (\(build))"
    }
}
