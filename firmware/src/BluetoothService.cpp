#include "BluetoothService.h"
#include <Arduino.h>
#include <BLE2902.h>
#include <BLEDevice.h>
#include <atomic>
#include <cstring>

namespace BluetoothService {
namespace {
QueueHandle_t requests;
std::atomic<uint32_t> generation{0};
BLECharacteristic* response;
BLECharacteristic* payload;

class Connections : public BLEServerCallbacks {
  void onConnect(BLEServer*) override { ++generation; }
  void onDisconnect(BLEServer*) override {
    ++generation;
    BLEDevice::startAdvertising();
  }
};

class Commands : public BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic* characteristic) override {
    const auto value = characteristic->getValue();
    if (value.size() < 3) return;
    Request request{};
    request.connection = generation.load();
    request.size = value.size();
    memcpy(request.bytes, value.data(), min(value.size(), sizeof(request.bytes)));
    xQueueSend(requests, &request, 0);
  }
};

Connections connections;
Commands commands;
}

void begin() {
  requests = xQueueCreate(4, sizeof(Request));
  if (!requests) {
    Serial.println("Could not allocate Bluetooth command queue");
    return;
  }
  BLEDevice::init("WearableCam");
  BLEDevice::setMTU(517);
  auto* server = BLEDevice::createServer();
  server->setCallbacks(&connections);
  auto* service = server->createService(Wire::Service);
  auto* command = service->createCharacteristic(Wire::Command, BLECharacteristic::PROPERTY_WRITE);
  command->setCallbacks(&commands);
  response = service->createCharacteristic(Wire::Reply, BLECharacteristic::PROPERTY_NOTIFY);
  response->addDescriptor(new BLE2902());
  payload = service->createCharacteristic(Wire::Payload, BLECharacteristic::PROPERTY_READ);
  service->start();

  auto* advertising = BLEDevice::getAdvertising();
  advertising->addServiceUUID(Wire::Service);
  advertising->setScanResponse(true);
  BLEDevice::startAdvertising();
}

uint32_t connection() { return generation.load(); }

bool receive(Request& request) {
  return requests && xQueueReceive(requests, &request, 0) == pdTRUE;
}

void reply(const Request& request, Wire::Result result, uint8_t* data, size_t size) {
  if (connection() != request.connection) return;
  if (size) payload->setValue(data, size);
  uint8_t header[] = {
    request.bytes[0], request.bytes[1], static_cast<uint8_t>(result),
    static_cast<uint8_t>(size), static_cast<uint8_t>(size >> 8)
  };
  response->setValue(header, sizeof(header));
  response->notify();
}
}
