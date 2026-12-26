import ImageIO
import Observation
import SwiftUI

/// Các chuyến đã ghi và chuyến đang ghi.
@MainActor
@Observable
final class TripLog {
    /// Mới nhất trước.
    private(set) var trips: [Trip]
    private(set) var recorder: TripRecorder?
    /// Chuyến mẫu của xe demo, để xem phần đồng hồ xe. Không ghi xuống máy, không vào file sao lưu, xóa rồi thì thôi.
    private(set) var sample: Trip? = UserDefaults.standard.bool(forKey: "bo-chuyen-mau") ? nil : DemoBike.trip {
        didSet { UserDefaults.standard.set(sample == nil, forKey: "bo-chuyen-mau") }
    }

    @ObservationIgnored var say: (Toast) -> Void = { _ in }
    /// Điều cần báo lúc mở app, khi màn hình chưa có để hiện.
    @ObservationIgnored private(set) var openingMessage: String?

    let storage: TripStorage
    private let tracker: RideTracker
    @ObservationIgnored private var didReportWriting = false

    var isRecording: Bool { recorder != nil }

    init(directory: URL, tracker: RideTracker) {
        storage = TripStorage(directory: directory)
        self.tracker = tracker
        let loaded = storage.load()
        trips = loaded.trips
        for trip in loaded.trips where loaded.recovered.contains(trip.id) {
            if let last = trip.outline.last, let end = trip.end { tracker.recoverParking(Parking(point: last, time: end)) }
        }
        if !loaded.recovered.isEmpty {
            openingMessage = "Chuyến ghi dở đã được lưu tới lúc app bị tắt"
        } else if loaded.unreadable > 0 {
            openingMessage = "Có \(loaded.unreadable) chuyến bị hỏng, không đọc được"
        }
    }

    func trip(_ id: Trip.ID?) -> Trip? {
        trips.first { $0.id == id } ?? (sample?.id == id ? sample : nil)
    }

    // MARK: Ghi

    func startRecording() {
        guard recorder == nil else { return }
        var trip = Trip(start: .now)
        trip.startPercent = tracker.percent
        do {
            try storage.save(trip)
        } catch {
            return say(Toast(text: "Chưa ghi được: \(error.localizedDescription)"))
        }
        didReportWriting = false
        recorder = TripRecorder(trip: trip)
        tracker.start(.recording) { [weak self] in self?.record($0) }
    }

    private func record(_ fix: Fix) {
        guard let point = recorder?.add(fix), let id = recorder?.trip.id else { return }
        do {
            try storage.append(point, to: id)
        } catch where !didReportWriting {
            didReportWriting = true
            say(Toast(text: "Đường đi chưa lưu được: \(error.localizedDescription)"))
        } catch {}
    }

    /// Chỉnh pin trong lúc chưa đi được bao xa thì tính là pin lúc bắt đầu.
    func percentCorrected() {
        guard let recorder, recorder.meter.kilometers < 0.3 else { return }
        self.recorder?.setStartPercent(tracker.percent)
    }

    func stopRecording() {
        guard let recorder else { return }
        let foundParking = tracker.stop(.recording)
        self.recorder = nil
        let id = recorder.trip.id
        guard recorder.meter.kilometers >= TripStorage.shortest else {
            storage.remove(id)
            return say(Toast(text: "Chưa đi được bao xa nên không lưu"))
        }
        let trip = recorder.finished(at: .now, percent: tracker.percent, track: storage.track(of: id))
        do {
            try storage.save(trip)
            say(Toast(text: foundParking ? "Đã lưu chuyến và chỗ đỗ xe" : "Đã lưu chuyến"))
        } catch {
            say(Toast(text: "Chưa lưu được: \(error.localizedDescription)"))
        }
        trips.insert(trip, at: 0)
    }

    // MARK: Sửa và xóa

    func update(_ trip: Trip) {
        if trip.id == sample?.id { return sample = trip }
        guard let index = trips.firstIndex(where: { $0.id == trip.id }), trips[index] != trip else { return }
        do {
            try storage.save(trip)
            trips[index] = trip
        } catch {
            say(Toast(text: "Chưa lưu được: \(error.localizedDescription)"))
        }
    }

    func remove(_ id: Trip.ID) {
        if let removed = sample, removed.id == id {
            sample = nil
            return say(Toast(text: "Đã xóa chuyến mẫu", actionTitle: "Hoàn tác") { [weak self] in self?.sample = removed })
        }
        guard let index = trips.firstIndex(where: { $0.id == id }) else { return }
        do {
            try storage.moveToTrash(id)
        } catch {
            return say(Toast(text: "Chưa xóa được: \(error.localizedDescription)"))
        }
        let trip = trips.remove(at: index)
        say(Toast(text: "Đã xóa chuyến", actionTitle: "Hoàn tác") { [weak self] in
            guard let self else { return }
            do {
                try storage.restore(id)
                trips.append(trip)
                trips.sort { $0.start > $1.start }
            } catch {
                say(Toast(text: "Chưa lấy lại được: \(error.localizedDescription)"))
            }
        })
    }

    // MARK: Ảnh

    func addPhoto(_ data: Data, to id: Trip.ID) async {
        guard id != sample?.id else { return say(Toast(text: "Chuyến mẫu không cất ảnh được")) }
        let storage = storage
        let name = await Task.detached {
            Photo.shrunken(data).flatMap { try? storage.addPhoto($0, to: id) }
        }.value
        guard let name, var trip = trip(id) else {
            return say(Toast(text: "Có ảnh không thêm được"))
        }
        trip.photos.append(name)
        update(trip)
    }

    func removePhoto(_ name: String, from id: Trip.ID) {
        guard var trip = trip(id) else { return }
        trip.photos.removeAll { $0 == name }
        update(trip)
        storage.removePhoto(name)
    }

    // MARK: Sao lưu

    func newOnes(in backups: [TripBackup]?) -> [TripBackup] {
        (backups ?? []).filter { trip($0.trip.id) == nil }
    }

    /// Trả lại số chuyến thêm được.
    func add(_ backups: [TripBackup]) throws -> Int {
        let added = try storage.add(backups, except: Set(trips.map(\.id)))
        trips = (trips + added).sorted { $0.start > $1.start }
        return added.count
    }
}

enum Photo {
    /// Thu nhỏ trước khi cất, để file sao lưu không phình to. Đọc không ra ảnh thì trả về nil.
    static func shrunken(_ data: Data, longestSide: Int = 2048) -> Data? {
        thumbnail(CGImageSourceCreateWithData(data as CFData, nil), longestSide: longestSide)?.jpegData(compressionQuality: 0.8)
    }

    static func load(_ url: URL, longestSide: Int) -> UIImage? {
        thumbnail(CGImageSourceCreateWithURL(url as CFURL, nil), longestSide: longestSide)
    }

    private static func thumbnail(_ source: CGImageSource?, longestSide: Int) -> UIImage? {
        guard let source else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}
