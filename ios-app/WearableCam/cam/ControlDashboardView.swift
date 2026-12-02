import CameraCore
import SwiftUI

struct ControlDashboardView: View {
    @ObservedObject var model: CameraModel
    @State private var showInterval = false
    @State private var intervalText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            statusPanel
            modePicker
            if model.mode == .stopMotion && model.status?.recording == nil {
                Button {
                    intervalText = String(model.interval)
                    showInterval = true
                } label: {
                    HStack {
                        Label("Capture interval", systemImage: "timer")
                        Spacer()
                        Text("\(model.interval) s").monospacedDigit()
                        Image(systemName: "chevron.up.chevron.down").font(.caption)
                    }
                    .padding(15)
                    .background(CameraTheme.panel, in: RoundedRectangle(cornerRadius: 13))
                }
                .buttonStyle(.plain)
                .disabled(model.work != nil)
            }
            captureControls
        }
        .sheet(isPresented: $showInterval) { intervalEditor }
    }

    private var statusPanel: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Circle()
                    .fill(indicator)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                Text(statusTitle)
                    .font(.system(.caption, design: .monospaced, weight: .medium))
                    .textCase(.uppercase)
                    .tracking(1)
                Spacer()
                Image(systemName: "dot.radiowaves.left.and.right")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }

            HStack(alignment: .bottom) {
                if let status = model.status, status.recording != nil {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(status.frames.formatted())
                            .font(.system(size: 62, weight: .light, design: .monospaced))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text(status.frames == 1 ? "frame captured" : "frames captured")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text(model.mode.title)
                        .font(.system(size: 42, weight: .light))
                        .tracking(-1.6)
                        .accessibilityAddTraits(.isHeader)
                }
                Spacer()
            }

            if let message = statusDetail {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 178, alignment: .leading)
        .background(CameraTheme.panel, in: RoundedRectangle(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.08))
        }
    }

    private var indicator: Color {
        if model.status?.recording != nil { return .red }
        if model.status?.cameraReady == true && model.status?.storageReady == true { return CameraTheme.accent }
        return .orange
    }

    private var statusTitle: String {
        guard let status = model.status else { return "Checking camera" }
        if status.recording != nil { return "Recording · \(model.mode.title)" }
        if !status.cameraReady || !status.storageReady { return "Needs attention" }
        return "Camera ready"
    }

    private var statusDetail: String? {
        guard let status = model.status else { return nil }
        if !status.cameraReady { return "Check the camera module and restart the board." }
        if !status.storageReady { return "Insert a formatted microSD card and restart the board." }
        if let failure = status.lastFailure { return failure.localizedDescription }
        if model.work == .downloading { return "Importing from camera…" }
        if model.work == .encoding { return "Preparing import…" }
        return model.notice
    }

    private var modePicker: some View {
        Picker("Capture mode", selection: $model.mode) {
            ForEach(CaptureMode.allCases) { mode in
                Text(mode.title).tag(mode)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("capture-mode")
        .disabled(model.status?.recording != nil || model.work != nil)
    }

    private var captureControls: some View {
        HStack(spacing: 12) {
            Button(action: model.capture) {
                HStack(spacing: 10) {
                    if model.work == .control {
                        ProgressView().tint(CameraTheme.background)
                    } else {
                        Image(systemName: model.status?.recording != nil ? "stop.fill" :
                                (model.mode == .photo ? "camera" : "record.circle"))
                    }
                    Text(captureTitle)
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity, minHeight: 58)
                .foregroundStyle(CameraTheme.background)
                .background(model.status?.recording != nil ? Color(red: 1, green: 0.48, blue: 0.44) : CameraTheme.accent,
                            in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .disabled(!model.canCapture)
            .opacity(model.canCapture || model.work == .control ? 1 : 0.45)

            Button(action: model.toggleFlash) {
                let enabled = model.status?.flash == true
                Image(systemName: enabled ? "bolt.fill" : "bolt.slash")
                    .font(.title3)
                    .foregroundStyle(enabled ? CameraTheme.accent : .secondary)
                    .frame(width: 60, height: 58)
                    .background(CameraTheme.panel, in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .disabled(model.status == nil || model.work != nil)
            .accessibilityLabel("Flash")
            .accessibilityValue(model.status?.flash == true ? "On" : "Off")
            .accessibilityHint("Toggles the onboard light for captures")
        }
    }

    private var captureTitle: String {
        if model.status?.recording != nil { return "Stop recording" }
        switch model.mode {
        case .photo: return "Take photo"
        case .stopMotion: return "Start sequence"
        case .video: return "Record video"
        }
    }

    private var intervalEditor: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Seconds", text: $intervalText)
                        .keyboardType(.numberPad)
                        .accessibilityLabel("Interval in seconds")
                    Picker("Preset", selection: $intervalText) {
                        if !["1", "3", "5", "10", "30", "60"].contains(intervalText) {
                            Text("Custom").tag(intervalText)
                        }
                        ForEach(["1", "3", "5", "10", "30", "60"], id: \.self) { value in
                            Text("\(value) s").tag(value)
                        }
                    }
                } header: {
                    Text("Seconds between photos")
                } footer: {
                    Text("Choose 1–3,600 seconds. The finished clip plays at 12 frames per second.")
                }
            }
            .navigationTitle("Capture interval")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showInterval = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        if let value = Int(intervalText), (1...3600).contains(value) {
                            model.interval = value
                            showInterval = false
                        }
                    }
                    .disabled(!(1...3600).contains(Int(intervalText) ?? 0))
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
