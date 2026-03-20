
#include <WiFi.h>
#include <HTTPClient.h>
#include "esp_camera.h"
#include "FS.h"
#include "SD_MMC.h"
#include "time.h"
#include "../include/camera_pins.h"

const char *ntpServer = "pool.ntp.org";

// Timezone Configuration for UTC+8 (Singapore/Perth/Beijing)
// 8 hours * 3600 seconds = 28800
const long gmtOffset_sec = 28800;
const int daylightOffset_sec = 0; // Usually 0 for +8 zones

static unsigned long lastShotMs = 0;
static uint32_t nextId = 1;
//hardcode for now
bool isFlashEnabled = false;

/* to synchronise time, will need to connect to wifi first, better to refactor it to two separate functions, one for wifi connection
, the other for time synchronisation*/
// void syncTime()
// {
//   Serial.print("Connecting WiFi for time sync...");
//   WiFi.begin(ssid, password);

//   unsigned long startAttempt = millis();
//   while (WiFi.status() != WL_CONNECTED && millis() - startAttempt < 10000)
//   {
//     delay(500);
//     Serial.print(".");
//   }

//   if (WiFi.status() == WL_CONNECTED)
//   {
//     Serial.println("\nWiFi Connected. Syncing Time...");
//     configTime(gmtOffset_sec, daylightOffset_sec, ntpServer);

//     // Wait for NTP sync (up to 10 seconds)
//     struct tm timeinfo;
//     int retry = 0;
//     while (!getLocalTime(&timeinfo) && retry < 10)
//     {
//       Serial.println("Waiting for NTP time...");
//       delay(1000);
//       retry++;
//     }

//     if (retry < 10)
//     {
//       Serial.printf("Time synced: %02d:%02d:%02d\n", timeinfo.tm_hour, timeinfo.tm_min, timeinfo.tm_sec);
//     }

//     WiFi.disconnect(true);
//     WiFi.mode(WIFI_OFF);
//   }
//   else
//   {
//     Serial.println("\nWiFi failed. Using internal clock (will reset on reboot).");
//   }
// }

void flashOnce(unsigned ms)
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

  config.xclk_freq_hz = 20000000;
  config.pixel_format = PIXFORMAT_JPEG;
  config.frame_size = FRAMESIZE_UXGA; // 1600x1200
  config.jpeg_quality = 10;
  config.fb_count = 2;

  esp_err_t err = esp_camera_init(&config);
  return (err == ESP_OK);
}

bool initSD()
{
  Serial.println("Starting SD_MMC initialization...");
  Serial.flush();
  delay(100);

  if (!SD_MMC.begin("/sdcard", false))
  {
    Serial.println("ERROR: SD_MMC.begin() failed in 1-bit mode");
    Serial.flush();
    return false;
  }

  Serial.println("SD_MMC initialized successfully");
  uint64_t cardSize = SD_MMC.cardSize();
  Serial.printf("Card size: %llu bytes\n", cardSize);
  Serial.flush();

  if (!SD_MMC.exists("/photos"))
  {
    Serial.println("Creating /photos directory...");
    if (!SD_MMC.mkdir("/photos"))
    {
      Serial.println("ERROR: Failed to create /photos");
      return false;
    }
  }

  Serial.println("SD card ready!");
  return true;
}

uint32_t findNextId()
{
  uint32_t maxId = 0;
  File root = SD_MMC.open("/photos");
  if (!root)
    return 1;
  File f = root.openNextFile();
  while (f)
  {
    String name = f.name();
    if (name.indexOf("IMG_") >= 0)
    {
      int startIdx = name.indexOf("IMG_") + 4;
      uint32_t n = name.substring(startIdx, startIdx + 6).toInt();
      if (n > maxId)
        maxId = n;
    }
    f = root.openNextFile();
  }
  return maxId + 1;
}

void captureSave()
{
  sensor_t *s = esp_camera_sensor_get();

  if (isFlashEnabled)
  {
    digitalWrite(FLASH_LED_GPIO, HIGH);
    for (int i = 0; i < 4; i++)
    {
      camera_fb_t *dummy_fb = esp_camera_fb_get();
      if (dummy_fb)
      {
        esp_camera_fb_return(dummy_fb);
      }
      delay(100);
    }
  }

  // Final capture
  camera_fb_t *fb = esp_camera_fb_get();

  // Turn flash off
  digitalWrite(FLASH_LED_GPIO, LOW);

  if (!fb)
  {
    Serial.println("Capture Failed");
    return;
  }

  char path[64];
  snprintf(path, sizeof(path), "/photos/IMG_%06u.jpg", nextId);

  File file = SD_MMC.open(path, FILE_WRITE);
  if (file)
  {
    file.write(fb->buf, fb->len);
    file.close();
    Serial.printf("Saved: %s\n", path);
    nextId++;
  }

  // Reset sensor to auto if you want the next cycle to re-calculate
  // s->set_exposure_ctrl(s, 1);
  // s->set_gain_ctrl(s, 1);

  esp_camera_fb_return(fb);
}

void setup()
{
  Serial.begin(115200);
  pinMode(FLASH_LED_GPIO, OUTPUT);
  digitalWrite(FLASH_LED_GPIO, LOW);

  // Sync time first so SD files have correct metadata
  // syncTime();

  if (initCamera() && initSD())
  {
    nextId = findNextId();
    // Success signal
    flashOnce(50);
    delay(100);
    flashOnce(50);
  }
  else
  {
    while (1)
      ;
  }
}

void loop()
{
  unsigned long now = millis();
  if (now - lastShotMs >= 1500UL)
  {
    lastShotMs = now;
    captureSave();
  }
}

