#pragma once
#include <esp_camera.h>

class Camera {
 public:
  bool begin();
  bool configure(bool video);
  camera_fb_t* capture(bool flash, bool continuous);
  void release(camera_fb_t* frame);
  void light(bool on);
};
