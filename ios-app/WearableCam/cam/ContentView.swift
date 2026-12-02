import CameraCore
import SwiftUI
import UIKit

struct ContentView: View {
    @StateObject private var bluetooth: BluetoothManager
    @StateObject private var model: CameraModel
    @State private var showLibrary = false

    @MainActor
    init() {
        let adapter = BluetoothManager()
        _bluetooth = StateObject(wrappedValue: adapter)
        _model = StateObject(wrappedValue: CameraModel(transport: adapter))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    heading
                    if bluetooth.state == .ready {
                        ControlDashboardView(model: model)
                    } else {
                        DeviceDiscoveryView(bluetooth: bluetooth)
                    }
                    CameraErrorBanner(model: model)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(CameraTheme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
        .tint(CameraTheme.accent)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showLibrary) {
            LibraryView(model: model, bluetooth: bluetooth)
                .tint(CameraTheme.accent)
                .preferredColorScheme(.dark)
        }
        .onChange(of: model.work == .downloading || model.work == .encoding) { _, importing in
            UIApplication.shared.isIdleTimerDisabled = importing
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .task { model.loadImports() }
        .task(id: bluetooth.state == .ready) {
            await model.observeConnection(ready: bluetooth.state == .ready)
        }
    }

    private var heading: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("WearableCam")
                    .font(.system(size: 34, weight: .semibold))
                    .tracking(-1.6)
                    .accessibilityAddTraits(.isHeader)
                if bluetooth.state == .ready {
                    Button(action: bluetooth.disconnect) {
                        Label("Disconnect", systemImage: "link")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .disabled(model.work == .control)
                }
            }
            Spacer(minLength: 0)
            Button {
                showLibrary = true
            } label: {
                Label("Library", systemImage: "rectangle.stack")
                    .labelStyle(.iconOnly)
                    .font(.system(size: 19, weight: .medium))
                    .frame(width: 48, height: 48)
                    .background(CameraTheme.panel, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("open-library")
        }
    }
}

enum CameraTheme {
    static let background = Color(red: 0.045, green: 0.055, blue: 0.052)
    static let panel = Color(red: 0.105, green: 0.121, blue: 0.112)
    static let accent = Color(red: 0.80, green: 0.99, blue: 0.46)
}

struct CameraErrorBanner: View {
    @ObservedObject var model: CameraModel

    var body: some View {
        if let message = model.error {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                Text(message).frame(maxWidth: .infinity, alignment: .leading)
                Button(action: model.clearError) {
                    Image(systemName: "xmark")
                        .padding(4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss error")
            }
            .font(.subheadline)
            .padding(14)
            .background(CameraTheme.panel, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}
