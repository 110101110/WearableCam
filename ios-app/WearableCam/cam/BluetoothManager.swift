//
//  BluetoothManager.swift
//  cam
//
//  Created by zqt  on 03/07/2026.
//

import Foundation
import CoreBluetooth

class BluetoothManager: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate{
    
    let serviceUIDD = CBUUID(string:"35045262-27AE-4696-8847-FD5988704DDE")
    let uShutter    = CBUUID(string:"35045262-27AE-4696-8847-FD5988704DDF")
    let uRecord     = CBUUID(string:"35045262-27AE-4696-8847-FD5988704DE0")
    let uFlash      = CBUUID(string:"35045262-27AE-4696-8847-FD5988704DE1")
    let uBattery    = CBUUID(string:"35045262-27AE-4696-8847-FD5988704DE2")
    let uWifiSSID   = CBUUID(string:"35045262-27AE-4696-8847-FD5988704DE3")
    let uWifiPass   = CBUUID(string:"35045262-27AE-4696-8847-FD5988704DE4")
    
    @Published var isConnected = false
    @Published var batteryLevel: Int = 0
    
    private var centralManager: CBCentralManager!
    private var peripheral: CBPeripheral?
    
    private var charShutter: CBCharacteristic?
    private var charRecord: CBCharacteristic?
    private var charFlash: CBCharacteristic?
    private var charWifiSSID: CBCharacteristic?
    private var charWifiPass: CBCharacteristic?
    
    override init() {
        super.init()
        centralManager = CBCentralManager(delegate:self, queue:nil)
    }
    
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn{
            centralManager.scanForPeripherals(withServices: [serviceUIDD], options: nil)
        }
    }
    
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        self.peripheral = peripheral
        self.peripheral?.delegate = self
        centralManager.stopScan()
        centralManager.connect(peripheral, options: nil)
    }
    
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        isConnected = true
        peripheral.discoverServices([serviceUIDD])
    }
    
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: (any Error)?) {
        guard let services = peripheral.services else { return }
        for service in services where service.uuid == serviceUIDD{
            peripheral.discoverCharacteristics([uShutter, uRecord, uFlash, uBattery, uWifiSSID, uWifiPass], for: service)
        }
    }
    
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?) {
        guard let characteristics = service.characteristics else { return }
        for char in characteristics{
            switch char.uuid{
            case uShutter: charShutter = char
            case uRecord: charRecord = char
            case uFlash: charFlash = char
            case uWifiSSID: charWifiSSID = char
            case uWifiPass: charWifiPass = char
            case uBattery:
                peripheral.setNotifyValue(true, for: char)
                peripheral.readValue(for: char)
            default: break
            }
        }
    }
    

    //    outbound control functions
    //    shutter
    func triggerShutter(){
        guard let p = peripheral, let c = charShutter else { return }
        p.writeValue(Data([0x01]), for: c, type: .withResponse)
    }

    //    record
    func setRecord(on: Bool){
        guard let p = peripheral, let c = charRecord else { return }
        p.writeValue(Data([on ? 0x01 : 0x00]), for: c, type: .withResponse)
    }

    //    flash light
    func setFlash(on: Bool){
        guard let p = peripheral, let c = charFlash else { return }
        p.writeValue(Data([on ? 0x01 : 0x00]), for: c, type: .withResponse)
    }
    
    //    wifi connection
    func sendWifi(ssid: String, pass: String){
        guard let p = peripheral, let cSSID = charWifiSSID, let cPass = charWifiPass else { return }
        if let sData = ssid.data(using: .utf8) {p.writeValue(sData, for: cSSID, type: .withResponse)}

        //        add pause before sending the password to avoid collison
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if let pData = pass.data(using: .utf8) {p.writeValue(pData, for: cPass, type: .withResponse)}
        }
    }
    
    //    inbound data functions, batter level
    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: (any Error)?) {
        if characteristic.uuid == uBattery, let data = characteristic.value, let firstByte = data.first{
            DispatchQueue.main.async {
                self.batteryLevel = Int(firstByte)
            }
        }
    }
}
