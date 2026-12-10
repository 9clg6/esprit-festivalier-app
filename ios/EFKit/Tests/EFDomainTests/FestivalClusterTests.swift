import Testing
import EFDomain

// TestFlight feedback 2026-12-10: touching a cluster of festivals at the same place zooms forever, the map cannot
// pull them apart. Those clusters open a list instead; wider ones zoom as before.
// Assumed API (EFDomain):
//   public enum ClusterTap { case list, zoom }
//   public enum FestivalCluster {
//       public static let listRadiusMeters: Double   // 500: farthest pair at or under this -> list
//       public static func tap(for members: [Coordinate]) -> ClusterTap
//   }

@Suite struct FestivalClusterTests {
    let clisson = Coordinate(latitude: 47.09583, longitude: -1.26806)

    /// A point about `meters` north of `base` (1 degree of latitude is about 111.2 km).
    func north(of base: Coordinate, meters: Double) -> Coordinate {
        Coordinate(latitude: base.latitude + meters / 111_195, longitude: base.longitude)
    }

    @Test func festivalsAtTheSameCoordinatesAreListed() {
        #expect(FestivalCluster.tap(for: [clisson, clisson, clisson]) == .list)
    }

    @Test func festivalsThreeHundredMetersApartAreListed() {
        #expect(FestivalCluster.tap(for: [clisson, north(of: clisson, meters: 300)]) == .list)
    }

    @Test func festivalsTwentyKilometersApartZoom() {
        #expect(FestivalCluster.tap(for: [clisson, north(of: clisson, meters: 20_000)]) == .zoom)
    }

    @Test func festivalsTwoKilometersApartStillZoom() {
        #expect(FestivalCluster.tap(for: [clisson, north(of: clisson, meters: 2_000)]) == .zoom)
    }

    @Test func oneFarMemberAmongCloseOnesMakesItZoom() {
        let members = [clisson, north(of: clisson, meters: 100), north(of: clisson, meters: 20_000)]
        #expect(FestivalCluster.tap(for: members) == .zoom)
    }

    @Test func theOrderOfMembersDoesNotMatter() {
        let near = north(of: clisson, meters: 300)
        #expect(FestivalCluster.tap(for: [near, clisson]) == FestivalCluster.tap(for: [clisson, near]))
    }

    @Test func aSingleMemberIsListed() {
        // Nothing to pull apart: zooming would not change anything.
        #expect(FestivalCluster.tap(for: [clisson]) == .list)
    }
}
