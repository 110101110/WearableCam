#include <Arduino.h>
#include "BluetoothService.h"
#include "CaptureController.h"

namespace {
using Wire::Mode;
using Wire::Op;
using Wire::Result;

MediaStore store;
CaptureController capture(store);
uint32_t connection = 0;

Result dispatch(const BluetoothService::Request& request, uint8_t* output, size_t& length) {
  const uint8_t* args = request.bytes + 3;
  const size_t count = request.size - 3;
  uint32_t id = 0;
  Result result;
  switch (static_cast<Op>(request.bytes[2])) {
    case Op::Status:
      if (count != 0) return Result::Invalid;
      capture.status(output);
      length = 8;
      return Result::OK;
    case Op::Flash:
      if (count != 1 || args[0] > 1) return Result::Invalid;
      return capture.setFlash(args[0]);
    case Op::Photo:
      if (count != 0) return Result::Invalid;
      result = capture.photo(id);
      break;
    case Op::Start:
      if (count != 5) return Result::Invalid;
      result = capture.start(static_cast<Mode>(args[0]), Wire::get32(args + 1), id);
      break;
    case Op::Stop:
      if (count != 0) return Result::Invalid;
      result = capture.stop(id);
      break;
    case Op::List:
      if (count != 4) return Result::Invalid;
      if (capture.recording()) return Result::Busy;
      if (!capture.hasStorage()) return Result::Storage;
      return store.list(Wire::get32(args), output, length) ? Result::OK : Result::Storage;
    case Op::Read:
      if (count != 9) return Result::Invalid;
      if (capture.recording()) return Result::Busy;
      if (!capture.hasStorage()) return Result::Storage;
      length = store.read(Wire::get32(args), static_cast<Mode>(args[4]), Wire::get32(args + 5), output);
      return length ? Result::OK : Result::Missing;
    default:
      return Result::Invalid;
  }
  if (result == Result::OK) {
    Wire::put32(output, id);
    length = 4;
  }
  return result;
}
}

void setup() {
  Serial.begin(115200);
  capture.begin();
  BluetoothService::begin();
}

void loop() {
  const uint32_t currentConnection = BluetoothService::connection();
  if (currentConnection != connection) {
    capture.disconnected();
    connection = currentConnection;
  }

  BluetoothService::Request request;
  if (BluetoothService::receive(request) && request.connection == connection) {
    uint8_t output[Wire::Chunk];
    size_t length = 0;
    const auto result = dispatch(request, output, length);
    BluetoothService::reply(request, result, output, length);
  }
  capture.tick();
  delay(1);
}
