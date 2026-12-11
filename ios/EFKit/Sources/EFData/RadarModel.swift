import EFDomain
import Foundation
import Observation

/// E5 « Radar » (STORY-089), demo mode: my friends with simulated readings. No Bluetooth yet.
@MainActor @Observable
public final class RadarModel {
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
        let friends = ((try? await service.friends()) ?? []).map(\.profile)
        radar = FriendRadar.demo(friends: friends, now: now())
    }
}
