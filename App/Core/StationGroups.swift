import Foundation

/// Một ghim trên bản đồ: một trạm, hoặc nhiều trạm nằm sát nhau ở mức phóng hiện tại.
struct StationGroup: Equatable, Sendable {
    let stations: [Station]
    let latitude: Double
    let longitude: Double

    var isSingle: Bool { stations.count == 1 }

    /// Số trạm mỗi loại, theo thứ tự cố định để viền không nhảy màu.
    var kindCounts: [(kind: StationKind, count: Int)] {
        StationKind.allCases.compactMap { kind in
            let count = stations.count { $0.kind == kind }
            return count > 0 ? (kind, count) : nil
        }
    }

    /// Gộp trạm cách nhau dưới `spacing` điểm màn hình. Trạm đang chọn luôn đứng riêng.
    static func make(
        from stations: [Station], zoom: Double, selected: Station.ID?, spacing: Double = 42
    ) -> [StationGroup] {
        let worldSize = 512 * pow(2, zoom)
        var clusters: [(anchor: (x: Double, y: Double), members: [Station])] = []
        for station in stations {
            let point = project(station, worldSize: worldSize)
            let near = station.id == selected ? nil : clusters.firstIndex {
                $0.members[0].id != selected && hypot($0.anchor.x - point.x, $0.anchor.y - point.y) < spacing
            }
            if let near {
                clusters[near].members.append(station)
            } else {
                clusters.append((point, [station]))
            }
        }
        return clusters.map { cluster in
            let count = Double(cluster.members.count)
            return StationGroup(
                stations: cluster.members,
                latitude: cluster.members.reduce(0) { $0 + $1.latitude } / count,
                longitude: cluster.members.reduce(0) { $0 + $1.longitude } / count)
        }
    }

    private static func project(_ station: Station, worldSize: Double) -> (x: Double, y: Double) {
        let sine = sin(station.latitude * .pi / 180)
        return (
            (station.longitude + 180) / 360 * worldSize,
            (0.5 - log((1 + sine) / (1 - sine)) / (4 * .pi)) * worldSize
        )
    }
}
