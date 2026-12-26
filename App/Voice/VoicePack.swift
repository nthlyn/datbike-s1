import CryptoKit
import Foundation
import Observation

/// Tải giọng Quỳnh Như về máy, một lần. Tải tiếp được cả khi khóa máy hay qua app khác.
@MainActor
@Observable
final class VoicePack {
    enum State: Equatable {
        case missing
        case downloading(Double)
        case ready
        case failed(String)
    }

    private(set) var state = State.missing
    var isReady: Bool { state == .ready }

    let modelFolder = URL.applicationSupportDirectory.appending(path: "GiongDoc", directoryHint: .isDirectory)
    let soundFolder = URL.cachesDirectory.appending(path: "CauDaDoc", directoryHint: .isDirectory)

    static let megabytes = Int((Double(VoiceFile.all.reduce(0) { $0 + $1.size }) / 1_000_000).rounded())

    @ObservationIgnored private var received: [String: Int64] = [:]
    @ObservationIgnored private var tasks: [URLSessionTask] = []
    @ObservationIgnored private lazy var session = makeSession()

    init() {
        if missingFiles.isEmpty {
            state = .ready
        } else if isUnfinished {
            // Lần trước đang tải dở thì hỏi máy xem còn tải tiếp không.
            state = .downloading(share)
            Task {
                tasks = await session.allTasks
                if tasks.isEmpty { stop(missingFiles.isEmpty ? .ready : .missing) }
            }
        }
    }

    func download() {
        do {
            try FileManager.default.createDirectory(at: modelFolder, withIntermediateDirectories: true)
            var folder = modelFolder, values = URLResourceValues()
            values.isExcludedFromBackup = true
            try folder.setResourceValues(values)
        } catch {
            return state = .failed(error.localizedDescription)
        }
        let files = missingFiles
        guard !files.isEmpty else { return state = .ready }
        isUnfinished = true
        received = [:]
        state = .downloading(share)
        tasks = files.map { file in
            let task = session.downloadTask(with: file.source)
            task.taskDescription = file.name
            task.countOfBytesClientExpectsToReceive = file.size
            task.resume()
            return task
        }
    }

    func cancel() {
        stop(.missing)
    }

    /// Xóa giọng và các câu đã tạo.
    func remove() {
        stop(.missing)
        try? FileManager.default.removeItem(at: modelFolder)
        try? FileManager.default.removeItem(at: soundFolder)
    }

    /// Tải đủ rồi mà không chạy được.
    func reportBroken() {
        state = .failed("Giọng này chưa chạy được trên máy, app đang đọc bằng giọng có sẵn")
    }

    // MARK: Tải

    private var isUnfinished: Bool {
        get { UserDefaults.standard.bool(forKey: "dang-tai-giong") }
        set { UserDefaults.standard.set(newValue, forKey: "dang-tai-giong") }
    }

    private var missingFiles: [VoiceFile] {
        VoiceFile.all.filter { !$0.isWhole(in: modelFolder) }
    }

    private var share: Double {
        let done = VoiceFile.all.reduce(Int64(0)) {
            $0 + ($1.isWhole(in: modelFolder) ? $1.size : received[$1.name] ?? 0)
        }
        return Double(done) / Double(VoiceFile.all.reduce(0) { $0 + $1.size })
    }

    private func stop(_ next: State) {
        tasks.forEach { $0.cancel() }
        tasks = []
        isUnfinished = false
        received = [:]
        state = next
    }

    private func makeSession() -> URLSession {
        let settings = URLSessionConfiguration.background(withIdentifier: "com.nthlyn.datbikes1.giong")
        settings.sessionSendsLaunchEvents = false
        let receiver = VoiceReceiver(folder: modelFolder) { [weak self] event in
            Task { @MainActor [weak self] in self?.handle(event) }
        }
        return URLSession(configuration: settings, delegate: receiver, delegateQueue: nil)
    }

    private func handle(_ event: VoiceReceiver.Event) {
        guard case .downloading(let shown) = state else { return }
        switch event {
        case .progress(let name, let bytes):
            received[name] = bytes
            let share = share
            if abs(share - shown) >= 0.005 { state = .downloading(share) }
        case .finished:
            if missingFiles.isEmpty { stop(.ready) } else { state = .downloading(share) }
        case .failed(let reason):
            stop(.failed("Chưa tải xong: \(reason)"))
        }
    }
}

struct VoiceFile: Sendable {
    let path: String
    let size: Int64
    let sha256: String

    var name: String { String(path.split(separator: "/").last ?? "") }
    /// Ghim đúng một bản, để bên kia có đổi file thì app cũng không đổi theo.
    var source: URL {
        URL(string: "https://huggingface.co/dogenthq/KorvaTTS/resolve/e5c8c218e93c1d8daa53bfe0e62b8fbc5a5e991d/\(path)")!
    }

    func isWhole(in folder: URL) -> Bool {
        let file = folder.appending(path: name).path(percentEncoded: false)
        return (try? FileManager.default.attributesOfItem(atPath: file))?[.size] as? Int64 == size
    }

    static let all = [
        VoiceFile(
            path: "onnx/duration_predictor.onnx", size: 3_573_391,
            sha256: "c59dd540d003e781f55efc3f39807ad9939164a34dbc74eb05f39ab41b4632d7"),
        VoiceFile(
            path: "onnx/text_encoder.onnx", size: 35_678_255,
            sha256: "4522eea5c39f68c101f27fc14758cc65311a4abfc64500ddf32e6d582de5daab"),
        VoiceFile(
            path: "onnx/vector_estimator.onnx", size: 256_700_640,
            sha256: "f7a5abb7feca5e657977781953cd30997869eb54363bdcc729e848b4c7ca2702"),
        VoiceFile(
            path: "onnx/vocoder.onnx", size: 101_426_104,
            sha256: "7d305c4cc06e9cd2ac47834d90e9b97b69df316cbda75682dd0f4c17d289324f"),
        VoiceFile(
            path: "onnx/unicode_indexer.json", size: 277_676,
            sha256: "9bf7346e43883a81f8645c81224f786d43c5b57f3641f6e7671a7d6c493cb24f"),
        VoiceFile(
            path: "voice_styles/quynh_nhu.json", size: 271_427,
            sha256: "3f41b6c46dd0f480989fce0a1060143310ebbc0c19e56e1dc2ccbafbf8ff973e"),
    ]
}

/// Nhận từng file, đúng mã mới cất vào chỗ của nó.
private final class VoiceReceiver: NSObject, URLSessionDownloadDelegate {
    enum Event {
        case progress(String, Int64)
        case finished
        case failed(String)
    }

    private let folder: URL
    private let report: @Sendable (Event) -> Void

    init(folder: URL, report: @escaping @Sendable (Event) -> Void) {
        self.folder = folder
        self.report = report
    }

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
    ) {
        report(.progress(downloadTask.taskDescription ?? "", totalBytesWritten))
    }

    /// File tạm bị xóa ngay khi hàm này xong, nên phải kiểm tra và dời đi ở đây.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let file = VoiceFile.all.first(where: { $0.name == downloadTask.taskDescription }) else { return }
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { return report(.failed("máy chủ trả lời \(status)")) }
        do {
            let digest = SHA256.hash(data: try Data(contentsOf: location, options: .alwaysMapped))
            guard digest.map({ String(format: "%02x", $0) }).joined() == file.sha256 else {
                return report(.failed("file nhận được bị sai"))
            }
            let place = folder.appending(path: file.name)
            try? FileManager.default.removeItem(at: place)
            try FileManager.default.moveItem(at: location, to: place)
            report(.finished)
        } catch {
            report(.failed(error.localizedDescription))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard let error, (error as? URLError)?.code != .cancelled else { return }
        report(.failed(error.localizedDescription))
    }
}
