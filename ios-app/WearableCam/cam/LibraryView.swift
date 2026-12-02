import CameraCore
import QuickLook
import SwiftUI

struct LibraryView: View {
    @ObservedObject var model: CameraModel
    @ObservedObject var bluetooth: BluetoothManager
    @Environment(\.dismiss) private var dismiss
    @State private var preview: URL?

    private var canList: Bool {
        guard bluetooth.state == .ready, let status = model.status else { return false }
        return status.storageReady && status.recording == nil
    }

    var body: some View {
        NavigationStack {
            List {
                if model.error != nil {
                    CameraErrorBanner(model: model)
                }
                Section("On this iPhone") {
                    if model.imports.isEmpty {
                        Text("Imported photos and clips appear here.").foregroundStyle(.secondary)
                    }
                    ForEach(model.imports) { item in
                        HStack(spacing: 16) {
                            Button {
                                preview = item.url
                            } label: {
                                Label(item.title, systemImage: item.isPhoto ? "photo" : "film")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.borderless)
                            ShareLink(item: item.url) {
                                Image(systemName: "square.and.arrow.up")
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Share \(item.title)")
                        }
                    }
                }
                Section("On the camera") {
                    cameraFiles
                }
            }
            .navigationTitle("Library")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .quickLookPreview($preview)
            .overlay(alignment: .bottom) {
                if model.work == .downloading || model.work == .encoding {
                    importProgress
                }
            }
        }
        .task(id: canList) {
            if canList { model.refreshAssets() }
        }
    }

    @ViewBuilder private var cameraFiles: some View {
        if bluetooth.state != .ready {
            Text("Connect a camera to see the files on its microSD card.").foregroundStyle(.secondary)
        } else if model.status?.recording != nil {
            Text("Stop recording to import files.").foregroundStyle(.secondary)
        } else if model.status?.storageReady == false {
            Text("The camera’s microSD card is unavailable.").foregroundStyle(.secondary)
        } else if !canList || model.work == .listing {
            ProgressView().accessibilityLabel("Checking camera files")
        } else {
            if model.assets.isEmpty {
                Text("No captures found.").foregroundStyle(.secondary)
            }
            ForEach(model.assets) { asset in
                HStack(spacing: 12) {
                    Image(systemName: asset.mode == .photo ? "photo" : "film")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(asset.mode.title) \(asset.id)")
                        Text(ByteCountFormatter.string(fromByteCount: Int64(asset.size), countStyle: .file))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        model.importAsset(asset)
                    } label: {
                        Label("Import", systemImage: "arrow.down.circle")
                            .labelStyle(.iconOnly)
                            .font(.title2)
                            .frame(width: 44, height: 44)
                    }
                    .disabled(model.work != nil)
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Import \(asset.mode.title) \(asset.id)")
                }
            }
            if model.hasMore {
                Button("Load older captures") { model.refreshAssets(older: true) }
                    .disabled(model.work != nil)
            }
            Button("Refresh camera files", systemImage: "arrow.clockwise") { model.refreshAssets() }
                .disabled(model.work != nil)
        }
    }

    private var importProgress: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(model.work == .encoding ? "Preparing media" : "Importing over Bluetooth")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Button("Cancel", action: model.cancelImport)
                    .font(.subheadline)
                    .frame(minHeight: 44)
            }
            if model.work == .encoding {
                ProgressView().frame(maxWidth: .infinity)
            } else {
                ProgressView(value: model.progress)
                    .accessibilityValue(model.progress.formatted(.percent.precision(.fractionLength(0))))
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding()
    }
}
