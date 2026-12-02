#include "Camera.h"
#include "camera_pins.h"
#include <Arduino.h>

bool Camera::begin() {
  pinMode(FLASH_LED_GPIO, OUTPUT);
  light(false);
  if (!psramFound()) return false;
  camera_config_t config{};
  config.ledc_channel = LEDC_CHANNEL_0;
  config.ledc_timer = LEDC_TIMER_0;
  config.pin_d0 = Y2_GPIO_NUM;
  config.pin_d1 = Y3_GPIO_NUM;
  config.pin_d2 = Y4_GPIO_NUM;
  config.pin_d3 = Y5_GPIO_NUM;
  config.pin_d4 = Y6_GPIO_NUM;
  config.pin_d5 = Y7_GPIO_NUM;
  config.pin_d6 = Y8_GPIO_NUM;
  config.pin_d7 = Y9_GPIO_NUM;
  config.pin_xclk = XCLK_GPIO_NUM;
  config.pin_pclk = PCLK_GPIO_NUM;
  config.pin_vsync = VSYNC_GPIO_NUM;
  config.pin_href = HREF_GPIO_NUM;
  config.pin_sccb_sda = SIOD_GPIO_NUM;
  config.pin_sccb_scl = SIOC_GPIO_NUM;
  config.pin_pwdn = PWDN_GPIO_NUM;
  config.pin_reset = RESET_GPIO_NUM;
  config.xclk_freq_hz = 20000000;
  config.pixel_format = PIXFORMAT_JPEG;
  config.frame_size = FRAMESIZE_UXGA;
  config.jpeg_quality = 14;
  config.fb_count = 2;
  config.fb_location = CAMERA_FB_IN_PSRAM;
  config.grab_mode = CAMERA_GRAB_LATEST;
  return esp_camera_init(&config) == ESP_OK;
}

bool Camera::configure(bool video) {
  auto* sensor = esp_camera_sensor_get();
  auto size = video ? FRAMESIZE_QVGA : FRAMESIZE_UXGA;
  if (sensor->status.framesize == size) return true;
  if (sensor->set_framesize(sensor, size) != 0) return false;
  const unsigned width = video ? 320 : 1600;
  // Drain frames that were queued at the previous resolution.
  for (int i = 0; i < 8; ++i) {
    auto* frame = esp_camera_fb_get();
    if (!frame) return false;
    bool matched = frame->width == width && frame->format == PIXFORMAT_JPEG;
    release(frame);
    // The driver stamps dimensions from current sensor state. Drain both buffers.
    if (i >= 2 && matched) return true;
  }
  return false;
}

camera_fb_t* Camera::capture(bool flash, bool continuous) {
  if (flash && !continuous) {
    light(true);
    for (int i = 0; i < 4; ++i) {
      auto* frame = esp_camera_fb_get();
      if (frame) release(frame);
    }
  }
  auto* frame = esp_camera_fb_get();
  if (!continuous) light(false);
  if (frame && (frame->len < 2 || frame->buf[0] != 0xff || frame->buf[1] != 0xd8)) {
    release(frame);
    return nullptr;
  }
  return frame;
}

void Camera::release(camera_fb_t* frame) { esp_camera_fb_return(frame); }
void Camera::light(bool on) { digitalWrite(FLASH_LED_GPIO, on ? HIGH : LOW); }
