import CameraCore
import Foundation

struct LocalMedia: Identifiable {
    let url: URL
    var id: URL { url }
    var title: String { url.deletingPathExtension().lastPathComponent }
    var isPhoto: Bool { url.pathExtension == "jpg" }
}

struct ImportLibrary {
    private let files = FileManager.default

    private func directory() throws -> URL {
        let support = try files.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                    appropriateFor: nil, create: true)
        let destination = support.appendingPathComponent("Camera Imports", isDirectory: true)
        try files.createDirectory(at: destination, withIntermediateDirectories: true)
        return destination
    }

    func items() throws -> [LocalMedia] {
        let urls = try files.contentsOfDirectory(at: directory(), includingPropertiesForKeys: [.creationDateKey])
        return urls.filter { ["jpg", "mp4"].contains($0.pathExtension) }
            .map { url in
                let date = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate
                return (LocalMedia(url: url), date ?? .distantPast)
            }
            .sorted { $0.1 > $1.1 }
            .map { $0.0 }
    }

    func stagingDirectory() throws -> URL {
        let url = files.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: url, withIntermediateDirectories: false)
        return url
    }

    func save(_ output: URL, for asset: CameraAsset) throws -> LocalMedia {
        let root = try directory()
        let title = asset.mode.title + " " + String(asset.id)
        var destination = root.appendingPathComponent(title).appendingPathExtension(output.pathExtension)
        var copy = 2
        while files.fileExists(atPath: destination.path) {
            destination = root.appendingPathComponent("\(title) (\(copy))").appendingPathExtension(output.pathExtension)
            copy += 1
        }
        try files.moveItem(at: output, to: destination)
        return LocalMedia(url: destination)
    }
}
