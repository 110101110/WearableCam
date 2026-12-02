import CameraCore
import Combine
import Foundation

@MainActor
final class CameraModel: ObservableObject {
    enum Work: Equatable {
        case control, listing, downloading, encoding
    }

    @Published private(set) var status: CameraStatus?
    @Published private(set) var assets: [CameraAsset] = []
    @Published private(set) var imports: [LocalMedia] = []
    @Published private(set) var hasMore = false
    @Published private(set) var work: Work?
    @Published private(set) var progress = 0.0
    @Published private(set) var notice: String?
    @Published private(set) var error: String?
    @Published var mode: CaptureMode = .photo
    @Published var interval = 3

    private let client: CameraClient
    private let library = ImportLibrary()
    private let pipeline: any MediaExporter

    private var operation: Task<Void, Never>?
    private var polling = false
    private var connectionVersion = 0

    init(transport: any CameraTransport, pipeline: any MediaExporter = MediaPipeline()) {
        client = CameraClient(transport: transport)
        self.pipeline = pipeline
    }

    var canCapture: Bool {
        guard let status else { return false }
        return work == nil && (status.recording != nil || (status.cameraReady && status.storageReady))
    }

    func loadImports() {
        do { imports = try library.items() }
        catch { self.error = error.localizedDescription }
    }

    func observeConnection(ready: Bool) async {
        connectionVersion += 1
        let version = connectionVersion
        if !ready {
            status = nil
            assets = []
            hasMore = false
            notice = nil
            if work != .encoding { operation?.cancel() }
            return
        }
        while !Task.isCancelled {
            if work == nil {
                polling = true
                defer { polling = false }
                do {
                    let updated = try await client.status()
                    guard !Task.isCancelled, version == connectionVersion else { return }
                    if let recording = updated.recording { mode = recording }
                    status = updated
                } catch {
                    if !Task.isCancelled && version == connectionVersion {
                        self.error = error.localizedDescription
                    }
                }
            }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    func clearError() { error = nil }

    func capture() {
        guard canCapture else { return }
        let selected = mode
        let interval = interval
        let wasRecording = status?.recording != nil
        perform(.control) {
            if wasRecording {
                let id = try await self.client.stop()
                self.notice = "Clip \(id) saved to the camera"
                self.assets = []
                self.hasMore = false
            } else if selected == .photo {
                let id = try await self.client.takePhoto()
                self.notice = "Photo \(id) saved to the camera"
                self.assets = []
                self.hasMore = false
            } else {
                _ = try await self.client.start(selected, intervalSeconds: interval)
                self.notice = nil
            }
            self.status = try await self.client.status()
        }
    }

    func toggleFlash() {
        guard let status else { return }
        perform(.control) {
            try await self.client.setFlash(!status.flash)
            self.status = try await self.client.status()
        }
    }

    func refreshAssets(older: Bool = false) {
        let cursor = older ? assets.last?.id ?? 0 : 0
        perform(.listing) {
            let page = try await self.client.assets(before: cursor)
            if cursor == 0 { self.assets = page }
            else { self.assets.append(contentsOf: page) }
            self.hasMore = page.count == CameraProtocol.pageSize
        }
    }

    func importAsset(_ asset: CameraAsset) {
        perform(.downloading) {
            let staging = try self.library.stagingDirectory()
            defer { try? FileManager.default.removeItem(at: staging) }
            let source = staging.appendingPathComponent("download")
            let output = staging.appendingPathComponent(asset.mode == .photo ? "export.jpg" : "export.mp4")
            guard FileManager.default.createFile(atPath: source.path, contents: nil) else {
                throw CocoaError(.fileWriteUnknown)
            }
            let file = try FileHandle(forWritingTo: source)
            do {
                defer { try? file.close() }
                try await self.client.download(asset, into: file) { fraction in
                    if fraction == 1 || fraction - self.progress >= 0.005 {
                        self.progress = fraction
                    }
                }
                try file.synchronize()
            }
            self.work = .encoding
            try await self.pipeline.export(source, to: output, mode: asset.mode)
            try Task.checkCancellation()
            let imported = try self.library.save(output, for: asset)
            self.imports.insert(imported, at: 0)
            self.notice = "\(imported.title) imported"
        }
    }

    func cancelImport() {
        if work == .downloading || work == .encoding { operation?.cancel() }
    }

    private func perform(_ kind: Work, action: @escaping @MainActor () async throws -> Void) {
        guard work == nil else { return }
        work = kind
        progress = 0
        error = nil
        operation = Task {
            defer {
                work = nil
                operation = nil
            }
            do {
                // A background status read may already own the single Bluetooth request slot.
                while polling { try await Task.sleep(for: .milliseconds(20)) }
                try Task.checkCancellation()
                try await action()
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }
}
