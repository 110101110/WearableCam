import Foundation
import XCTest
@testable import CameraCore

final class CameraCoreTests: XCTestCase {
    func testReplyValidationAndLittleEndianToken() throws {
        let reply = try CameraProtocol.Reply(Data([0x34, 0x12, 0, 0, 2]))
        XCTAssertEqual(reply.token, 0x1234)
        XCTAssertEqual(reply.length, 512)
        XCTAssertNil(reply.failure)
        XCTAssertEqual(try CameraProtocol.Reply(Data([0, 0, 4, 0, 0])).failure, .storage)
        XCTAssertThrowsError(try CameraProtocol.Reply(Data([0, 0, 0, 1, 2])))
        XCTAssertThrowsError(try CameraProtocol.Reply(Data([0, 0, 4, 1, 0])))
    }

    @MainActor
    func testStopMotionStartsWithMillisecondsOnWire() async throws {
        let transport = StubTransport(responses: [CameraProtocol.encode(42)])
        let client = CameraClient(transport: transport)
        let id = try await client.start(.stopMotion, intervalSeconds: 3)
        XCTAssertEqual(id, 42)
        XCTAssertEqual(transport.operations, [.start])
        XCTAssertEqual(transport.arguments, [Data([2, 0xb8, 0x0b, 0, 0])])
    }

    @MainActor
    func testDownloadUsesExactOffsetsAndValidatesFinalChunk() async throws {
        let first = Data(repeating: 0xa5, count: 512)
        let final = Data([0x10, 0x11, 0x12])
        let transport = StubTransport(responses: [first, final])
        let client = CameraClient(transport: transport)
        let asset = CameraAsset(id: 7, mode: .photo, size: 515)
        let url = try temporaryFile()
        defer { try? FileManager.default.removeItem(at: url) }

        let file = try FileHandle(forWritingTo: url)
        defer { try? file.close() }
        var progress = [Double]()
        try await client.download(asset, into: file) { progress.append($0) }
        XCTAssertEqual(transport.operations, [.read, .read])
        XCTAssertEqual(transport.arguments, [
            Data([7, 0, 0, 0, 1, 0, 0, 0, 0]),
            Data([7, 0, 0, 0, 1, 0, 2, 0, 0])
        ])
        XCTAssertEqual(try Data(contentsOf: url), first + final)
        XCTAssertEqual(progress.last, 1)

        let broken = CameraClient(transport: StubTransport(responses: [first, Data([1])]))
        do {
            try file.seek(toOffset: 0)
            try await broken.download(asset, into: file) { _ in }
            XCTFail("Accepted a truncated final chunk")
        } catch {
            XCTAssertEqual(error as? CameraFailure, .protocolError)
        }
    }

    func testFrameStreamRejectsPartialFrame() throws {
        let jpeg = Data([0xff, 0xd8, 0xff, 0xd9])
        let frame = CameraProtocol.encode(0) + CameraProtocol.encode(4) + jpeg
        let partial = CameraProtocol.encode(125) + CameraProtocol.encode(5) + jpeg
        let url = try temporaryFile(data: frame + partial)
        defer { try? FileManager.default.removeItem(at: url) }

        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        var stream = FrameStream(file: file)
        XCTAssertEqual(try stream.next()?.jpeg, jpeg)
        XCTAssertThrowsError(try stream.next())
    }

    private func temporaryFile(data: Data = Data()) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try data.write(to: url)
        return url
    }
}

@MainActor
private final class StubTransport: CameraTransport {
    private var responses: [Data]
    var operations: [CameraProtocol.Operation] = []
    var arguments: [Data] = []

    init(responses: [Data]) {
        self.responses = responses
    }

    func exchange(_ operation: CameraProtocol.Operation, arguments: Data) async throws -> Data {
        operations.append(operation)
        self.arguments.append(arguments)
        guard !responses.isEmpty else { throw CameraFailure.protocolError }
        return responses.removeFirst()
    }
}
