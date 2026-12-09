# Mabilis na pagbuo ng Field Atlas APK

Ang package na ito ay may manual-only GitHub Actions workflow. Tatakbo ito sa x86_64 runner, magpapatakbo ng `flutter analyze` at `flutter test`, saka gagawa ng release APK. Walang Manus build credit na gagamitin; maaaring may hiwalay na GitHub Actions quota.

## Mga hakbang

1. I-extract ang ZIP at ilagay ang laman nito sa root ng isang GitHub repository. Panatilihing magkatabi ang `.github/` at `field_atlas_flutter/`.
2. Sa GitHub, buksan ang **Actions** at piliin ang **Build Field Atlas Android APK**.
3. Pindutin ang **Run workflow**. Nagsisimula lang ang build kapag pinindot mo ito.
4. Kapag pumasa ang analyze, tests, at build, buksan ang natapos na run at i-download ang `field-atlas-v8.0.1-apk` artifact. Nasa loob nito ang `app-release.apk`.

Ang app package version ay `8.0.1+801`. Hindi binago ang v8.0 ESP32 firmware o Bluetooth protocol. Ang kasalukuyang release build ay gumagamit ng debug signing key, kaya puwede itong i-install para sa sideload testing pero hindi ito Play Store release signing. Walang commit, push, o publication na ginawa rito.
