
import SwiftUI

struct ContentView: View {
    @StateObject private var bleManager = BluetoothManager()
    
    var body: some View {
        Group {
            if !bleManager.isConnected {
                ControlDashboardView(bleManager: bleManager)
            } else {
                DeviceDiscoveryView(bleManager: bleManager)
            }
        }
        .animation(.easeInOut(duration: 0.4), value: bleManager.isConnected)
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
