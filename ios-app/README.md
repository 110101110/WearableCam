# iPhone app

Open `WearableCam/WearableCam.xcodeproj` in Xcode. The project includes the local `CameraCore` package and has no external package dependencies.

1. Connect an iPhone running iOS 17.5 or later, trust the Mac, and enable Developer Mode if prompted.
2. Select the **WearableCam** target and choose your Apple development team under **Signing & Capabilities**. If Xcode reports a bundle ID conflict, set a unique bundle identifier.
3. Select the iPhone as the run destination and press **Run**. Allow Bluetooth access when the app prompts.
4. Tap the ESP32-CAM in the discovery list. Check photo capture, a short stop-motion sequence, and a short video. Stop each clip before importing it in **Library**. Confirm that the imported JPEG and both MP4s preview and share.

The app keeps imported files in its local library. The share sheet can send them to other apps or save them outside WearableCam.

## Code layout

- `CameraCore` uses Swift and Foundation. It owns the protocol, capture commands, catalog pagination, downloads, and clip frame parsing. A future Android app can reuse the package through an Android Swift build and bridge, with its own implementation of `CameraTransport`. A native Kotlin implementation can use the same [wire protocol](../PROTOCOL.md).
- `BluetoothManager` implements that transport with CoreBluetooth. `CameraModel` coordinates capture and imports. The SwiftUI views handle presentation.
- `MediaPipeline` validates JPEGs and encodes clips with AVFoundation. It accepts a `FrameProcessor` for pre-export transforms. `MediaExporter` is the interface for replacing the encoder, and `ImportLibrary` manages completed JPG and MP4 files. The exported standard formats can also serve as input to a later editing module.

Run the portable core tests from the repository root:

```sh
swift test --package-path ios-app/CameraCore
```
