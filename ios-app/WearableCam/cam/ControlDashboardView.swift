import SwiftUI

struct ControlDashboardView: View {
    @ObservedObject var bleManager: BluetoothManager
    
    // Manage state tracking loops for your hardware toggles
    @State private var isRecording = false
    @State private var isFlashOn = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 35) {
                
                // 1. SYSTEM TELEMETRY CARD
                VStack(alignment: .leading, spacing: 15) {
                    Text("Device Status")
                        .font(.caption)
                        .bold()
                        .foregroundColor(.secondary)
                        .textCase(.uppercase)
                    
                    HStack(spacing: 15) {
                        Image(systemName: batteryIcon(for: bleManager.batteryLevel))
                            .font(.title3)
                            .foregroundColor(batteryColor(for: bleManager.batteryLevel))
                        
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text("Camera Battery")
                                    .font(.body)
                                Spacer()
                                Text("\(bleManager.batteryLevel)%")
                                    .font(.subheadline).bold()
                                    .foregroundColor(.secondary)
                            }
                            
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule()
                                        .fill(Color(.systemGray5))
                                        .frame(height: 8)
                                    
                                    Capsule()
                                        .fill(batteryColor(for: bleManager.batteryLevel))
                                        .frame(width: geo.size.width * CGFloat(Double(bleManager.batteryLevel) / 100.0), height: 8)
                                }
                            }
                            .frame(height: 8)
                        }
                    }
                }
                .padding()
                .background(Color(.secondarySystemGroupedBackground))
                .cornerRadius(12)
                
                // 2. INDIVIDUAL ROUND BUTTON CONTROLS (HORIZONTAL GRID)
                VStack(spacing: 15) {
                    Text("Hardware Controls")
                        .font(.caption)
                        .bold()
                        .foregroundColor(.secondary)
                        .textCase(.uppercase)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    
                    HStack(spacing: 40) {
                        // --- BUTTON A: SHUTTER ---
                        Button(action: {
                            bleManager.triggerShutter()
                        }) {
                            VStack(spacing: 8) {
                                Image(systemName: "camera.fill")
                                    .font(.title)
                                    .frame(width: 70, height: 70)
                                    .overlay(Circle().stroke(Color.blue, lineWidth: 2))
                                Text("Shutter")
                                    .font(.caption)
                            }
                        }
                        .buttonStyle(BorderlessButtonStyle())
                        
                        // --- BUTTON B: FLASH ---
                        Button(action: {
                            isFlashOn.toggle()
                            bleManager.setFlash(on: isFlashOn)
                        }) {
                            VStack(spacing: 8) {
                                Image(systemName: isFlashOn ? "bolt.fill" : "bolt.slash.fill")
                                    .font(.title)
                                    .foregroundColor(isFlashOn ? .orange : .gray)
                                    .frame(width: 70, height: 70)
                                    .overlay(Circle().stroke(isFlashOn ? Color.orange : Color.gray, lineWidth: 2))
                                Text("Flash")
                                    .font(.caption)
                            }
                        }
                        .buttonStyle(BorderlessButtonStyle())
                        
                        // --- BUTTON C: RECORD ---
                        Button(action: {
                            isRecording.toggle()
                            bleManager.setRecord(on: isRecording)
                        }) {
                            VStack(spacing: 8) {
                                Image(systemName: isRecording ? "stop.circle.fill" : "record.circle")
                                    .font(.title)
                                    .foregroundColor(.red)
                                    .frame(width: 70, height: 70)
                                    .overlay(Circle().stroke(Color.red, lineWidth: 2))
                                Text(isRecording ? "Stop" : "Record")
                                    .font(.caption)
                            }
                        }
                        .buttonStyle(BorderlessButtonStyle())
                    }
                    .padding(.vertical)
                }
                .padding()
                .background(Color(.secondarySystemGroupedBackground))
                .cornerRadius(12)
                
                // 3. SEPARATED VIEW NAVIGATION LINK
                NavigationLink(destination: WifiProvisioningView(bleManager: bleManager)) {
                    HStack {
                        Label("Configure Camera Wi-Fi", systemImage: "wifi")
                            .foregroundColor(.primary)
                            .bold()
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundColor(.secondary)
                    }
                    .padding()
                    .background(Color(.secondarySystemGroupedBackground))
                    .cornerRadius(12)
                }
                
                Spacer()
            }
            .padding()
            .navigationTitle("WearableCam")
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
        }
    }
    
    // --- Telemetry Helpers ---
    private func batteryIcon(for level: Int) -> String {
        switch level {
        case 0...20:   return "battery.25"
        case 21...50:  return "battery.50"
        case 51...85:  return "battery.75"
        default:       return "battery.100"
        }
    }
    
    private func batteryColor(for level: Int) -> Color {
        switch level {
        case 0...20:   return .red
        case 21...50:  return .orange
        default:       return .green
        }
    }
}
