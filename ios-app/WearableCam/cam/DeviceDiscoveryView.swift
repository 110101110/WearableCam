//
//  DiscoveryView.swift
//  WearableCam
//
//  Created by zqt  on 07/07/2026.
//

import SwiftUI

struct DeviceDiscoveryView: View {
    @ObservedObject var bleManager: BluetoothManager
    @State private var isAnimating = false
    
    var body: some View {
        VStack(spacing: 35) {
            Spacer()
            
            ZStack {
                Circle()
                    .stroke(Color.blue.opacity(0.2), lineWidth: 2)
                    .frame(width: 160, height: 160)
                    .scaleEffect(isAnimating ? 1.4 : 0.9)
                    .opacity(isAnimating ? 0.0 : 1.0)
                
                Circle()
                    .fill(Color.blue.opacity(0.1))
                    .frame(width: 120, height: 120)
                
                Image(systemName: "camera.aperture")
                    .font(.system(size: 50))
                    .foregroundColor(.blue)
            }
            .onAppear {
                withAnimation(Animation.easeInOut(duration: 1.5).repeatForever(autoreverses: false)) {
                    isAnimating = true
                }
            }
            
            VStack(spacing: 8) {
                Text("Searching for WearableCam")
                    .font(.title2)
                    .bold()
                Text("Make sure your camera hardware is powered on.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal)
            
            ProgressView()
                .scaleEffect(1.2)
            
            Spacer()
        }
    }
}
