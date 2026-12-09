import Foundation
import Testing
import EFDomain

// STORY-056 (« tests sur toutes les adresses des fixtures »), FR-028: every `href` of the fixture pages that
// points at the site (absolute, `www.`, `http://` or relative) is classified as a page of the site, never as
// an external, mail, phone or unsupported address; a path of a known family lands in that family.

private func hrefs() throws -> [(file: String, address: URL)] {
    let folder = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "Fixtures")
    let base = URL(string: "https://esprit-festivalier.fr/")!
    let pattern = try Regex(#"href="([^"]*)""#)
    var found: [(String, URL)] = []
    for file in try FileManager.default.contentsOfDirectory(atPath: folder.path()).sorted() where file.hasSuffix(".html") {
        let html = try String(contentsOf: folder.appending(path: file), encoding: .utf8)
        for match in html.matches(of: pattern) {
            guard let raw = match.output[1].substring.map(String.init),
                  !raw.hasPrefix("#"), !raw.hasPrefix("mailto:"), !raw.hasPrefix("tel:"),
                  let url = URL(string: raw, relativeTo: base)?.absoluteURL,
                  // The site is esprit-festivalier.fr and www.; other subdomains (backoffice.…) are other apps.
                  [SiteLink.siteHost, "www." + SiteLink.siteHost].contains(url.host()?.lowercased() ?? "")
            else { continue }
            found.append((file, url))
        }
    }
    return found
}

@Suite struct SiteLinkFixturesTests {
    @Test func theFixturesHoldManyAddressesOfTheSite() throws {
        #expect(try hrefs().count > 50)
    }

    @Test func noAddressOfTheSiteIsClassifiedExternal() throws {
        for (file, url) in try hrefs() {
            switch SiteLink(url: url) {
            case .external, .mail, .phone, .unsupported: Issue.record("\(url) in \(file) is not read as the site")
            default: break
            }
        }
    }

    @Test func aKnownFamilyOfPathLandsInItsCase() throws {
        for (file, url) in try hrefs() {
            let segments = url.path().split(separator: "/").map(String.init)
            guard segments.count == 2 else { continue }
            let expected: SiteLink? = switch segments[0] {
            case "festival": .festival(slug: segments[1])
            case "author": .author(slug: segments[1])
            case "artiste": .artist(slug: segments[1])
            case "category": .category(slug: segments[1])
            case "tag": .tag(slug: segments[1])
            default: nil
            }
            if let expected { #expect(SiteLink(url: url) == expected, "\(url) in \(file)") }
        }
    }

    @Test func aSingleSegmentEndingWithANumberIsAnArticle() throws {
        for (file, url) in try hrefs() {
            let segments = url.path().split(separator: "/")
            guard segments.count == 1, let number = segments[0].split(separator: "-").last,
                  number.count >= 4, number.allSatisfy(\.isNumber) else { continue }
            guard case .article(let key) = SiteLink(url: url) else {
                Issue.record("\(url) in \(file) is not an article"); continue
            }
            #expect(key.rawValue == String(number))
        }
    }
}
