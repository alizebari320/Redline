# Troubleshooting

Start the game from a terminal with `redline --verbose` to see what happens. The same text is kept in `~/.local/share/redline-midnight-rush/logs/`.

## The window does not open, or the game closes at once

- Try the other display system: `redline --display-driver x11` or `redline --display-driver wayland`.
- Try the other renderer: `redline --rendering-method gl_compatibility` needs OpenGL 3.3, `--rendering-method forward_plus` needs Vulkan. Forward+ is the default. Without Vulkan the engine uses OpenGL by itself, and after two starts that failed while loading the game switches to Compatibility. **Settings > Display > Renderer** makes the choice permanent after a restart.
- If a renderer chosen in the settings no longer starts, delete `~/.local/share/redline-midnight-rush/renderer.cfg`.
- Check the graphics driver: `glxinfo -B` (package `glx-utils` on Fedora) and `vulkaninfo --summary` (`vulkan-tools`) should name your card, not `llvmpipe`. `llvmpipe` means that no driver is active and everything is drawn by the processor.
- On Fedora, a missing library in the terminal output is fixed by installing the .rpm with `dnf`, which brings the libraries along.

## The wrong graphics card is used

`redline --verbose | grep "Using Device"` prints the card. See [Installation](INSTALL.md#laptops-with-an-nvidia-card-next-to-the-integrated-one) to choose the NVIDIA card. If `nvidia-smi` fails, the driver is not loaded: after a kernel update, wait until `akmods` has finished building it and restart. With Secure Boot, the module's key has to be enrolled first.

## It runs slowly

See [Performance](PERFORMANCE.md). Check the graphics card first, then try the Low preset.

The first start, and the first use of a higher preset, can stutter while the driver compiles shaders. Later starts use its cache.

## Black screen or wrong colors

Switch the renderer as above. If only some effects are wrong, set them to Off one by one under **Settings > Graphics** and mention the one that helps when you report it.

## The window is on the wrong screen or has the wrong size

**F11** switches fullscreen. **Settings > Display > Window size** sets a fixed size. In a scaled Wayland session, windows opened through X11 can look soft; use `--display-driver wayland`.

## Controllers

- Press a button in the game first; the on-screen hints change to gamepad names when it is recognized.
- `ls /dev/input/js*` should list the device. If it does not, the system has not recognized it: try a cable, or pair it again.
- Steam can turn a controller into a keyboard and mouse. Close Steam or switch off its desktop layout.
- A stick that drifts needs a larger **Settings > Input > Stick dead zone**.
- Buttons in the wrong places: change them under **Settings > Input > Change controls**.

## No sound

The game uses PipeWire's PulseAudio service or PulseAudio, then ALSA. Check the output in your desktop's sound settings while the game runs, and the volumes under **Settings > Audio**. To force one: `redline --audio-driver PulseAudio` or `redline --audio-driver ALSA`.

## Saves

- "Recovered the previous driver profile": the last save was damaged and the one before it was loaded.
- "Damaged profile preserved. Progress is in memory only.": both files are unreadable. They are kept as they are. Move `driver.json` and `driver.json.bak` elsewhere to start a new profile.
- "This profile is from a newer version": install the newer version again. The file is not changed.

## Online

See the table at the end of [Multiplayer](MULTIPLAYER.md#problems).

## Reporting a problem

Include the version, your distribution, the graphics card and driver, whether you use Wayland or X11, and the log file. Logs contain your user name in folder paths; remove it if you like.
