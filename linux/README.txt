REDLINE: Midnight Rush  •  Linux x86_64

Requires a desktop Linux system with glibc 2.34 or later and OpenGL 3.3
or Vulkan.
The game includes its own Godot runtime. Pick one distribution format.

Portable archive
  Extract the full .tar.gz. From the extracted folder, run ./redline to play.
  To add a Games menu shortcut for your account, run ./install.sh there.
  Run ./uninstall.sh from that folder to remove the per-user installation,
  or run "${XDG_DATA_HOME:-$HOME/.local/share}/io.redline.MidnightRush/uninstall.sh".
  The installer works without administrator privileges. It also adds a
  ~/.local/bin/redline shortcut if that name is available.

AppImage
  Mark the downloaded file executable (chmod +x followed by its filename),
  then launch it directly. If FUSE is unavailable, launch the file with
  --appimage-extract-and-run. To remove it, delete the AppImage.

Fedora package
  sudo dnf install ./redline-midnight-rush-VERSION-1.x86_64.rpm
  Remove it with: sudo dnf remove redline-midnight-rush

Debian package
  Open the .deb in your package manager. The package is named
  redline-midnight-rush. Use the same manager to remove it.

First drive
  Press Enter at the title screen. Use WASD or the arrow keys to drive;
  hold the brake at a stop to reverse. Press Space while steering to slide.
  Hold Shift while accelerating for nitro. Release Shift to recharge.
  M opens the GPS map, C changes the camera, V looks back, R resets the
  car, L cycles headlights, H toggles instruments and F11 toggles fullscreen.
  Esc pauses. Select Career from the title screen for the story.
  Multiplayer hosts and joins games on your network, without an account.
  Photo mode: P, then drag to orbit, scroll to zoom and Enter to save a PNG.
  Gamepad: RT/LT drive and brake, left stick steers, A drifts, X boosts,
  Y changes camera, LB looks back, RB resets, View opens GPS, Start pauses.

Save data and settings
  ~/.local/share/redline-midnight-rush/ by default, or
  $XDG_DATA_HOME/redline-midnight-rush/ if XDG_DATA_HOME is set.
  driver.json contains your progress. driver.json.bak is the previous save.
  Photos and replays are in photos/ and replays/. Updates and removal leave these files intact.

Graphics
  First launch and switching to High or Ultra can take a few extra seconds
  while graphics drivers prepare shaders. Use Low for slower hardware.
  If a window fails to open, try passing --display-driver x11 or
  --display-driver wayland to the executable on a supported desktop.

See copyright for Godot and third-party notices.
