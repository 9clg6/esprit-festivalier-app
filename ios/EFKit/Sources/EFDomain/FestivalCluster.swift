import Foundation

public enum ClusterTap: Sendable, Equatable {
    case list, zoom
}

/// What touching a map cluster does: festivals at one place cannot be pulled apart by zooming, so they open a list.
public enum FestivalCluster {
    /// The farthest pair at or under this distance is "the same place".
    public static let listRadiusMeters: Double = 500

    public static func tap(for members: [Coordinate]) -> ClusterTap {
        let farthest = members.enumerated().flatMap { index, first in
            members[(index + 1)...].map { first.kilometers(to: $0) * 1_000 }
        }.max() ?? 0
        return farthest <= listRadiusMeters ? .list : .zoom
    }
}
