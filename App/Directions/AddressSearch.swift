import Foundation
import Observation

/// Tìm địa chỉ. Chỉ hỏi máy chủ khi người dùng bấm tìm, không hỏi theo từng chữ gõ.
@MainActor
@Observable
final class AddressSearch {
    enum Phase: Equatable {
        case idle, asking
        case found([Place])
        case failed(String)
    }

    private(set) var phase = Phase.idle
    /// Chữ của lần tìm gần nhất. Gõ khác đi thì kết quả cũ không còn đúng nữa.
    private(set) var askedFor = ""

    @ObservationIgnored private var work: Task<Void, Never>?

    func find(_ text: String, near center: GeoPoint) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if text == askedFor, phase == .asking { return }
        askedFor = text
        phase = .asking
        work?.cancel()
        work = Task {
            do {
                let places = try await MapServers.places(matching: text, near: center)
                guard !Task.isCancelled else { return }
                phase = .found(places)
            } catch {
                guard !Task.isCancelled else { return }
                phase = .failed(Directions.text(for: error))
            }
        }
    }

    func clear() {
        work?.cancel()
        askedFor = ""
        phase = .idle
    }
}
