#pragma once
#include <stddef.h>
#include <stdint.h>

namespace Wire {
constexpr char Service[] = "35045262-27AE-4696-8847-FD5988704DDE";
constexpr char Command[] = "35045262-27AE-4696-8847-FD5988704DE5";
constexpr char Reply[] = "35045262-27AE-4696-8847-FD5988704DE6";
constexpr char Payload[] = "35045262-27AE-4696-8847-FD5988704DE7";
constexpr uint8_t Version = 1;
constexpr size_t Chunk = 512;

enum class Op : uint8_t { Status = 1, Flash, Photo, Start, Stop, List, Read };
enum class Result : uint8_t { OK, Invalid, Busy, Camera, Storage, Missing };
enum class Mode : uint8_t { Idle, Photo, StopMotion, Video };

inline uint32_t get32(const uint8_t* bytes) {
  return uint32_t(bytes[0]) | uint32_t(bytes[1]) << 8 |
         uint32_t(bytes[2]) << 16 | uint32_t(bytes[3]) << 24;
}
inline void put32(uint8_t* bytes, uint32_t value) {
  for (int i = 0; i < 4; ++i) bytes[i] = value >> (8 * i);
}
}
