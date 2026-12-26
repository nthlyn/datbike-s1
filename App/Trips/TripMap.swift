@preconcurrency import MapLibre
import SwiftUI

/// Bản đồ của một chuyến đã đi: đường màu vàng, cờ xanh chỗ đi, cờ đỏ chỗ tới.
struct TripMap: UIViewRepresentable {
    let points: [GeoPoint]

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MLNMapView {
        let map = MLNMapView.themed()
        map.delegate = context.coordinator
        map.attributionButtonMargins = CGPoint(x: 16, y: 14)
        return map
    }

    func updateUIView(_ map: MLNMapView, context: Context) {
        context.coordinator.show(points, on: map)
    }

    @MainActor
    final class Coordinator: NSObject {
        private var points: [GeoPoint] = []

        func show(_ points: [GeoPoint], on map: MLNMapView) {
            guard points != self.points else { return }
            self.points = points
            draw(on: map)
        }

        fileprivate func draw(on map: MLNMapView) {
            // Kiểu bản đồ chưa tải xong thì chưa vẽ được, lúc tải xong sẽ gọi lại.
            guard let style = map.style, let first = points.first, let last = points.last else { return }
            style.setLine("chuyen-di", points: points, color: 0xffd35c)
            map.removeAnnotations(map.annotations ?? [])
            map.addAnnotations([FlagAnnotation(first, isStart: true), FlagAnnotation(last, isStart: false)])
            map.show(points, margins: UIEdgeInsets(top: 118, left: 44, bottom: 50, right: 44), animated: false)
        }
    }
}

extension TripMap.Coordinator: @preconcurrency MLNMapViewDelegate {
    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
        draw(on: mapView)
    }

    func mapView(_ mapView: MLNMapView, viewFor annotation: any MLNAnnotation) -> MLNAnnotationView? {
        guard let annotation = annotation as? FlagAnnotation else { return nil }
        return FlagAnnotationView(annotation)
    }
}

private final class FlagAnnotation: MLNPointAnnotation {
    let isStart: Bool

    init(_ point: GeoPoint, isStart: Bool) {
        self.isStart = isStart
        super.init()
        coordinate = CLLocationCoordinate2D(point)
    }

    required init?(coder: NSCoder) {
        fatalError("Không dùng tới")
    }
}

private final class FlagAnnotationView: MLNAnnotationView {
    init(_ annotation: FlagAnnotation) {
        super.init(annotation: annotation, reuseIdentifier: nil)
        let image = UIImageView(image: annotation.isStart ? PinArt.startFlag : PinArt.endFlag)
        frame = image.frame
        addSubview(image)
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityLabel = annotation.isStart ? "Chỗ đi" : "Chỗ tới"
        layer.zPosition = annotation.isStart ? 1 : 2
    }

    required init?(coder: NSCoder) {
        fatalError("Không dùng tới")
    }
}
