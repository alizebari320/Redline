Test build on the way to 2.0. It passed the automatic tests, but nobody has played it on a real graphics card yet.

### Android

Download the `.apk` on the phone, open it and allow your browser to install apps. Needs Android 7 or newer on a 64-bit ARM phone; everything is played by touch. The app is not from the Play Store, so Play Protect may ask once more. `ANDROID.md` has the details.

### Fedora

Download the `.rpm`, then in the download folder:

```bash
sudo dnf install ./redline-midnight-rush-1.10.0-1.x86_64.rpm
redline
```

The package is not signed, so dnf may ask you to confirm. On a laptop with a second, NVIDIA card:

```bash
__NV_PRIME_RENDER_OFFLOAD=1 __VK_LAYER_NV_optimus=NVIDIA_only redline
```

### Other systems

- **AppImage:** make the file executable and run it.
- **Portable `.tar.gz`:** extract the folder and run `./redline`. `./install.sh` adds a launcher.
- **Debian and Ubuntu:** the `.deb`.
- **Dedicated server:** `redline-server-1.10.0-linux-x86_64.tar.gz`; see `SERVER.md`.

Needs glibc 2.34 or later and Vulkan or OpenGL 3.3. Check downloads with `sha256sum --ignore-missing -c SHA256SUMS`.

### New since 1.0

18 cars, 60 km of new roads and districts, traffic, pedestrians, five police heat levels, weather and day cycle, 20 game modes and a career in eight chapters, customisation, replays, and optional online play. `CHANGELOG.md` has the full list.

A 1.0 save is converted on the first start; the original is kept as `driver.json.v1`.

If the picture looks wrong, choose Settings > Display > Renderer > Compatibility and restart.
