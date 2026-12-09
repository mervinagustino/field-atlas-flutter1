# Field Atlas Android companion (v8.0)

This standalone Flutter Android app connects directly to an original ESP32-WROOM-32 over Classic Bluetooth SPP. The phone owns dashboard rendering, recent signal history, locally saved manual survey sessions, CSV export and display preferences. The ESP32 retains sensor acquisition, baseline tracking, receiver scanning and experimental signature matching.

## Build and pair

Install Flutter 3.41 or newer and the Android SDK required by the generated Gradle project. Run `flutter pub get`, `flutter analyze`, `flutter test` and `flutter build apk --release`. Pair the scanner in Android Bluetooth settings first. Then grant Bluetooth permissions, load paired devices and select `FieldAtlas-v8`. The plugin uses Android Classic Bluetooth; iOS is not supported.

## v8.0 transport

The ESP32 sends newline-delimited JSON every 200 ms while an SPP client is connected. Protocol version is `1`; telemetry includes sequence, sensor, receiver/magnetic readings, signal and anomaly values, profile/color, target state and similarity. `null` means a measurement is unavailable. Supported command lines are `PING`, `SET_GAIN=<0.25..8.00>` and `SET_THRESHOLD=<1..3000>`. The firmware validates values again and persists changed settings.

The v8.0 companion does not start the ESP32 HTTP server or Wi-Fi access point. Use the separate v7.9 firmware if router provisioning or its Wi-Fi web dashboard is needed.

## Reading the visualizers

The 2D heatmap and 3D-style surface show manually placed relative-response samples. They do not model buried-object geometry, range, depth or probability. Color and profile match are experimental, not verified metal identification. RM3100 and MMC5983MA are alternative selected sensors, not simultaneous spatial probes. Physical pairing and sensor operation have not been validated in this environment.
