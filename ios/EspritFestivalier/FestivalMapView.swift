import EFDesign
import EFDomain
import MapKit
import SwiftUI

/// E4: festivals as clustered pins, a heart on favorites. Touching a cluster zooms in, touching a pin
/// selects its festival.
struct FestivalMapView: UIViewRepresentable {
    let festivals: [Festival]
    let favoriteIDs: Set<Festival.ID>
    @Binding var selection: Festival.ID?
    /// Set to the member festivals when a cluster of festivals at one place is touched.
    @Binding var clusterList: [Festival.ID]
    let userCoordinate: Coordinate?
    /// Incremented by the "recentrer sur moi" button.
    let recenter: Int

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.register(MKMarkerAnnotationView.self, forAnnotationViewWithReuseIdentifier: "pin")
        map.register(MKAnnotationView.self, forAnnotationViewWithReuseIdentifier: "cluster")
        map.tintColor = UIColor(EFColorToken.accentFill.color)
        map.pointOfInterestFilter = .excludingAll
        map.setRegion(
            MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 46.6, longitude: 2.4),
                span: MKCoordinateSpan(latitudeDelta: 10, longitudeDelta: 10)
            ),
            animated: false
        )
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.parent = self
        map.showsUserLocation = userCoordinate != nil
        context.coordinator.sync(map, festivals: festivals)
        context.coordinator.sync(map, favorites: favoriteIDs)
        if recenter != context.coordinator.lastRecenter {
            context.coordinator.lastRecenter = recenter
            if let userCoordinate {
                map.setRegion(MKCoordinateRegion(
                    center: CLLocationCoordinate2D(
                        latitude: userCoordinate.latitude, longitude: userCoordinate.longitude
                    ),
                    span: MKCoordinateSpan(latitudeDelta: 1, longitudeDelta: 1)
                ), animated: true)
            }
        }
    }

    /// A cluster: the count drawn in a circle. The marker's own text label does not follow Dynamic Type.
    static func clusterImage(_ count: Int) -> UIImage {
        let text = NSAttributedString(string: "\(count)", attributes: [
            .font: UIFont.systemFont(ofSize: 17, weight: .bold), .foregroundColor: UIColor.white
        ])
        let size = CGSize(width: 40, height: 40)
        let textSize = text.size()
        return UIGraphicsImageRenderer(size: size).image { _ in
            UIColor(EFColorToken.accentFill.color).setFill()
            UIBezierPath(ovalIn: CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)).fill()
            UIColor.white.setStroke()
            let ring = UIBezierPath(ovalIn: CGRect(origin: .zero, size: size).insetBy(dx: 1.5, dy: 1.5))
            ring.lineWidth = 2
            ring.stroke()
            text.draw(at: CGPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2))
        }
    }

    final class Pin: NSObject, MKAnnotation {
        let festival: Festival
        var coordinate: CLLocationCoordinate2D {
            CLLocationCoordinate2D(latitude: festival.latitude, longitude: festival.longitude)
        }
        var title: String? { festival.name }

        init(_ festival: Festival) { self.festival = festival }
    }

    @MainActor
    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: FestivalMapView
        var lastRecenter: Int
        private var shown: [Festival.ID] = []
        private var favorites: Set<Festival.ID> = []
        private var hasFitted = false

        init(_ parent: FestivalMapView) {
            self.parent = parent
            lastRecenter = parent.recenter
        }

        /// Replaces the pins when the filtered festivals change, then fits them on screen.
        func sync(_ map: MKMapView, festivals: [Festival]) {
            let ids = festivals.map(\.id)
            guard ids != shown else { return }
            shown = ids
            map.removeAnnotations(map.annotations.filter { $0 is Pin })
            let pins = festivals.map(Pin.init)
            map.addAnnotations(pins)
            guard !pins.isEmpty else { return }
            // Arriving with a known position, the map is centred on it (recenter), not on all pins.
            defer { hasFitted = true }
            guard hasFitted || parent.userCoordinate == nil else { return }
            let rect = pins.reduce(MKMapRect.null) {
                $0.union(MKMapRect(origin: MKMapPoint($1.coordinate), size: MKMapSize(width: 0, height: 0)))
            }
            // ponytail: a single festival would zoom to street level, so keep a 150 km minimum span.
            let minSize = 150_000 * MKMapPointsPerMeterAtLatitude(46)
            let padded = rect.insetBy(
                dx: -max(rect.width * 0.2, (minSize - rect.width) / 2),
                dy: -max(rect.height * 0.2, (minSize - rect.height) / 2)
            )
            map.setVisibleMapRect(padded, edgePadding: .init(top: 24, left: 24, bottom: 24, right: 24), animated: true)
        }

        /// Redraws the pins whose favorite state changed (pins not on screen get it in viewFor).
        func sync(_ map: MKMapView, favorites updated: Set<Festival.ID>) {
            let changed = favorites.symmetricDifference(updated)
            favorites = updated
            for pin in map.annotations.compactMap({ $0 as? Pin }) where changed.contains(pin.festival.id) {
                if let view = map.view(for: pin) as? MKMarkerAnnotationView { style(view, for: pin) }
            }
        }

        private func style(_ view: MKMarkerAnnotationView, for pin: Pin) {
            let isFavorite = favorites.contains(pin.festival.id)
            view.glyphImage = UIImage(systemName: isFavorite ? "heart.fill" : "music.note")
            let dates = pin.festival.whenText
            view.accessibilityLabel = "\(pin.festival.name), \(dates)" + (isFavorite ? ", en favori" : "")
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: any MKAnnotation) -> MKAnnotationView? {
            if let cluster = annotation as? MKClusterAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: "cluster", for: cluster)
                view.annotation = cluster
                view.image = FestivalMapView.clusterImage(cluster.memberAnnotations.count)
                view.accessibilityLabel = "\(cluster.memberAnnotations.count) festivals, touche pour zoomer"
                return view
            }
            guard let pin = annotation as? Pin else { return nil }
            let view = marker(mapView, id: "pin", annotation: pin)
            view.clusteringIdentifier = "festival"
            view.canShowCallout = false
            style(view, for: pin)
            return view
        }

        private func marker(_ map: MKMapView, id: String, annotation: any MKAnnotation) -> MKMarkerAnnotationView {
            let reused = map.dequeueReusableAnnotationView(withIdentifier: id, for: annotation)
            let view = reused as? MKMarkerAnnotationView
                ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: id)
            view.annotation = annotation
            view.markerTintColor = UIColor(EFColorToken.accentFill.color)
            return view
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            if let cluster = view.annotation as? MKClusterAnnotation {
                mapView.deselectAnnotation(cluster, animated: false)
                let pins = cluster.memberAnnotations.compactMap { $0 as? Pin }
                let coordinates = pins.map {
                    Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
                }
                switch FestivalCluster.tap(for: coordinates) {
                case .list: parent.clusterList = pins.map(\.festival.id)
                case .zoom: mapView.showAnnotations(cluster.memberAnnotations, animated: true)
                }
            } else if let pin = view.annotation as? Pin {
                parent.selection = pin.festival.id
            }
        }

        func mapView(_ mapView: MKMapView, didDeselect view: MKAnnotationView) {
            if view.annotation is Pin { parent.selection = nil }
        }
    }
}
