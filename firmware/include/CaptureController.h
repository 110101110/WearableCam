#pragma once
#include "Camera.h"
#include "MediaStore.h"

class CaptureController {
 public:
  explicit CaptureController(MediaStore& store) : store(store) {}
  void begin();
  void tick();
  void disconnected();
  void status(uint8_t* output) const;
  Wire::Result setFlash(bool enabled);
  Wire::Result photo(uint32_t& id);
  Wire::Result start(Wire::Mode requested, uint32_t interval, uint32_t& id);
  Wire::Result stop(uint32_t& id);
  bool recording() const { return mode != Wire::Mode::Idle; }
  bool hasStorage() const { return storageReady; }

 private:
  Wire::Result ready() const;
  Wire::Result appendFrame(uint32_t elapsed);
  void fail(Wire::Result result);

  MediaStore& store;
  Camera camera;
  Wire::Mode mode = Wire::Mode::Idle;
  Wire::Result lastError = Wire::Result::OK;
  bool cameraReady = false;
  bool storageReady = false;
  bool flash = false;
  uint32_t assetId = 0;
  uint32_t frames = 0;
  uint32_t started = 0;
  uint32_t due = 0;
  uint32_t period = 0;
};
