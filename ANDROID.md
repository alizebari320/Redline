# Android

REDLINE runs on Android phones and tablets from the same project as the Linux version. The game notices the platform and shows touch controls; a connected gamepad hides them.

## Install

1. Needs Android 7.0 or later, a 64-bit ARM processor and OpenGL ES 3.0.
2. Copy `redline-midnight-rush-<version>-android-arm64.apk` to the phone, or download it there, and open it.
3. Android asks once whether your browser or file manager may install apps. Allow it, then install.

An update keeps the saved game as long as it is signed with the same key. Removing the app deletes the saved game.

## Build

```bash
sudo apt install apksigner zipalign aapt adb default-jdk   # Debian and Ubuntu; elsewhere set ANDROID_HOME
export REDLINE_KEYSTORE=/path/outside/the/project/redline-release.p12
export REDLINE_KEYSTORE_PASSWORD=...
python3 scripts/build-android.py
```

`--test-key` signs with a throwaway key instead. The version code comes from `config/version` in `project.godot`, so raise that for every release.

**Keep the signing key.** Without it nobody can publish an update that installs over the old version. Never commit it; `.gitignore` excludes keystores and the build refuses one inside the project.

## Check

`python3 scripts/check-android.py APK FOLDER` plays a `--test-key --verbose-log --abi x86_64` build on a running emulator by touch alone. On GitHub, the label `android` on a pull request does the same.

`godot --path . -- --touch` shows the phone version on a desktop.
