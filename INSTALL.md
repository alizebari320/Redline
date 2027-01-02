# Installation

For Android see [ANDROID.md](ANDROID.md). **Preview for Linux, Alpha Go 3.0.1:** [AppImage](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/redline-midnight-rush-3.0.1-linux-x86_64.AppImage) · [Portable archive](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/redline-midnight-rush-3.0.1-linux-x86_64.tar.gz) · [Fedora RPM](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/redline-midnight-rush-3.0.1-1.x86_64.rpm) · [Debian / Ubuntu](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/redline-midnight-rush_3.0.1_amd64.deb) · [Dedicated server](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/redline-server-3.0.1-linux-x86_64.tar.gz) · [SHA256SUMS](https://raw.githubusercontent.com/alizebari320/alpha-go/d5df72680e3f7b3b8ab386c24aa704f138a03b0b/SHA256SUMS). The stable packages below are version 2.2.0, which still carries the earlier name **REDLINE: Midnight Rush**. File, command and folder names keep the word `redline`, so updates and saves go on working.

**[Download version 2.2.0 for Linux](https://github.com/alizebari320/alpha-go/tree/downloads/2.2.0):** [AppImage](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush-2.2.0-linux-x86_64.AppImage), [portable archive](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush-2.2.0-linux-x86_64.tar.gz), [Fedora RPM](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush-2.2.0-1.x86_64.rpm), or [Debian / Ubuntu package](https://raw.githubusercontent.com/alizebari320/alpha-go/2a587062e55b49d22794eb33ff5e1b05f374ac25/redline-midnight-rush_2.2.0_amd64.deb).

The game runs on 64-bit x86 Linux desktops with glibc 2.34 or later (Fedora 35, Ubuntu 22.04, Debian 12 and newer). Every package contains the engine; nothing else needs to be downloaded. Pick one format.

| File | For |
|---|---|
| `redline-midnight-rush-<version>-1.x86_64.rpm` | Fedora and other RPM distributions |
| `redline-midnight-rush_<version>_amd64.deb` | Debian, Ubuntu |
| `redline-midnight-rush-<version>-linux-x86_64.AppImage` | Any distribution, one file, nothing to install |
| `redline-midnight-rush-<version>-linux-x86_64.tar.gz` | Any distribution, optional installation without administrator rights |
| `redline-server-<version>-linux-x86_64.tar.gz` | [Dedicated server](SERVER.md) without graphics |

Check downloads with `sha256sum --ignore-missing -c SHA256SUMS` in the folder that holds them.

## Fedora

```bash
sudo dnf install ./redline-midnight-rush-<version>-1.x86_64.rpm
```

The package is not signed, so dnf may ask you to confirm that. Start the game from the applications menu or with `redline`. Remove it with `sudo dnf remove redline-midnight-rush`.

### Laptops with an NVIDIA card next to the integrated one

1. Install the NVIDIA driver from RPM Fusion's nonfree repository (`akmod-nvidia`), wait until the kernel module is built, and restart. `nvidia-smi` should then list the card.
2. Start the game from the menu. Its launcher asks the desktop for the faster card, which GNOME and KDE Plasma honor.
3. From a terminal, choose the card yourself:

   ```bash
   # Forward+ renderer (Vulkan), the default
   __NV_PRIME_RENDER_OFFLOAD=1 __VK_LAYER_NV_optimus=NVIDIA_only redline
   # Compatibility renderer (OpenGL)
   __NV_PRIME_RENDER_OFFLOAD=1 __GLX_VENDOR_LIBRARY_NAME=nvidia redline
   ```

   `redline --verbose` prints the card in use in a line with `Using Device`.

With an AMD or Intel discrete card, use `DRI_PRIME=1 redline`.

### Wayland and X11

The engine picks the display system. To force one, start `redline --display-driver wayland` or `redline --display-driver x11` (through Xwayland in a Wayland session).

## Debian and Ubuntu

```bash
sudo apt install ./redline-midnight-rush_<version>_amd64.deb
```

Remove it with `sudo apt remove redline-midnight-rush`.

## AppImage

```bash
chmod +x redline-midnight-rush-<version>-linux-x86_64.AppImage
./redline-midnight-rush-<version>-linux-x86_64.AppImage
```

If FUSE is not available, add `--appimage-extract-and-run`. To remove the game, delete the file.

## Portable archive

```bash
tar xf redline-midnight-rush-<version>-linux-x86_64.tar.gz
cd redline-midnight-rush-<version>-linux-x86_64
./redline          # play from here
./install.sh       # or add it to your applications menu, for your account only
```

`install.sh` copies the game to `~/.local/share/io.redline.MidnightRush` and adds a `~/.local/bin/redline` shortcut if that name is free. Run the new version's `install.sh` to update. Remove it with `~/.local/share/io.redline.MidnightRush/uninstall.sh`.

## Saves

Progress, settings, replays, ghosts and photos are in `~/.local/share/redline-midnight-rush/`, or under `$XDG_DATA_HOME` if you set it. Installing, updating and removing any package leaves them alone. Copy the folder to back it up or to move to another computer.

| File or folder | Content |
|---|---|
| `driver.json`, `driver-2.json` to `driver-4.json` | Driver profiles; `.bak` is the previous save |
| `replays/`, `ghosts/`, `photos/` | Saved replays, best laps, pictures |

## From source

Use the official **Godot 4.8 stable** editor for Linux (`4.8.stable.official.6b1d9928d`).

```bash
godot --headless --import
godot --path .
```

### Build the packages

```bash
python3 scripts/build-linux.py
python3 scripts/check-packages.py --xvfb
```

The first build downloads the pinned export template and AppImage tools from GitHub, verifies their SHA-256 and keeps them in `.cache/linux/`. `dpkg-deb` and `rpmbuild` (`sudo dnf install dpkg rpm-build`) are needed for the .deb and .rpm. Results and `SHA256SUMS` go to `dist/`.

The version comes from `config/version` in `project.godot`. File times come from the last commit, or from `SOURCE_DATE_EPOCH`; `--check-reproducible` builds twice and compares.
