import EFDomain
import Foundation

/// The demo contests (`contests.json`), on the demo festivals of the `jeu-concours` tier.
public struct MockContestSource: ContestSource {
    public init() {}

    public func contests() async throws -> [Contest] {
        guard let url = Bundle.module.url(forResource: "contests", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try catalogDecoder.decode([Contest].self, from: Data(contentsOf: url))
    }
}
