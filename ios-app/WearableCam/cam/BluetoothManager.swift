import CameraCore
import Combine
import CoreBluetooth
import Foundation

final class BluetoothManager: NSObject, ObservableObject, CameraTransport {
    struct Device: Identifiable {
        let id: UUID
        let name: String
        let rssi: Int
    }

    enum State: Equatable {
        case waiting, scanning, connecting, ready, unavailable(String)
    }

    @Published private(set) var state: State = .waiting
    @Published private(set) var devices: [Device] = []
    @Published private(set) var connectionMessage: String?

    private let serviceID = CBUUID(string: CameraProtocol.service)
    private let commandID = CBUUID(string: CameraProtocol.command)
    private let replyID = CBUUID(string: CameraProtocol.reply)
    private let payloadID = CBUUID(string: CameraProtocol.payload)

    private var central: CBCentralManager!
    private var discovered: [UUID: CBPeripheral] = [:]
    private var camera: CBPeripheral?
    private var command: CBCharacteristic?
    private var payload: CBCharacteristic?
    private var reply: CBCharacteristic?
    private var connectTimeout: Task<Void, Never>?
    private var requestTimeout: Task<Void, Never>?
    private var token: UInt16 = 0

    private struct Pending {
        let token: UInt16
        let continuation: CheckedContinuation<Data, Error>
        var length: Int?
    }
    private var pending: Pending?

    override init() {
        super.init()
        // The nil queue delivers every CoreBluetooth delegate event on the main queue.
        central = CBCentralManager(delegate: self, queue: nil)
    }

    func connect(_ device: Device) {
        guard state == .scanning, let peripheral = discovered[device.id] else { return }
        connectionMessage = nil
        central.stopScan()
        state = .connecting
        camera = peripheral
        peripheral.delegate = self
        central.connect(peripheral)
        connectTimeout = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled, let self else { return }
            self.close("Connection timed out. Move closer and try again.")
        }
    }

    func disconnect() { close(nil) }

    @MainActor
    func exchange(_ operation: CameraProtocol.Operation, arguments: Data) async throws -> Data {
        guard state == .ready, let camera, let command else { throw CameraFailure.disconnected }
        guard pending == nil else { throw CameraFailure.invalidCommand }
        try Task.checkCancellation()
        token &+= 1
        let current = token
        return try await withCheckedThrowingContinuation { continuation in
            pending = Pending(token: current, continuation: continuation)
            requestTimeout = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled, let self, self.pending?.token == current else { return }
                self.finish(.failure(CameraFailure.timeout))
                self.close(CameraFailure.timeout.localizedDescription)
            }
            camera.writeValue(CameraProtocol.request(operation, token: current, arguments: arguments),
                              for: command, type: .withResponse)
        }
    }

    private func scan() {
        guard central.state == .poweredOn, camera == nil else { return }
        devices = []
        discovered = [:]
        state = .scanning
        central.scanForPeripherals(withServices: [serviceID])
    }

    private func close(_ message: String?) {
        connectionMessage = message
        connectTimeout?.cancel()
        finish(.failure(CameraFailure.disconnected))
        state = .waiting
        if let camera {
            central.cancelPeripheralConnection(camera)
        } else {
            scan()
        }
    }

    private func reset() {
        connectTimeout?.cancel()
        finish(.failure(CameraFailure.disconnected))
        camera = nil
        command = nil
        payload = nil
        reply = nil
    }

    private func finish(_ result: Result<Data, Error>) {
        requestTimeout?.cancel()
        let current = pending
        pending = nil
        current?.continuation.resume(with: result)
    }

    private func incompatible() {
        close("The camera’s Bluetooth service could not be opened. Check the firmware version.")
    }
}

extension BluetoothManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: scan()
        case .unknown, .resetting:
            reset()
            state = .waiting
        case .unauthorized:
            reset()
            state = .unavailable("Allow Bluetooth access for WearableCam in Settings.")
        case .poweredOff:
            reset()
            state = .unavailable("Turn on Bluetooth to find your camera.")
        default:
            reset()
            state = .unavailable("Bluetooth is unavailable on this device.")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard state == .scanning, discovered[peripheral.identifier] == nil else { return }
        discovered[peripheral.identifier] = peripheral
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name ?? "WearableCam"
        devices.append(Device(id: peripheral.identifier, name: name, rssi: RSSI.intValue))
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard camera === peripheral, state == .connecting else { return }
        peripheral.discoverServices([serviceID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard camera === peripheral else { return }
        connectionMessage = error?.localizedDescription ?? "Could not connect to the camera."
        reset()
        scan()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard camera === peripheral else { return }
        if state == .ready || state == .connecting {
            connectionMessage = "Connection lost. Reconnect to check the camera."
        }
        reset()
        scan()
    }
}

extension BluetoothManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard camera === peripheral, state == .connecting else { return }
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == serviceID }) else {
            incompatible()
            return
        }
        peripheral.discoverCharacteristics([commandID, replyID, payloadID], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard camera === peripheral, state == .connecting else { return }
        let characteristics = service.characteristics ?? []
        guard error == nil,
              let command = characteristics.first(where: { $0.uuid == commandID && $0.properties.contains(.write) }),
              let reply = characteristics.first(where: { $0.uuid == replyID && $0.properties.contains(.notify) }),
              let payload = characteristics.first(where: { $0.uuid == payloadID && $0.properties.contains(.read) }) else {
            incompatible()
            return
        }
        self.command = command
        self.reply = reply
        self.payload = payload
        peripheral.setNotifyValue(true, for: reply)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard camera === peripheral, characteristic === reply, state == .connecting else { return }
        guard error == nil, characteristic.isNotifying else {
            incompatible()
            return
        }
        connectTimeout?.cancel()
        state = .ready
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard camera === peripheral, characteristic === command, let error else { return }
        finish(.failure(error))
        close(error.localizedDescription)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard camera === peripheral, let pending else { return }
        do {
            if let error { throw error }
            guard let value = characteristic.value else { throw CameraFailure.protocolError }
            if characteristic === reply {
                let header = try CameraProtocol.Reply(value)
                guard header.token == pending.token, pending.length == nil else { return }
                if let failure = header.failure {
                    finish(.failure(failure))
                } else if header.length == 0 {
                    finish(.success(Data()))
                } else if let payload {
                    self.pending?.length = header.length
                    peripheral.readValue(for: payload)
                }
            } else if characteristic === payload {
                guard let length = pending.length, value.count == length else { throw CameraFailure.protocolError }
                finish(.success(value))
            }
        } catch {
            finish(.failure(error))
            close(error.localizedDescription)
        }
    }
}
