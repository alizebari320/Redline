# Android

REDLINE runs on Android phones and tablets from the same project as the Linux version. In Automatic mode, using a gamepad hides the touch controls. Touch the screen to bring them back.

## Install

Download the **[2.3.0 APK for ARM64](https://raw.githubusercontent.com/alizebari320/alpha-go/5f6de8261232392823add9b010cdfab1a51a9bfa/redline-midnight-rush-2.3.0-android-arm64.apk)**. Its package ID is `io.redline.midnightrush`, the same as the original app.

1. Needs Android 7.0 or later, a 64-bit ARM processor and OpenGL ES 3.0.
2. Copy `redline-midnight-rush-2.3.0-android-arm64.apk` to the phone, or download it there, and open it.
3. Android asks once whether your browser or file manager may install apps. Allow it, then install.

To check the file, compare it with [SHA256SUMS](https://raw.githubusercontent.com/alizebari320/alpha-go/5f6de8261232392823add9b010cdfab1a51a9bfa/SHA256SUMS). `apksigner verify --print-certs` must show the certificate `d5cb36774488b579b7b91707da54c0d3d42706e6c674fbfe4810a51750f5c6a9` (SHA-256).

### Moving from 2.2.0 or earlier

Version 2.3.0 was signed with a new key at the owner's request because the previous signing file was unavailable. Android will not install this APK over 2.2.0 or earlier versions with the same package ID and a different signing certificate.

Back up anything you can before uninstalling the old app. **Removing the old app deletes its local saved progress.** If that progress matters to you, keep the old app. Future versions signed with the exact 2.3.0 key can upgrade this version without uninstalling.

**Alpha Go Badini 2.1** is a separate preview app (`io.redline.midnightrush.badini210`), so it can remain installed beside 2.3.0.

## Touch controls

- Use **کوردی (بادینی)** on the main menu to switch languages. Select **Badinan Coast** for the new bazaar and coast road.
- The round gauge shows speed, gear and engine revs, with the red zone of each car. Assisted steering softens short taps at speed. Lower graphics presets load less distant scenery.

- Hold **Nitro** with one finger to accelerate and boost. Nitro is unlimited. Release it to stop boosting.
- Tap the **wrench** to repair the car immediately, even while moving. It replaces the old Map button and keeps its position and size. Repair leaves your fuel and speed alone.
- Tap the round **minimap** to open the map. Pinch to zoom in, then drag to pan. Tap **X** in the upper right to close it. The pause menu also has a Map entry.
- In the Garage, swipe through the 18 cars and tap a picture once to equip and save that car. Swiping only scrolls. To preview a car first, tap its picture in the Dealership. All cars, parts and services are free.

Speed on a physical phone has not been measured for 2.3.0. Automatic mode reduces graphics detail to target a stable frame rate; actual performance depends on the device.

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
