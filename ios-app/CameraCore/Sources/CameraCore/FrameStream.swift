import Foundation

public struct CameraFrame {
    public let elapsedMilliseconds: UInt32
    public let jpeg: Data
}

/// Reader for the camera's timestamped JPEG clip format.
public struct FrameStream {
    private let file: FileHandle
    private var previous: UInt32?

    public init(file: FileHandle) {
        self.file = file
    }

    public mutating func next() throws -> CameraFrame? {
        guard let header = try file.read(upToCount: 8), !header.isEmpty else { return nil }
        guard header.count == 8 else { throw CameraFailure.protocolError }
        let elapsed = CameraProtocol.number(in: header, at: 0)
        let size = Int(CameraProtocol.number(in: header, at: 4))
        guard (2...(1024 * 1024)).contains(size),
              previous.map({ elapsed > $0 }) ?? (elapsed == 0),
              let jpeg = try file.read(upToCount: size), jpeg.count == size,
              jpeg.starts(with: [0xff, 0xd8]) else {
            throw CameraFailure.protocolError
        }
        previous = elapsed
        return CameraFrame(elapsedMilliseconds: elapsed, jpeg: jpeg)
    }
}
