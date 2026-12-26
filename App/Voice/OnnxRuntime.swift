import COnnxRuntime
import Foundation

/// Chạy một file mô hình .onnx bằng ONNX Runtime, gọi thẳng các hàm C:
/// https://onnxruntime.ai/docs/api/c/struct_ort_api.html
final class OnnxModel {
    /// Phần dùng chung của các mô hình, phải còn sống lâu hơn các mô hình.
    final class Runtime {
        fileprivate var env: OpaquePointer?
        fileprivate var options: OpaquePointer?

        init(threads: Int32) throws {
            try ort { $0.CreateEnv(ORT_LOGGING_LEVEL_ERROR, "giong", &env) }
            try ort { $0.CreateSessionOptions(&options) }
            try ort { $0.SetIntraOpNumThreads(options, threads) }
            // Chờ việc thì ngủ chứ đừng quay vòng, để khỏi tốn pin.
            try ort { $0.AddSessionConfigEntry(options, "session.intra_op.allow_spinning", "0") }
            // Không giữ sẵn bộ nhớ để dành cho lần sau.
            try ort { $0.DisableCpuMemArena(options) }
        }

        deinit {
            ortAPI.ReleaseSessionOptions(options)
            ortAPI.ReleaseEnv(env)
        }
    }

    private let runtime: Runtime
    private var session: OpaquePointer?

    init(_ file: URL, on runtime: Runtime) throws {
        self.runtime = runtime
        try ort { $0.CreateSession(runtime.env, file.path(percentEncoded: false), runtime.options, &session) }
    }

    deinit { ortAPI.ReleaseSession(session) }

    func run(_ inputs: [String: Tensor], output: String) throws -> Tensor {
        let entries = Array(inputs)
        let names = entries.map { UnsafePointer(strdup($0.key)) }
        defer { names.forEach { free(UnsafeMutablePointer(mutating: $0)) } }
        let values = entries.map(\.value.pointer)
        var result: OpaquePointer?
        try output.withCString { name in
            try ort { $0.Run(session, nil, names, values, values.count, [name], 1, &result) }
        }
        return withExtendedLifetime(inputs) { Tensor(result) }
    }
}

final class Tensor {
    fileprivate let pointer: OpaquePointer?
    /// Số liệu của mình đưa vào. Kết quả do ONNX Runtime trả ra thì nó tự giữ.
    private let storage: UnsafeMutableRawBufferPointer?

    fileprivate init(_ pointer: OpaquePointer?) {
        self.pointer = pointer
        storage = nil
    }

    convenience init(_ values: [Float], shape: [Int]) throws {
        try self.init(values, ONNX_TENSOR_ELEMENT_DATA_TYPE_FLOAT, shape)
    }

    convenience init(_ values: [Int64], shape: [Int]) throws {
        try self.init(values, ONNX_TENSOR_ELEMENT_DATA_TYPE_INT64, shape)
    }

    private init<Number>(_ values: [Number], _ type: ONNXTensorElementDataType, _ shape: [Int]) throws {
        let bytes = values.count * MemoryLayout<Number>.stride
        let storage = UnsafeMutableRawBufferPointer.allocate(byteCount: bytes, alignment: 16)
        values.withUnsafeBytes { storage.copyMemory(from: $0) }
        self.storage = storage
        var memory: OpaquePointer?, pointer: OpaquePointer?
        try ort { $0.CreateCpuMemoryInfo(OrtArenaAllocator, OrtMemTypeDefault, &memory) }
        defer { ortAPI.ReleaseMemoryInfo(memory) }
        let sizes = shape.map(Int64.init)
        try ort {
            $0.CreateTensorWithDataAsOrtValue(memory, storage.baseAddress, bytes, sizes, sizes.count, type, &pointer)
        }
        self.pointer = pointer
    }

    deinit {
        ortAPI.ReleaseValue(pointer)
        storage?.deallocate()
    }

    func floats() throws -> [Float] {
        var info: OpaquePointer?, count = 0, data: UnsafeMutableRawPointer?
        try ort { $0.GetTensorTypeAndShape(pointer, &info) }
        defer { ortAPI.ReleaseTensorTypeAndShapeInfo(info) }
        try ort { $0.GetTensorShapeElementCount(info, &count) }
        try ort { $0.GetTensorMutableData(pointer, &data) }
        guard let data else { return [] }
        return withExtendedLifetime(self) {
            Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: count))
        }
    }
}

struct OnnxProblem: LocalizedError {
    let errorDescription: String?
}

/// Bảng hàm cố định của thư viện, chỉ đọc.
private nonisolated(unsafe) let ortAPI = OrtGetApiBase()!.pointee.GetApi(UInt32(ORT_API_VERSION))!.pointee

/// Gọi một hàm, hàm báo lỗi thì ném ra.
private func ort(_ call: (OrtApi) -> OpaquePointer?) throws {
    guard let status = call(ortAPI) else { return }
    defer { ortAPI.ReleaseStatus(status) }
    throw OnnxProblem(errorDescription: ortAPI.GetErrorMessage(status).map { String(cString: $0) })
}
