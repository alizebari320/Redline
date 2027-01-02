# Android

Alpha Go runs on Android phones and tablets from the same project as the Linux version. In Automatic mode, using a gamepad hides the touch controls. Touch the screen to bring them back.

## Install

You need Android 7.0 or later, a 64-bit ARM processor and OpenGL ES 3.0.

1. **Do you already have an older version on the phone?** Read [Moving from an older version](#moving-from-an-older-version) first.
2. Download the APK from the [Downloads section](README.md#downloads).
3. Open the file. Android asks once whether your browser or file manager may install apps. Allow it, then tap **Install**.
4. Start **Alpha Go**. The first start prepares the graphics and takes longer than later ones.

To check the file, compare it with the `SHA256SUMS` beside the download. The release notes also give the SHA-256 of the signing certificate; `apksigner verify --print-certs FILE.apk` must show the same one.

### Moving from an older version

**From 3.0.0:** install the new version over it. Do not remove 3.0.0 first. Your progress stays.

**From 2.3.0 or older:** since 3.0.0 the game is signed with a **new key**. It has the same app ID as before (`io.redline.midnightrush`), and Android only replaces an app with one signed by the same key. If 2.3.0 or an older version is installed, Android refuses the new APK with a message such as "App not installed".

To play the new version on that phone, the old app has to be removed first. **Removing it deletes its progress, settings, replays and ghosts. They cannot be brought back.** The game has no option to export progress, and Android does not let other apps read its folder. Android's own cloud backup cannot carry it over either, because the key differs. So:

- If your old progress matters to you, keep the old app and do not remove it.
- Replays and ghosts are lost too. Pictures you saved to the phone's gallery are separate files and stay.
- If you do not need the old progress, remove the old app, then install the new version.

The preview **Alpha Go Badini 2.1** is a separate app (`io.redline.midnightrush.badini210`) and can stay beside it.

## Performance test

We have no phone to measure on, so this test shows how the game really runs on yours. It takes about a minute and a half.

1. Close other apps. Leave the phone off the charger and let it cool if it is warm.
2. In the game, open **Settings > Display** and choose **Performance test**.
3. Put the phone down and wait. The car drives itself: old city from behind, old city from the driver's seat, then the bazaar. Nothing you do there counts for your progress. Pausing or leaving the drive stops the test without a report.
4. At the end you see two numbers for each part: the average frames per second, and the time in milliseconds that 99 of 100 pictures stayed under.

**To share it:** a short version of the report is already copied. Paste it into a message. The full version is a file called `alpha-go-performance.json`. Where the phone allows it, it is in the **Downloads** folder; a copy is always kept inside the app.

The report holds the phone model, Android version, processor and graphics chip, memory, screen size, the game's settings, battery level, heat and the measured times. It has no name, account or location. The game does not send it anywhere.

The goal for a mid-range phone on Low or Automatic is a steady 30 frames per second, with 95 of 100 pictures within 36 ms and 99 of 100 within 50 ms. That is a goal, not a result.

## Touch controls

- Use **کوردی (بادینی)** on the main menu to switch languages. Select **Badinan Coast** for the new bazaar and coast road.
- The round gauge shows speed, gear and engine revs, with the red zone of each car. Assisted steering softens short taps at speed. Lower graphics presets load less distant scenery.

- Hold **Nitro** with one finger to accelerate and boost. Nitro is unlimited. Release it to stop boosting.
- **Cockpit view** is in every car. Change how high you sit under **Settings > Camera and HUD > Seat height** if the dashboard hides too much road.
- Tap the **wrench** to repair the car immediately, even while moving. It replaces the old Map button and keeps its position and size. Repair leaves your fuel and speed alone.
- Tap the round **minimap** to open the map. Pinch to zoom in, then drag to pan. Tap **X** in the upper right to close it. The pause menu also has a Map entry.
- In the Garage, swipe through the 18 cars and tap a picture once to equip and save that car. Swiping only scrolls. To preview a car first, tap its picture in the Dealership. All cars, parts and services are free.

Speed on a physical phone has not been measured. Automatic mode reduces graphics detail to target a stable frame rate; actual performance depends on the device.

## Build

```bash
sudo apt install apksigner zipalign aapt adb default-jdk   # Debian and Ubuntu; elsewhere set ANDROID_HOME
python3 scripts/release-key.py status                                 # is the key there, and is it the right one?
python3 scripts/release-key.py run -- python3 scripts/build-android.py
```

The release key lives outside the project and is never printed. `scripts/release-certificate.json` names its public certificate; a build with any other key stops. `scripts/release-key.py` explains where the key is kept and how to back it up. The variables `REDLINE_KEYSTORE`, `REDLINE_KEYSTORE_USER` and `REDLINE_KEYSTORE_PASSWORD` work as before.

`--test-key` signs with a throwaway key, and the name of the APK then starts with `test-key-`. A test build cannot update a release install. Use an emulator or a separate application ID for testing to protect the existing save. The version code comes from `config/version` in `project.godot`, so raise that for every release.

**Keep the signing key.** Without it nobody can publish an update that installs over the old version. Never commit it; `.gitignore` excludes keystores and the build refuses one inside the project.

## Check

`python3 scripts/check-android.py APK FOLDER` plays a `--test-key --verbose-log --abi x86_64` build on a running emulator by touch alone. On GitHub, the label `android` on a pull request does the same.

`godot --path . -- --touch` shows the phone version on a desktop.
