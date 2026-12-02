#include "CaptureController.h"
#include <Arduino.h>

using Wire::Mode;
using Wire::Result;

void CaptureController::begin() {
  storageReady = store.begin();
  cameraReady = camera.begin();
  Serial.printf("Camera: %s; SD: %s\n", cameraReady ? "ready" : "failed",
                storageReady ? "ready" : "failed");
}

void CaptureController::status(uint8_t* output) const {
  output[0] = Wire::Version;
  output[1] = (cameraReady ? 1 : 0) | (storageReady ? 2 : 0) | (flash ? 4 : 0);
  output[2] = static_cast<uint8_t>(mode);
  output[3] = static_cast<uint8_t>(lastError);
  Wire::put32(output + 4, frames);
}

Result CaptureController::ready() const {
  if (recording()) return Result::Busy;
  if (!cameraReady) return Result::Camera;
  if (!storageReady) return Result::Storage;
  return Result::OK;
}

Result CaptureController::setFlash(bool enabled) {
  flash = enabled;
  camera.light(flash && mode == Mode::Video);
  return Result::OK;
}

void CaptureController::disconnected() { setFlash(false); }

Result CaptureController::appendFrame(uint32_t elapsed) {
  auto* frame = camera.capture(flash, mode == Mode::Video);
  if (!frame) return Result::Camera;
  const bool saved = store.append(frame->buf, frame->len, elapsed);
  camera.release(frame);
  if (!saved) return Result::Storage;
  ++frames;
  return Result::OK;
}

Result CaptureController::photo(uint32_t& id) {
  const auto available = ready();
  if (available != Result::OK) return available;
  frames = 0;
  lastError = Result::OK;
  if (!camera.configure(false)) return Result::Camera;
  id = store.next();
  if (!store.beginAsset(Mode::Photo)) return Result::Storage;
  const auto result = appendFrame(0);
  if (result != Result::OK) {
    fail(result);
    return result;
  }
  return lastError = store.finish() ? Result::OK : Result::Storage;
}

Result CaptureController::start(Mode requested, uint32_t interval, uint32_t& id) {
  if ((requested != Mode::StopMotion && requested != Mode::Video) ||
      (requested == Mode::StopMotion && (interval < 1000 || interval > 3600000)) ||
      (requested == Mode::Video && interval != 0)) return Result::Invalid;
  const auto available = ready();
  if (available != Result::OK) return available;
  if (!camera.configure(requested == Mode::Video)) return Result::Camera;
  assetId = store.next();
  if (!store.beginAsset(requested)) return Result::Storage;
  frames = 0;
  lastError = Result::OK;
  mode = requested;
  period = mode == Mode::Video ? 125 : interval;
  camera.light(flash && mode == Mode::Video);
  if (flash && mode == Mode::Video) delay(100);
  started = millis();
  const auto result = appendFrame(0);
  if (result != Result::OK) {
    fail(result);
    return result;
  }
  due = started + period;
  id = assetId;
  return Result::OK;
}

Result CaptureController::stop(uint32_t& id) {
  if (!recording()) return Result::Invalid;
  camera.light(false);
  mode = Mode::Idle;
  if (!store.finish()) return lastError = Result::Storage;
  id = assetId;
  return lastError = Result::OK;
}

void CaptureController::fail(Result result) {
  if (result == Result::Camera && recording() && frames > 0) {
    // All previously written frames are still complete.
    if (!store.finish()) result = Result::Storage;
  } else {
    store.abort();
  }
  camera.light(false);
  mode = Mode::Idle;
  lastError = result;
}

void CaptureController::tick() {
  if (!recording()) return;
  const uint32_t now = millis();
  if (int32_t(now - due) < 0) return;
  if (now - started >= 24UL * 60 * 60 * 1000 || store.nearLimit()) {
    uint32_t ignored;
    stop(ignored);
    return;
  }
  const auto result = appendFrame(now - started);
  if (result != Result::OK) {
    fail(result);
    return;
  }
  // Skip missed deadlines; never burst-capture frames to catch up.
  due += ((millis() - due) / period + 1) * period;
}
