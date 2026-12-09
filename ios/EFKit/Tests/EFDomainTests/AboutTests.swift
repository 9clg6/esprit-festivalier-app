import Foundation
import Testing
import EFDomain

// STORY-029 « Encart rédaction et À propos » (sprint plan, Could, 1 point). The insert « Tu vis les festivals
// de l'intérieur ? » leads to the site's Recrutements page; « À propos » in the Profile shows the app version.
// The address comes from the site itself (home page link `/recrutements/`, OpenAPI route `/recrutements`).
// Assumed API (EFDomain):
//   extension SiteLink { public static let recruitmentsAddress: URL }
//   public enum AppVersion { public static func label(version: String?, build: String?) -> String }

@Suite struct AboutTests {
    @Test func theRecruitmentInsertLeadsToTheRecrutementsPageOfTheSite() {
        #expect(SiteLink.recruitmentsAddress.absoluteString == "https://esprit-festivalier.fr/recrutements/")
    }

    @Test func theRecruitmentsAddressIsAPageOfTheSiteNotAnotherSite() {
        let address = SiteLink.recruitmentsAddress

        #expect(SiteLink(url: address) == .page(address))
    }

    @Test func theVersionReadsLikeVersionNumberAndBuild() {
        #expect(AppVersion.label(version: "0.1.0", build: "1") == "Version 0.1.0 (1)")
        #expect(AppVersion.label(version: "2.4.1", build: "37") == "Version 2.4.1 (37)")
    }

    @Test(arguments: [nil, ""] as [String?])
    func withoutABuildNumberOnlyTheVersionShows(_ build: String?) {
        #expect(AppVersion.label(version: "0.1.0", build: build) == "Version 0.1.0")
    }

    @Test(arguments: [nil, ""] as [String?])
    func withoutAVersionTheLabelNeverShowsAnEmptyNumber(_ version: String?) {
        let label = AppVersion.label(version: version, build: "1")

        #expect(label == "Version inconnue")
    }
}
