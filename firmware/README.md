# ESP32-CAM firmware

The PlatformIO `esp32cam` environment targets the AI Thinker ESP32-CAM with an OV2640 and PSRAM. Insert a FAT32 microSD card before boot. The card mounts in 1-bit mode so GPIO4 remains available to drive the flash LED.

## Build and flash

From this directory with PlatformIO installed:

```sh
pio run
pio device list
pio run -t upload --upload-port /dev/cu.YOUR_SERIAL_ADAPTER
pio device monitor --port /dev/cu.YOUR_SERIAL_ADAPTER -b 115200
```

With a USB-to-serial adapter, use 3.3 V serial logic, connect TX to U0R and RX to U0T, and share ground with the board. Power the board from a stable 5 V source on its 5 V pin. To enter the bootloader, connect GPIO0 to GND and reset or power-cycle before uploading. After uploading, remove that connection and reset again. A USB programmer base may handle boot mode automatically. On normal boot the serial monitor reports whether the camera and SD card initialized.

## Capture and storage

- Photos and sequences use the full sensor resolution. Video uses QVGA and targets one frame per 125 ms. Capture and SD write speed determine the actual cadence.
- Flash illuminates each still capture and acts as a continuous light when enabled during video. It switches off on stop or Bluetooth disconnect. An active clip continues after disconnect and can be stopped after reconnecting.
- Finished captures live in `/photos` on the card. Existing `IMG_000001.jpg`-style files remain visible to the app. Clip files hold timestamped JPEG frames. Import turns them into MP4 on the phone.
- A clip finalizes automatically near 256 MiB or after 24 hours. An unfinalized `.part` file can remain on the card after a power interruption or write failure. The camera assigns a fresh ID on subsequent captures.
- The firmware expects one nearby controller at a time. This prototype's BLE service does not authenticate controllers.

## Modules

`Camera` owns sensor configuration and LED control. `CaptureController` schedules frames and manages recording state. `MediaStore` owns naming, writes, pagination, and file reads. `BluetoothService` handles GATT and queues commands for the main loop, where capture and SD operations run serially.
