import CoreBluetooth

/// Bluetooth thật của iPhone. Mọi trả lời của CoreBluetooth đều về luồng chính, vì `queue` để trống.
@MainActor
final class PhoneRadio: NSObject, BikeRadio {
    var onFound: (FoundBike) -> Void = { _ in }
    var onValue: (String, Data) -> Void = { _, _ in }
    var onLost: (LinkError) -> Void = { _ in }

    /// Tạo ra là iPhone hỏi quyền Bluetooth, nên chỉ tạo khi bấm nối.
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var isConnected = false
    private var seen: [UUID: CBPeripheral] = [:]
    private var items: [String: CBCharacteristic] = [:]
    private let replies = Replies()

    private enum Job {
        static let power = "bật Bluetooth"
        static let connect = "nối"
        static let services = "xem dịch vụ"
        static func items(_ service: CBUUID) -> String { "xem mục \(service.uuidString)" }
        static func subscribe(_ item: String) -> String { "đăng ký \(item)" }
        static func read(_ item: String) -> String { "đọc \(item)" }
        static func write(_ item: String) -> String { "ghi \(item)" }
    }

    // MARK: Việc app nhờ

    func ready() async throws {
        let central = central ?? CBCentralManager(delegate: self, queue: nil)
        self.central = central
        // Lần đầu iPhone hiện bảng hỏi quyền, nên chờ lâu cho kịp đọc rồi bấm.
        if verdict(central) == nil { try await replies.wait(for: Job.power, seconds: 60) {} }
        if case .failure(let error)? = verdict(central) { throw error }
    }

    /// Chưa ngã ngũ thì trả về nil.
    private func verdict(_ central: CBCentralManager) -> Result<Void, LinkError>? {
        switch central.state {
        case .poweredOn: .success(())
        case .poweredOff: .failure(.bluetoothOff)
        case .unsupported: .failure(.unsupported)
        case .unauthorized: CBCentralManager.authorization == .notDetermined ? nil : .failure(.notAllowed)
        default: nil
        }
    }

    func alreadyConnected(services: [String]) -> FoundBike? {
        guard let held = central?.retrieveConnectedPeripherals(withServices: services.map { CBUUID(string: $0) }).first
        else { return nil }
        seen[held.identifier] = held
        return FoundBike(id: held.identifier, name: held.name ?? "")
    }

    func startScan() {
        central?.scanForPeripherals(withServices: nil)
    }

    func stopScan() {
        if central?.state == .poweredOn { central?.stopScan() }
    }

    func connect(to id: FoundBike.ID, seconds: Int?) async throws {
        guard let central, let target = seen[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first else {
            throw LinkError.other("iPhone không còn nhớ xe này, bấm Tìm lại")
        }
        peripheral = target
        target.delegate = self
        try await replies.wait(for: Job.connect, seconds: seconds) { central.connect(target) }
    }

    func services() async throws -> [BikeService] {
        guard let peripheral else { throw LinkError.lost(nil) }
        try await replies.wait(for: Job.services, seconds: 15) { peripheral.discoverServices(nil) }
        items = [:]
        var result: [BikeService] = []
        for service in peripheral.services ?? [] {
            do {
                try await replies.wait(for: Job.items(service.uuid), seconds: 10) {
                    peripheral.discoverCharacteristics(nil, for: service)
                }
            } catch LinkError.timeout, LinkError.refused {
                // Dịch vụ này không cho xem thì vẫn xem dịch vụ khác.
            }
            let found = (service.characteristics ?? []).map { item in
                let id = item.uuid.uuidString.lowercased()
                if items[id] == nil { items[id] = item }
                return BikeService.Item(
                    id: id, canRead: item.properties.contains(.read),
                    canNotify: !item.properties.isDisjoint(with: [.notify, .indicate]),
                    canWrite: !item.properties.isDisjoint(with: [.write, .writeWithoutResponse]))
            }
            result.append(BikeService(id: service.uuid.uuidString.lowercased(), items: found))
        }
        return result
    }

    func subscribe(_ item: String, seconds: Int) async throws {
        let (peripheral, target) = try find(item)
        try await replies.wait(for: Job.subscribe(item), seconds: seconds) { peripheral.setNotifyValue(true, for: target) }
    }

    func read(_ item: String, seconds: Int) async throws {
        let (peripheral, target) = try find(item)
        try await replies.wait(for: Job.read(item), seconds: seconds) { peripheral.readValue(for: target) }
    }

    func write(_ data: Data, to item: String, seconds: Int) async throws {
        let (peripheral, target) = try find(item)
        guard target.properties.contains(.write) else {
            return peripheral.writeValue(data, for: target, type: .withoutResponse)
        }
        try await replies.wait(for: Job.write(item), seconds: seconds) {
            peripheral.writeValue(data, for: target, type: .withResponse)
        }
    }

    func disconnect() {
        if let peripheral, central?.state == .poweredOn { central?.cancelPeripheralConnection(peripheral) }
        drop(CancellationError())
    }

    private func find(_ item: String) throws -> (CBPeripheral, CBCharacteristic) {
        guard let peripheral, isConnected else { throw LinkError.lost(nil) }
        guard let target = items[item] else { throw LinkError.other("Xe không có mục này") }
        return (peripheral, target)
    }

    private func drop(_ error: any Error) {
        isConnected = false
        peripheral = nil
        items = [:]
        replies.finishAll(error)
    }

    private func lose(_ reason: (any Error)?) {
        let error = LinkError.lost(reason.map(Self.describe))
        drop(error)
        onLost(error)
    }

    private static func translate(_ error: (any Error)?) -> LinkError? {
        guard let error else { return nil }
        let detail = error as NSError
        return detail.domain == CBATTErrorDomain ? .refused(detail.code) : .other(describe(error))
    }

    private static func describe(_ error: any Error) -> String {
        if (error as? CBError)?.code == .peerRemovedPairingInformation {
            return "Xe đã xóa ghép đôi cũ. Vào Cài đặt, Bluetooth của iPhone, quên xe rồi thử lại"
        }
        let detail = error as NSError
        return "\(detail.localizedDescription), mã \(detail.domain) \(detail.code)"
    }
}

// MARK: Trả lời của iPhone

extension PhoneRadio: @preconcurrency CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if verdict(central) != nil { replies.finish(Job.power) }
        // Tắt Bluetooth giữa chừng thì iPhone không báo rớt từng thiết bị.
        if case .failure(let error)? = verdict(central), peripheral != nil {
            drop(error)
            onLost(error)
        }
    }

    func centralManager(
        _ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any],
        rssi: NSNumber
    ) {
        seen[peripheral.identifier] = peripheral
        let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        onFound(FoundBike(
            id: peripheral.identifier,
            name: advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name ?? "",
            // 127 nghĩa là không đo được.
            strength: rssi.intValue == 127 ? nil : rssi.intValue,
            services: services.map(\.uuidString)))
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard peripheral == self.peripheral else { return }
        isConnected = true
        replies.finish(Job.connect)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: (any Error)?) {
        guard peripheral == self.peripheral else { return }
        replies.finish(Job.connect, Self.translate(error) ?? .other("iPhone không nối được"))
    }

    func centralManager(
        _ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: (any Error)?
    ) {
        // Lần ngắt do app tự bấm có thể báo về trễ, lúc đó đã đang nối lần khác.
        guard peripheral == self.peripheral, isConnected else { return }
        lose(error)
    }
}

extension PhoneRadio: @preconcurrency CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        replies.finish(Job.services, Self.translate(error))
    }

    func peripheral(
        _ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?
    ) {
        replies.finish(Job.items(service.uuid), Self.translate(error))
    }

    func peripheral(
        _ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: (any Error)?
    ) {
        replies.finish(Job.subscribe(characteristic.uuid.uuidString.lowercased()), Self.translate(error))
    }

    func peripheral(
        _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?
    ) {
        let id = characteristic.uuid.uuidString.lowercased()
        if error == nil { onValue(id, characteristic.value ?? Data()) }
        replies.finish(Job.read(id), Self.translate(error))
    }

    func peripheral(
        _ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: (any Error)?
    ) {
        replies.finish(Job.write(characteristic.uuid.uuidString.lowercased()), Self.translate(error))
    }
}
