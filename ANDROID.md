# Android

REDLINE runs on Android phones and tablets from the same project as the Linux version. In Automatic mode, using a gamepad hides the touch controls. Touch the screen to bring them back.

## Install

Download the **[2.1.0 ARM64 preview APK](https://raw.githubusercontent.com/alizebari320/alpha-go/e6c14e0c6f4d1a569cb71a622b8078d0222db568/dist/alpha-go-badini-2.1.0-android-arm64.apk)**. This test-signed build installs as **Alpha Go Badini 2.1** with separate saves. Keep the original app installed to retain its progress.

The Android package ID is `io.redline.midnightrush.badini210`. This APK is hosted on the GitHub downloads branch. Its SHA-256 is `c298444cfe71b3da610d3ad5bda507ff7148680e6a3708699a68b5058272c65d`.

1. Needs Android 7.0 or later, a 64-bit ARM processor and OpenGL ES 3.0.
2. Copy `alpha-go-badini-2.1.0-android-arm64.apk` to the phone, or download it there, and open it.
3. Android asks once whether your browser or file manager may install apps. Allow it, then install.

An update keeps the saved game as long as it is signed with the same key. Removing the app deletes the saved game.

## Touch controls in 2.1.0

- Use **کوردی (بادینی)** on the main menu to switch languages. Select **Badinan Coast** for the new bazaar and coast road.
- The circular gauge shows speed, gear and engine revs. Assisted steering softens short taps at speed. Lower graphics presets load less distant scenery.

- Hold **Nitro** with one finger to accelerate and boost. Nitro is unlimited. Release it to stop boosting.
- Tap the **wrench** to repair the car immediately, even while moving. It replaces the old Map button and keeps its position and size. Repair leaves your fuel and speed alone.
- Tap the round **minimap** to open the map. Pinch to zoom in, then drag to pan. Tap **X** in the upper right to close it. The pause menu also has a Map entry.
- In the Garage, swipe through the 18 cars and tap a picture once to equip and save that car. Swiping only scrolls. To preview a car first, tap its picture in the Dealership. All cars, parts and services are free.

These controls are included in the 2.1.0 download. Physical-device performance remains unverified.

## Build

```bash
sudo apt install apksigner zipalign aapt adb default-jdk   # Debian and Ubuntu; elsewhere set ANDROID_HOME
export REDLINE_KEYSTORE=/path/outside/the/project/redline-release.p12
export REDLINE_KEYSTORE_PASSWORD=...
python3 scripts/build-android.py
```

`--test-key` signs with a throwaway key. A test build cannot update a release install. Use an emulator or a separate application ID for testing to protect the existing save. The version code comes from `config/version` in `project.godot`, so raise that for every release.

**Keep the signing key.** Without it nobody can publish an update that installs over the old version. Never commit it; `.gitignore` excludes keystores and the build refuses one inside the project.

## Check

`python3 scripts/check-android.py APK FOLDER` plays a `--test-key --verbose-log --abi x86_64` build on a running emulator by touch alone. On GitHub, the label `android` on a pull request does the same.

`godot --path . -- --touch` shows the phone version on a desktop.
