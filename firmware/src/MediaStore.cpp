#include "MediaStore.h"
#include <SD_MMC.h>
#include <cstdio>
#include <cstring>

namespace {
constexpr char Directory[] = "/photos";
constexpr size_t PageSize = 12;
constexpr uint32_t MaxAssetBytes = 256 * 1024 * 1024;
constexpr size_t MaxFrameBytes = 1024 * 1024;
constexpr size_t FrameHeaderBytes = 8;

const char* suffix(Wire::Mode mode) {
  switch (mode) {
    case Wire::Mode::Photo: return ".jpg";
    case Wire::Mode::StopMotion: return ".stop";
    case Wire::Mode::Video: return ".video";
    default: return nullptr;
  }
}

struct Entry {
  uint32_t id;
  Wire::Mode mode;
  uint32_t size;
};

Entry entryFor(File& file) {
  const char* path = file.name();
  const char* slash = strrchr(path, '/');
  const char* name = slash ? slash + 1 : path;
  if (file.isDirectory() || strncmp(name, "IMG_", 4) != 0) return {};
  const char* digits = name + 4;
  if (*digits < '0' || *digits > '9') return {};
  char* end;
  auto id = strtoul(digits, &end, 10);
  if (id == 0 || id >= UINT32_MAX) return {};
  for (auto mode : {Wire::Mode::Photo, Wire::Mode::StopMotion, Wire::Mode::Video}) {
    const char* extension = suffix(mode);
    if (strcmp(end, extension) == 0) return {uint32_t(id), mode, uint32_t(file.size())};
    const size_t length = strlen(extension);
    if (strncmp(end, extension, length) == 0 && strcmp(end + length, ".part") == 0)
      return {uint32_t(id), Wire::Mode::Idle, 0};
  }
  return {};
}
}

bool MediaStore::begin() {
  // 4-bit SD uses GPIO4, which is also the onboard LED.
  if (!SD_MMC.begin("/sdcard", true) || SD_MMC.cardType() == CARD_NONE) return false;
  if (!SD_MMC.exists(Directory) && !SD_MMC.mkdir(Directory)) return false;
  File directory = SD_MMC.open(Directory);
  if (!directory || !directory.isDirectory()) return false;
  for (File file = directory.openNextFile(); file; file = directory.openNextFile()) {
    uint32_t id = entryFor(file).id;
    if (id >= nextId) nextId = id + 1;
  }
  return true;
}

bool MediaStore::beginAsset(Wire::Mode mode) {
  if (nextId == UINT32_MAX) return false;
  reader.close();
  snprintf(finalPath, sizeof(finalPath), "%s/IMG_%06lu%s",
           Directory, static_cast<unsigned long>(nextId++), suffix(mode));
  snprintf(tempPath, sizeof(tempPath), "%s.part", finalPath);
  asset = SD_MMC.open(tempPath, FILE_WRITE);
  if (!asset) return false;
  assetMode = mode;
  return true;
}

bool MediaStore::append(const uint8_t* data, size_t size, uint32_t elapsed) {
  if (!asset || size == 0 || size > MaxFrameBytes ||
      asset.position() + size + FrameHeaderBytes > MaxAssetBytes) return false;
  if (assetMode != Wire::Mode::Photo) {
    uint8_t header[FrameHeaderBytes];
    Wire::put32(header, elapsed);
    Wire::put32(header + 4, size);
    if (asset.write(header, sizeof(header)) != sizeof(header)) return false;
  }
  return asset.write(data, size) == size;
}

bool MediaStore::finish() {
  if (!asset) return false;
  if (asset.getWriteError()) {
    abort();
    return false;
  }
  const size_t length = asset.position();
  asset.flush();
  asset.close();
  File check = SD_MMC.open(tempPath);
  const bool complete = check && check.size() == length;
  check.close();
  return complete && SD_MMC.rename(tempPath, finalPath);
}

bool MediaStore::nearLimit() {
  // Leave enough space for the next maximum-sized frame.
  return asset && asset.position() + MaxFrameBytes + FrameHeaderBytes > MaxAssetBytes;
}

void MediaStore::abort() { asset.close(); }

bool MediaStore::list(uint32_t before, uint8_t* output, size_t& length) {
  File directory = SD_MMC.open(Directory);
  if (!directory || !directory.isDirectory()) return false;
  Entry page[PageSize]{};
  size_t count = 0;
  for (File file = directory.openNextFile(); file; file = directory.openNextFile()) {
    const Entry candidate = entryFor(file);
    if (candidate.mode == Wire::Mode::Idle || candidate.size == 0 ||
        (before && candidate.id >= before)) continue;
    size_t index = 0;
    while (index < count && page[index].id > candidate.id) ++index;
    if (index == PageSize || (index < count && page[index].id == candidate.id)) continue;
    if (count < PageSize) ++count;
    for (size_t j = count - 1; j > index; --j) page[j] = page[j - 1];
    page[index] = candidate;
  }
  for (size_t i = 0; i < count; ++i) {
    Wire::put32(output, page[i].id);
    output[4] = static_cast<uint8_t>(page[i].mode);
    Wire::put32(output + 5, page[i].size);
    output += 9;
  }
  length = count * 9;
  return true;
}

size_t MediaStore::read(uint32_t id, Wire::Mode mode, uint32_t offset, uint8_t* output) {
  if (!suffix(mode)) return 0;
  if (!reader || readerId != id || readerMode != mode) {
    reader.close();
    char path[48];
    snprintf(path, sizeof(path), "%s/IMG_%06lu%s", Directory, static_cast<unsigned long>(id), suffix(mode));
    reader = SD_MMC.open(path);
    readerId = id;
    readerMode = mode;
  }
  if (!reader || offset >= reader.size() || (reader.position() != offset && !reader.seek(offset))) return 0;
  const size_t expected = min(Wire::Chunk, reader.size() - offset);
  const size_t received = reader.read(output, expected);
  if (received == expected && offset + received == reader.size()) reader.close();
  return received == expected ? received : 0;
}
