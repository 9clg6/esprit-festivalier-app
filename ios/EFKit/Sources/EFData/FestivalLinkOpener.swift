import EFDomain
import Foundation
import Observation

/// Opening `espritfestivalier://festival/<id>` (STORY-085): E5 on the festival, or the notice that it is gone.
@MainActor @Observable
public final class FestivalLinkOpener {
    private let source: any FestivalSource
    public private(set) var festivalId: Festival.ID?
    public private(set) var notice: String?

    public init(source: any FestivalSource) {
        self.source = source
    }

    /// A festival link, working or dead.
    public static func handles(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "espritfestivalier" && url.host == "festival"
    }

    /// False: not a festival link, nothing changes. A dead one answers true: the notice is shown.
    @discardableResult
    public func open(_ url: URL) async -> Bool {
        guard Self.handles(url) else { return false }
        festivalId = nil
        notice = nil
        guard let link = FestivalLink(url: url) else {
            notice = Self.gone
            return true
        }
        do {
            _ = try await source.festival(id: link.id)
        } catch SourceError.festivalNotFound {
            notice = Self.gone
            return true
        } catch {
            // Offline or other: E5 opens and shows its own loading error and retry.
        }
        festivalId = link.id
        return true
    }

    public func dismiss() {
        festivalId = nil
        notice = nil
    }

    private static let gone = "Ce festival n'est plus dans l'app"
}
