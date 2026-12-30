### What's new

Browse 18 cars in the Garage and Dealership. Drag the pictures left or right, select a car, then press **V** or click the right stick to hear its engine. Previewing a car leaves your credits and equipped vehicle alone.

Engine sounds now respond to throttle, load and gear shifts. Settings include seven live audio sliders, individual resets and direct preset selection. The camera keeps each car in view on wide and tall screens.

### Android

The [2.0.0 Android source and build instructions](https://github.com/alizebari320/Redline/blob/v2.0.0/ANDROID.md) include adaptive resolution, refresh-rate limits and battery saver improvements. The latest signed Android download remains the [1.10.0 prerelease](https://github.com/alizebari320/Redline/releases/tag/v1.10.0). The downloads below are for Linux.

### Fedora

Download the `.rpm`, then in the download folder:

```bash
sudo dnf install ./redline-midnight-rush-2.0.0-1.x86_64.rpm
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
- **Dedicated server:** `redline-server-2.0.0-linux-x86_64.tar.gz`; see [Server](https://github.com/alizebari320/Redline/blob/v2.0.0/SERVER.md).

Needs glibc 2.34 or later and Vulkan or OpenGL 3.3. Check downloads with `sha256sum --ignore-missing -c SHA256SUMS`.

### New since 1.0

18 cars, 60 km of new roads and districts, traffic, pedestrians, five police heat levels, weather and day cycle, 20 game modes and a career in eight chapters, customisation, replays, and optional online play. `CHANGELOG.md` has the full list.

A 1.0 save is converted on the first start; the original is kept as `driver.json.v1`.

If the picture looks wrong, choose Settings > Display > Renderer > Compatibility and restart.
