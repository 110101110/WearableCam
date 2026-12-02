import SwiftUI

struct DeviceDiscoveryView: View {
    @ObservedObject var bluetooth: BluetoothManager

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(CameraTheme.accent)
                .accessibilityHidden(true)

            Text(title)
                .font(.title2.weight(.medium))
                .accessibilityAddTraits(.isHeader)

            switch bluetooth.state {
            case .unavailable(let message):
                Text(message).foregroundStyle(.secondary)
            case .waiting, .connecting:
                ProgressView()
            case .scanning:
                if bluetooth.devices.isEmpty {
                    Text("Power on the camera and keep it nearby.")
                        .foregroundStyle(.secondary)
                    ProgressView().accessibilityLabel("Scanning for cameras")
                } else {
                    ForEach(bluetooth.devices) { device in
                        Button {
                            bluetooth.connect(device)
                        } label: {
                            HStack {
                                Image(systemName: "camera")
                                Text(device.name)
                                Spacer()
                                Image(systemName: "chevron.right").font(.caption)
                            }
                            .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Connect to this camera")
                    }
                }
            case .ready: EmptyView()
            }

            if let message = bluetooth.connectionMessage {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 178, alignment: .leading)
        .background(CameraTheme.panel, in: RoundedRectangle(cornerRadius: 22))
    }

    private var title: String {
        switch bluetooth.state {
        case .waiting: return "Starting Bluetooth"
        case .connecting: return "Connecting"
        case .scanning: return bluetooth.devices.isEmpty ? "Looking for cameras" : "Choose a camera"
        case .unavailable: return "Bluetooth unavailable"
        case .ready: return "Camera connected"
        }
    }
}
