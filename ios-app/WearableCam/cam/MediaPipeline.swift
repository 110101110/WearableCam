import AVFoundation
import CameraCore
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The same transform can be applied to a photo or to each decoded clip frame.
protocol FrameProcessor: Sendable {
    func process(_ frame: CGImage) throws -> CGImage
}

protocol MediaExporter: Sendable {
    func export(_ input: URL, to output: URL, mode: CaptureMode) async throws
}

actor MediaPipeline: MediaExporter {
    private let processor: (any FrameProcessor)?

    init(processor: (any FrameProcessor)? = nil) {
        self.processor = processor
    }

    func export(_ input: URL, to output: URL, mode: CaptureMode) async throws {
        if mode == .photo {
            let frame = try decode(Data(contentsOf: input))
            if processor == nil {
                try FileManager.default.copyItem(at: input, to: output)
            } else {
                guard let destination = CGImageDestinationCreateWithURL(output as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
                    throw MediaError.encoding
                }
                CGImageDestinationAddImage(destination, frame, nil)
                guard CGImageDestinationFinalize(destination) else { throw MediaError.encoding }
            }
            return
        }

        let file = try FileHandle(forReadingFrom: input)
        defer { try? file.close() }
        var stream = FrameStream(file: file)
        guard let first = try stream.next() else { throw MediaError.invalidImage }
        let image = try decode(first.jpeg)
        let movie = try MovieWriter(url: output, width: image.width, height: image.height)
        do {
            try await movie.append(image, at: .zero)
            var frameCount: Int64 = 1
            var endTime = mode == .stopMotion ? CMTime(value: 1, timescale: 12) : CMTime(value: 125, timescale: 1000)
            var lastTimestamp = first.elapsedMilliseconds
            while let frame = try stream.next() {
                try Task.checkCancellation()
                let time: CMTime
                if mode == .stopMotion {
                    time = CMTime(value: frameCount, timescale: 12)
                    endTime = CMTime(value: frameCount + 1, timescale: 12)
                } else {
                    time = CMTime(value: Int64(frame.elapsedMilliseconds), timescale: 1000)
                    let duration = frame.elapsedMilliseconds - lastTimestamp
                    endTime = time + CMTime(value: Int64(min(duration, 125)), timescale: 1000)
                    lastTimestamp = frame.elapsedMilliseconds
                }
                let image = try autoreleasepool { try decode(frame.jpeg) }
                try await movie.append(image, at: time)
                frameCount += 1
            }
            try await movie.finish(at: endTime)
        } catch {
            movie.cancel()
            throw error
        }
    }

    private func decode(_ jpeg: Data) throws -> CGImage {
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
              CGImageSourceGetType(source) as String? == UTType.jpeg.identifier,
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else {
            throw MediaError.invalidImage
        }
        return try processor?.process(image) ?? image
    }
}

private enum MediaError: LocalizedError {
    case invalidImage, encoding

    var errorDescription: String? {
        switch self {
        case .invalidImage: return "The camera file contains an incomplete or invalid image."
        case .encoding: return "The media could not be encoded."
        }
    }
}

private final class MovieWriter {
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let adaptor: AVAssetWriterInputPixelBufferAdaptor
    private let width: Int
    private let height: Int

    init(url: URL, width: Int, height: Int) throws {
        // H.264 requires even output dimensions.
        self.width = width + width % 2
        self.height = height + height % 2
        writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: self.width,
            AVVideoHeightKey: self.height,
            AVVideoCompressionPropertiesKey: [AVVideoAllowFrameReorderingKey: false]
        ])
        input.mediaTimeScale = 12_000
        adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: self.width,
            kCVPixelBufferHeightKey as String: self.height,
            kCVPixelBufferCGImageCompatibilityKey as String: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey as String: true
        ])
        guard writer.canAdd(input) else { throw MediaError.encoding }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? MediaError.encoding }
        writer.startSession(atSourceTime: .zero)
    }

    func append(_ image: CGImage, at time: CMTime) async throws {
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(15)
        while !input.isReadyForMoreMediaData {
            guard writer.status == .writing, clock.now < deadline else {
                throw writer.error ?? MediaError.encoding
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        try Task.checkCancellation()
        guard writer.status == .writing, let pool = adaptor.pixelBufferPool else {
            throw writer.error ?? MediaError.encoding
        }
        var buffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, pool, &buffer) == kCVReturnSuccess,
              let buffer else { throw MediaError.encoding }
        try draw(image, into: buffer)
        guard adaptor.append(buffer, withPresentationTime: time) else { throw writer.error ?? MediaError.encoding }
    }

    private func draw(_ image: CGImage, into buffer: CVPixelBuffer) throws {
        guard CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess else { throw MediaError.encoding }
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let context = CGContext(
            data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        ) else { throw MediaError.encoding }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let target = AVMakeRect(aspectRatio: CGSize(width: image.width, height: image.height), insideRect: bounds)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(bounds)
        context.draw(image, in: target)
    }

    func finish(at end: CMTime) async throws {
        writer.endSession(atSourceTime: end)
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw writer.error ?? MediaError.encoding }
    }

    func cancel() {
        if writer.status == .writing { writer.cancelWriting() }
    }
}
