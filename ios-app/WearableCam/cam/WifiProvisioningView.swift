//
//  WifiProvisioningView.swift
//  WearableCam
//
//  Created by zqt  on 07/07/2026.
//

import Foundation
import SwiftUI

struct WifiProvisioningView: View {
    @ObservedObject var bleManager: BluetoothManager
    
    @State private var hotspotSSID = ""
    @State private var hotspotPassword = ""
    
    var body: some View {
        VStack(spacing: 25) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Hotspot Provisioning")
                    .font(.title2)
                    .bold()
                Text("Configure your WearableCam to automatically bridge onto your phone's personal data link.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
            .padding(.top)
            
            VStack(spacing: 15) {
                TextField("Hotspot Name (SSID)", text: $hotspotSSID)
                    .textInputAutocapitalization(.none)
                    .autocorrectionDisabled(true)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                
                SecureField("Hotspot Password", text: $hotspotPassword)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
            }
            .padding(.vertical)
            
            Button(action: {
                bleManager.sendWifi(ssid: hotspotSSID, pass: hotspotPassword)
            }) {
                HStack {
                    Spacer()
                    Label("Sync Credentials", systemImage: "wifi.and.share")
                        .bold()
                    Spacer()
                }
                .padding()
                .background(hotspotSSID.isEmpty || hotspotPassword.isEmpty ? Color.gray : Color.blue)
                .foregroundColor(.white)
                .cornerRadius(12)
            }
            .disabled(hotspotSSID.isEmpty || hotspotPassword.isEmpty)
            
            Spacer()
        }
        .padding()
        .navigationTitle("Network Sync")
        .navigationBarTitleDisplayMode(.inline)
    }
}
