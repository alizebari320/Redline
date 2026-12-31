## REDLINE: Midnight Rush 2.0.1

The finished Garage and driving update, packaged for **Linux x86-64 and Android ARM64**. This release includes the public 18-car lineup.

### What's new

- Tap or click a Garage picture to equip and save immediately. Swipe or drag to browse without changing the equipped car.
- All 18 cars are unlocked on new and existing profiles. Upgrades, styling, services and property claims are free.
- Unlimited nitro. Press **G** or tap the wrench for instant repairs, including online, without resetting your car's position or speed.
- Click or tap the minimap to open the map; use the **X** to close it. Keyboard **M** and gamepad **View** still work.
- Career retains XP, reputation, medals and compatible saves. Existing achievements remain earned.
- Engine previews, live audio sliders, adjustable touch controls, tilt steering and mobile graphics settings are included.

### Downloads

- **Linux:** use the AppImage for a standalone file, the portable `.tar.gz`, the Fedora `.rpm`, or the Debian/Ubuntu `.deb`. Needs x86-64, glibc 2.34 or newer, and Vulkan or OpenGL 3.3. Make the AppImage executable; add `--appimage-extract-and-run` if FUSE is unavailable.
- **Android:** install `redline-midnight-rush-2.0.1-android-arm64.apk`. Needs Android 7 or newer, ARM64 and OpenGL ES 3.0. The app ID and signing certificate match the published 1.10.0 APK. **Install over the existing release; do not uninstall first if you want to keep its saves.** Private previews remain separate apps.
- **Dedicated server:** `redline-server-2.0.1-linux-x86_64.tar.gz`. Use matching 2.0.1 game and server builds.
- **Verify:** download `SHA256SUMS` alongside your packages and run `sha256sum --ignore-missing -c SHA256SUMS`.

### Verification

4,742 automated checks passed across 47 suites. All five Linux packages passed checksum, launch, install/update/removal, save-retention and server checks. The Android APK passed signature, alignment, version, architecture and public-resource checks; its signer matches 1.10.0. Physical Android performance and an in-place device upgrade have not been tested.

This is a new patch release so the existing v2.0.0 tag and earlier builds remain unchanged.

[Controls](https://github.com/alizebari320/Redline/blob/v2.0.1/CONTROLS.md) · [Linux installation](https://github.com/alizebari320/Redline/blob/v2.0.1/INSTALL.md) · [Android](https://github.com/alizebari320/Redline/blob/v2.0.1/ANDROID.md) · [Server](https://github.com/alizebari320/Redline/blob/v2.0.1/SERVER.md) · [Changelog](https://github.com/alizebari320/Redline/blob/v2.0.1/CHANGELOG.md)
