import Foundation

public enum CameraProtocol {
    public static let service = "35045262-27AE-4696-8847-FD5988704DDE"
    public static let command = "35045262-27AE-4696-8847-FD5988704DE5"
    public static let reply = "35045262-27AE-4696-8847-FD5988704DE6"
    public static let payload = "35045262-27AE-4696-8847-FD5988704DE7"
    public static let chunkSize = 512
    public static let pageSize = 12

    public enum Operation: UInt8 {
        case status = 1, flash, photo, start, stop, list, read
    }

    public static func request(_ operation: Operation, token: UInt16, arguments: Data) -> Data {
        Data([UInt8(truncatingIfNeeded: token), UInt8(token >> 8), operation.rawValue]) + arguments
    }

    public struct Reply {
        public let token: UInt16
        public let length: Int
        public let failure: CameraFailure?

        public init(_ bytes: Data) throws {
            guard bytes.count == 5 else { throw CameraFailure.protocolError }
            token = UInt16(bytes[bytes.startIndex]) | UInt16(bytes[bytes.startIndex + 1]) << 8
            let code = bytes[bytes.startIndex + 2]
            length = Int(bytes[bytes.startIndex + 3]) | Int(bytes[bytes.startIndex + 4]) << 8
            guard length <= CameraProtocol.chunkSize, code == 0 || length == 0 else {
                throw CameraFailure.protocolError
            }
            failure = code == 0 ? nil : CameraFailure(deviceCode: code)
        }
    }

    static func encode(_ number: UInt32) -> Data {
        withUnsafeBytes(of: number.littleEndian) { Data($0) }
    }

    public static func number(in data: Data, at index: Int) -> UInt32 {
        precondition(index >= 0 && data.count - index >= 4)
        return data.withUnsafeBytes { bytes in
            UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: index, as: UInt32.self))
        }
    }
}

public enum CaptureMode: UInt8, CaseIterable, Identifiable {
    case photo = 1, stopMotion, video
    public var id: UInt8 { rawValue }

    public var title: String {
        switch self {
        case .photo: return "Photo"
        case .stopMotion: return "Stop motion"
        case .video: return "Video"
        }
    }
}

public enum CameraFailure: LocalizedError, Equatable {
    case protocolError, unsupportedVersion, invalidCommand, recording, camera, storage, missing, disconnected, timeout

    init(deviceCode: UInt8) {
        switch deviceCode {
        case 1: self = .invalidCommand
        case 2: self = .recording
        case 3: self = .camera
        case 4: self = .storage
        case 5: self = .missing
        default: self = .protocolError
        }
    }

    public var errorDescription: String? {
        switch self {
        case .protocolError: return "The camera sent an invalid response."
        case .unsupportedVersion: return "The camera firmware uses a different protocol version."
        case .invalidCommand: return "The camera rejected the command."
        case .recording: return "Stop the recording before importing or starting another capture."
        case .camera: return "Camera capture failed. Check the camera ribbon and board power."
        case .storage: return "The microSD card is unavailable, full, or failed to write."
        case .missing: return "The file could not be read from the camera."
        case .disconnected: return "The Bluetooth connection closed."
        case .timeout: return "The camera did not respond. Reconnect and check the capture status."
        }
    }
}
