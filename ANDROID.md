# Android

REDLINE runs on Android phones and tablets from the same project as the Linux version. In Automatic mode, using a gamepad hides the touch controls. Touch the screen to bring them back.

## Install

Download the **[2.2.0 APK for ARM64](https://raw.githubusercontent.com/alizebari320/alpha-go/9102a38121cf2311dba9929c8a3d07eeebbd5cc9/dist/redline-midnight-rush-2.2.0-android-arm64.apk)**. Its package ID is `io.redline.midnightrush`, the same as the original app.

1. Needs Android 7.0 or later, a 64-bit ARM processor and OpenGL ES 3.0.
2. Copy `redline-midnight-rush-2.2.0-android-arm64.apk` to the phone, or download it there, and open it.
3. Android asks once whether your browser or file manager may install apps. Allow it, then install.

To check the file, compare it with [SHA256SUMS](https://raw.githubusercontent.com/alizebari320/alpha-go/9102a38121cf2311dba9929c8a3d07eeebbd5cc9/dist/SHA256SUMS). `apksigner verify --print-certs` must show the certificate `5366e4a52190865ca584c5b1cbba61f747c91197397f15ad39e308d9c39b588d` (SHA-256).

### Moving from 2.0.1

Version 2.2.0 is signed with a **new key**, because the original one was not available. Android reports a conflict when you install it over 2.0.1 or an older version. To install 2.2.0 you have to remove the old app first, and **that deletes its saved progress**. The game cannot copy it out. Keep the old app if that progress matters to you.

This happens once. Later versions are signed with the new key, install over 2.2.0 and keep your saves.

**Alpha Go Badini 2.1** is a separate preview app (`io.redline.midnightrush.badini210`). 2.2.0 does not replace it: both can stay installed, each with its own saves. Remove the preview yourself when you no longer need it.

## Touch controls

- Use **کوردی (بادینی)** on the main menu to switch languages. Select **Badinan Coast** for the new bazaar and coast road.
- The round gauge shows speed, gear and engine revs, with the red zone of each car. Assisted steering softens short taps at speed. Lower graphics presets load less distant scenery.

- Hold **Nitro** with one finger to accelerate and boost. Nitro is unlimited. Release it to stop boosting.
- Tap the **wrench** to repair the car immediately, even while moving. It replaces the old Map button and keeps its position and size. Repair leaves your fuel and speed alone.
- Tap the round **minimap** to open the map. Pinch to zoom in, then drag to pan. Tap **X** in the upper right to close it. The pause menu also has a Map entry.
- In the Garage, swipe through the 18 cars and tap a picture once to equip and save that car. Swiping only scrolls. To preview a car first, tap its picture in the Dealership. All cars, parts and services are free.

Speed on a physical phone has not been measured for 2.2.0. In Automatic mode the game lowers details first, then holds a steady 30 frames per second.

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
