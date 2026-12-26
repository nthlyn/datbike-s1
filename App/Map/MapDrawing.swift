@preconcurrency import MapLibre
import UIKit

/// Những thứ hai bản đồ (trạm sạc, chi tiết chuyến) dùng chung.
extension MLNMapView {
    static func themed() -> MLNMapView {
        let style = Bundle.main.url(forResource: "kieu_ban_do", withExtension: "json")
        let map = MLNMapView(frame: CGRect(x: 0, y: 0, width: 390, height: 844), styleURL: style)
        map.backgroundColor = UIColor(hex: 0x0a1a22)
        map.tintColor = UIColor(hex: 0x2f8dff)
        map.automaticallyAdjustsContentInset = false
        map.allowsRotating = false
        map.allowsTilting = false
        map.logoView.isHidden = true
        map.compassView.isHidden = true
        map.attributionButtonPosition = .bottomLeft
        map.maximumZoomLevel = 19
        return map
    }

    func show(_ points: [GeoPoint], margins: UIEdgeInsets, animated: Bool) {
        let latitudes = points.map(\.latitude), longitudes = points.map(\.longitude)
        guard let south = latitudes.min(), let north = latitudes.max(),
              let west = longitudes.min(), let east = longitudes.max() else { return }
        let margin = 0.0008
        let bounds = MLNCoordinateBounds(
            sw: CLLocationCoordinate2D(latitude: south - margin, longitude: west - margin),
            ne: CLLocationCoordinate2D(latitude: north + margin, longitude: east + margin))
        setVisibleCoordinateBounds(bounds, edgePadding: margins, animated: animated, completionHandler: nil)
    }
}

extension MLNStyle {
    /// Vẽ một đường, hoặc xóa đi khi không có điểm nào. Gọi lại thì thay đường cũ.
    func setLine(_ id: String, points: [GeoPoint], color: UInt32) {
        var line: MLNPolylineFeature?
        if points.count > 1 {
            var coordinates = points.map(CLLocationCoordinate2D.init)
            line = MLNPolylineFeature(coordinates: &coordinates, count: UInt(coordinates.count))
        }
        if let drawn = self.source(withIdentifier: id) as? MLNShapeSource {
            drawn.shape = line
            return
        }
        guard let line else { return }
        let source = MLNShapeSource(identifier: id, shape: line, options: nil)
        addSource(source)
        // Viền tối cho đường không chìm vào các đường khác. Tên đường vẫn nằm trên cùng.
        let names = self.layer(withIdentifier: "highway_name_other")
        for (name, color, width) in [("\(id)-vien", 0x08131c as UInt32, 9.0), (id, color, 5.0)] {
            let layer = MLNLineStyleLayer(identifier: name, source: source)
            layer.lineColor = NSExpression(forConstantValue: UIColor(hex: color))
            layer.lineWidth = NSExpression(forConstantValue: width)
            layer.lineCap = NSExpression(forConstantValue: "round")
            layer.lineJoin = NSExpression(forConstantValue: "round")
            if let names { insertLayer(layer, below: names) } else { addLayer(layer) }
        }
    }
}
