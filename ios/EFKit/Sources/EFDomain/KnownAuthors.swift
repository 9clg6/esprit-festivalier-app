import Foundation

/// The authors the app has met (slug and name), in memory only. A photo credit that holds a known name
/// as whole words becomes a link to that author; nothing is guessed from a first name or a handle.
public struct KnownAuthors: Sendable, Equatable {
    private var names: [String: String] = [:]
    /// Folded name -> slug.
    private var byName: [String: String] = [:]

    public init() {}

    public mutating func learn(slug: String, name: String) {
        let folded = Self.fold(name)
        guard !folded.isEmpty else { return }
        names[slug] = name
        byName[folded] = slug
    }

    public mutating func learn(_ author: AuthorRef) { learn(slug: author.slug, name: author.name) }

    public func name(forSlug slug: String) -> String? { names[slug] }

    public func slug(forName name: String) -> String? { byName[Self.fold(name)] }

    /// The known author named first in the caption.
    public func slug(inCaption caption: String) -> String? {
        let text = Self.fold(caption)
        var best: (position: Int, slug: String)?
        var bestLength = 0
        for (name, slug) in byName {
            var from = text.startIndex
            while let found = text.range(of: name, range: from..<text.endIndex) {
                let before = found.lowerBound == text.startIndex ? nil : text[text.index(before: found.lowerBound)]
                let after = found.upperBound == text.endIndex ? nil : text[found.upperBound]
                if !(before?.isInsideName ?? false) && !(after?.isInsideName ?? false) {
                    let position = text.distance(from: text.startIndex, to: found.lowerBound)
                    // The longest name at the same place: "Ana Roy" inside "Ana Roy Dupont".
                    let sameSpot = best?.position == position
                    if best == nil || position < best!.position || (sameSpot && name.count > bestLength) {
                        best = (position, slug)
                        bestLength = name.count
                    }
                    break
                }
                from = found.upperBound
            }
        }
        return best?.slug
    }

    /// Lowercase, accents removed, runs of whitespace as one space.
    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

private extension Character {
    /// A name goes on through letters, digits, hyphens (normal and non-breaking) and apostrophes (straight and
    /// typographic): "Ana Roy" is not in "Ana Roy-Dupont" or "Ana Roy\u{2019}s".
    var isInsideName: Bool { isLetter || isNumber || "-\u{2011}'\u{2019}".contains(self) }
}
