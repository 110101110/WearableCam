#pragma once
#include "Protocol.h"

namespace BluetoothService {
struct Request {
  uint32_t connection;
  uint8_t bytes[12];
  size_t size;
};

void begin();
uint32_t connection();
bool receive(Request& request);
void reply(const Request& request, Wire::Result result, uint8_t* data, size_t size);
}
