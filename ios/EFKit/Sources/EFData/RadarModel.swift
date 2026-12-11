import EFDomain
import Foundation
import Observation

/// E5 « Radar » (STORY-089), demo mode: my friends with simulated readings. No Bluetooth yet.
@MainActor @Observable
public final class RadarModel {
    /// The demo shows every level, which takes four friends.
    private static let demoFriendCount = 4

    private let service: any SocialService
    private let isDemo: Bool
    private let now: @Sendable () -> Date
    public private(set) var radar = FriendRadar(sightings: [], now: .distantPast, isDemo: false)

    public init(service: any SocialService, isDemo: Bool, now: @escaping @Sendable () -> Date = { Date() }) {
        self.service = service
        self.isDemo = isDemo
        self.now = now
    }

    public var demoCaption: String? { radar.showsDemoData ? SocialMessage.demoCaption : nil }

    public func load() async {
        guard isDemo else { return }
        var friends = ((try? await service.friends()) ?? []).map(\.profile)
        // ponytail: simulated people complete the list up to four (a new profile has three), blocked ones included.
        let known = Set(friends.map(\.id))
        friends += DemoPerson.all.filter { !known.contains($0.id) }.map(\.profile)
            .prefix(max(0, Self.demoFriendCount - friends.count))
        radar = FriendRadar.demo(friends: friends, now: now())
    }
}
