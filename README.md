# WearableCam

An AI Thinker ESP32-CAM with an iPhone remote. Bluetooth handles discovery, capture, flash, and file import. The camera saves to microSD so it can keep recording if the phone disconnects.

| Mode | Camera capture | iPhone import |
| --- | --- | --- |
| Photo | 1600 × 1200 JPEG | Original JPEG |
| Stop motion | One 1600 × 1200 JPEG immediately, then another every 1–3,600 seconds | H.264 MP4 at 12 fps |
| Video | 320 × 240, targeting 8 fps | Silent H.264 MP4 with recorded frame timing |

1. [Flash the ESP32-CAM](firmware/README.md).
2. [Install the iPhone app from Xcode](ios-app/README.md).
3. Open WearableCam, tap the camera in the discovery list, and choose a mode. Tap the flash control to arm the onboard LED. Tap **Stop recording** to finish a clip.
4. Open **Library** and import a capture from **On the camera**. Tap the imported item to preview it or use its share button to export it. Keep the app open and the camera nearby during Bluetooth import. Larger clips take longer.

The [Bluetooth protocol and clip format](PROTOCOL.md) are shared by both implementations. Firmware capture, storage, and GATT run in separate modules. The Swift package under `ios-app/CameraCore` contains the platform-independent commands, media catalog, downloads, and clip reader.
