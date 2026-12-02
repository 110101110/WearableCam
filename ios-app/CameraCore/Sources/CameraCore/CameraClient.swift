import Foundation

@MainActor
public protocol CameraTransport: AnyObject {
    func exchange(_ operation: CameraProtocol.Operation, arguments: Data) async throws -> Data
}

public struct CameraStatus {
    public let cameraReady: Bool
    public let storageReady: Bool
    public let flash: Bool
    public let recording: CaptureMode?
    public let lastFailure: CameraFailure?
    public let frames: UInt32
}

public struct CameraAsset: Identifiable, Equatable {
    public let id: UInt32
    public let mode: CaptureMode
    public let size: UInt32
}

@MainActor
public struct CameraClient {
    private let transport: any CameraTransport

    public init(transport: any CameraTransport) {
        self.transport = transport
    }

    public func status() async throws -> CameraStatus {
        let data = Array(try await transport.exchange(.status, arguments: Data()))
        guard data.count == 8 else { throw CameraFailure.protocolError }
        guard data[0] == 1 else { throw CameraFailure.unsupportedVersion }
        let mode = CaptureMode(rawValue: data[2])
        guard data[2] == 0 || mode == .stopMotion || mode == .video else {
            throw CameraFailure.protocolError
        }
        return CameraStatus(
            cameraReady: data[1] & 1 != 0,
            storageReady: data[1] & 2 != 0,
            flash: data[1] & 4 != 0,
            recording: mode,
            lastFailure: data[3] == 0 ? nil : CameraFailure(deviceCode: data[3]),
            frames: CameraProtocol.number(in: Data(data), at: 4)
        )
    }

    public func setFlash(_ enabled: Bool) async throws {
        let data = try await transport.exchange(.flash, arguments: Data([enabled ? 1 : 0]))
        guard data.isEmpty else { throw CameraFailure.protocolError }
    }

    public func takePhoto() async throws -> UInt32 {
        try await capture(.photo)
    }

    public func start(_ mode: CaptureMode, intervalSeconds: Int) async throws -> UInt32 {
        guard mode == .video || (mode == .stopMotion && (1...3600).contains(intervalSeconds)) else {
            throw CameraFailure.invalidCommand
        }
        let interval = mode == .video ? 0 : UInt32(intervalSeconds * 1000)
        return try await capture(.start, arguments: Data([mode.rawValue]) + CameraProtocol.encode(interval))
    }

    public func stop() async throws -> UInt32 {
        try await capture(.stop)
    }

    private func capture(_ operation: CameraProtocol.Operation, arguments: Data = Data()) async throws -> UInt32 {
        let data = try await transport.exchange(operation, arguments: arguments)
        guard data.count == 4 else { throw CameraFailure.protocolError }
        let id = CameraProtocol.number(in: data, at: 0)
        guard id > 0 else { throw CameraFailure.protocolError }
        return id
    }

    public func assets(before cursor: UInt32 = 0) async throws -> [CameraAsset] {
        let data = try await transport.exchange(.list, arguments: CameraProtocol.encode(cursor))
        guard data.count.isMultiple(of: 9), data.count / 9 <= CameraProtocol.pageSize else {
            throw CameraFailure.protocolError
        }
        var previous = cursor
        return try stride(from: 0, to: data.count, by: 9).map { offset in
            let id = CameraProtocol.number(in: data, at: offset)
            let size = CameraProtocol.number(in: data, at: offset + 5)
            guard id > 0, size > 0, previous == 0 || id < previous,
                  let mode = CaptureMode(rawValue: data[data.startIndex + offset + 4]) else {
                throw CameraFailure.protocolError
            }
            previous = id
            return CameraAsset(id: id, mode: mode, size: size)
        }
    }

    /// Download into an empty file. On failure the caller owns the partial file.
    public func download(_ asset: CameraAsset, into file: FileHandle,
                         progress: (Double) -> Void) async throws {
        let key = CameraProtocol.encode(asset.id) + Data([asset.mode.rawValue])
        var offset: UInt32 = 0
        while offset < asset.size {
            try Task.checkCancellation()
            let data = try await transport.exchange(.read, arguments: key + CameraProtocol.encode(offset))
            let expected = min(CameraProtocol.chunkSize, Int(asset.size - offset))
            guard data.count == expected else { throw CameraFailure.protocolError }
            try file.write(contentsOf: data)
            offset += UInt32(data.count)
            progress(Double(offset) / Double(asset.size))
        }
        try Task.checkCancellation()
    }
}
