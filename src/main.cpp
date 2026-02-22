#include <WiFi.h>
#include <HTTPClient.h>
#include "esp_camera.h"
#include "FS.h"
#include "SD_MMC.h"
#include "../include/camera_pins.h"

static unsigned long lastShotMs = 0;
static uint32_t nextId = 1;

void flashOnce(unsigned ms = 120)
{
  digitalWrite(FLASH_LED_GPIO, HIGH);
  delay(ms);
  digitalWrite(FLASH_LED_GPIO, LOW);
}

bool initCamera()
{
  camera_config_t config;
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

  config.pin_sscb_sda = SIOD_GPIO_NUM;
  config.pin_sscb_scl = SIOC_GPIO_NUM;

  config.pin_pwdn = PWDN_GPIO_NUM;
  config.pin_reset = RESET_GPIO_NUM;

  config.xclk_freq_hz = 10000000;
  config.pixel_format = PIXFORMAT_JPEG;

  config.frame_size = FRAMESIZE_VGA;
  config.jpeg_quality = 12;
  config.fb_count = 1;

  esp_err_t err = esp_camera_init(&config);
  if (err != ESP_OK)
  {
    Serial.printf("Camera init failed: 0x%x\n", err);
    return false;
  }
  Serial.println("Camera init OK");
  return true;
}

bool initSD()
{
  if (!SD_MMC.begin("/sdcard", true))
  { // true=1-bit
    Serial.println("SD_MMC.begin failed");
    return false;
  }
  if (SD_MMC.cardType() == CARD_NONE)
  {
    Serial.println("No SD card attached");
    return false;
  }

  uint64_t cardSizeMB = SD_MMC.cardSize() / (1024ULL * 1024ULL);
  Serial.printf("SD mounted OK. Size: %llu MB\n", cardSizeMB);

  if (!SD_MMC.exists("/photos"))
  {
    if (!SD_MMC.mkdir("/photos"))
    {
      Serial.println("mkdir /photos failed");
      return false;
    }
  }
  return true;
}

uint32_t findNextId()
{
  uint32_t maxId = 0;
  File root = SD_MMC.open("/photos");
  if (!root || !root.isDirectory())
    return 1;

  File f = root.openNextFile();
  while (f)
  {
    String name = f.name();
    f.close();

    int slash = name.lastIndexOf('/');
    if (slash >= 0)
      name = name.substring(slash + 1);

    if (name.startsWith("IMG_") && name.endsWith(".jpg"))
    {
      String numStr = name.substring(4, name.length() - 4);
      uint32_t n = (uint32_t)numStr.toInt();
      if (n > maxId)
        maxId = n;
    }
    f = root.openNextFile();
  }
  root.close();
  return maxId + 1;
}

void captureSave()
{
  camera_fb_t *fb = esp_camera_fb_get();
  if (!fb)
  {
    Serial.println("Capture failed: fb null");
    return;
  }

  char path[64];
  snprintf(path, sizeof(path), "/photos/IMG_%06lu.jpg", (unsigned long)nextId);
  String filename = String(path);

  File file = SD_MMC.open(filename, FILE_WRITE);
  if (!file)
  {
    Serial.printf("Open file failed: %s\n", filename.c_str());
    esp_camera_fb_return(fb);
    return;
  }

  size_t len = fb->len;
  size_t written = file.write(fb->buf, len);
  file.close();

  if (written != len)
  {
    Serial.printf("Write mismatch: %u/%u\n", (unsigned)written, (unsigned)len);
    esp_camera_fb_return(fb);
    return;
  }

  Serial.printf("Saved: %s (%u bytes)\n", filename.c_str(), (unsigned)len);
  nextId++;

  // if flash is on, then flash once
  // flashOnce(120);

  esp_camera_fb_return(fb);
}

void setup()
{
  Serial.begin(115200);
  delay(500);

  pinMode(FLASH_LED_GPIO, OUTPUT);
  digitalWrite(FLASH_LED_GPIO, LOW); // 默认不闪

  if (!initCamera())
  {
    Serial.println("Camera init failed. Check board/partition/power.");
    while (true)
      delay(1000);
  }

  if (!initSD())
  {
    Serial.println("SD init failed. Check FAT32 card / power / card compatibility.");
    while (true)
      delay(1000);
  }

  nextId = findNextId();
  Serial.printf("Next file ID: %lu\n", (unsigned long)nextId);

  lastShotMs = millis();
}

void loop()
{
  unsigned long now = millis();
  if (now - lastShotMs >= 5000UL)
  {
    lastShotMs = now;
    captureSave();
  }
  delay(2);
}
