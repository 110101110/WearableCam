#pragma once
#include "Protocol.h"
#include <FS.h>

class MediaStore {
 public:
  bool begin();
  uint32_t next() const { return nextId; }
  bool beginAsset(Wire::Mode mode);
  bool append(const uint8_t* data, size_t size, uint32_t elapsed);
  bool finish();
  bool nearLimit();
  void abort();
  bool list(uint32_t before, uint8_t* output, size_t& length);
  size_t read(uint32_t id, Wire::Mode mode, uint32_t offset, uint8_t* output);

 private:
  File asset;
  File reader;
  uint32_t readerId = 0;
  Wire::Mode readerMode = Wire::Mode::Idle;
  uint32_t nextId = 1;
  Wire::Mode assetMode = Wire::Mode::Idle;
  char finalPath[48]{};
  char tempPath[56]{};
};
