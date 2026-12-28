#!/usr/bin/env python3
"""Build the Linux releases in dist/. Requires Python 3, Godot 4.8 and optionally dpkg-deb."""

import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile
from urllib.request import Request, urlopen
import zlib


ROOT = Path(__file__).resolve().parents[1]
LINUX = ROOT / "linux"
CACHE = ROOT / ".cache/linux"
PACKAGE = "redline-midnight-rush"
APP_ID = "io.redline.MidnightRush"
VERSION = "1.0.0"
NAME = f"{PACKAGE}-{VERSION}-linux-x86_64"
GODOT_VERSION = "4.8.stable.official.6b1d9928d"
TEMPLATE = "linux_release.x86_64"
TOOL = "appimagetool-x86_64.AppImage"
RUNTIME = "runtime-x86_64"

# Fixed release assets. Only the x86_64 release member of the 1.35 GB ZIP is needed.
ASSETS = {
    TEMPLATE: (
        "godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz",
        "b82e14a8372e07ac58abf333459175bbe2c156e2c66258390dcc7adb4900a535",
    ),
    TOOL: (
        f"AppImage/appimagetool/releases/download/1.9.1/{TOOL}",
        "ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0",
    ),
    RUNTIME: (
        f"AppImage/type2-runtime/releases/download/20251108/{RUNTIME}",
        "2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d",
    ),
}


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def obtain_tools():
    CACHE.mkdir(parents=True, exist_ok=True)
    for name, (url, expected) in ASSETS.items():
        dest = CACHE / name
        if dest.is_file() and sha256(dest) == expected:
            continue
        print(f"Fetching {name} from GitHub releases...", flush=True)
        request = Request(f"https://github.com/{url}")
        if name == TEMPLATE:
            request.add_header("Range", "bytes=818517690-848789083")
        with urlopen(request, timeout=90) as response:
            if name == TEMPLATE and response.status != 206:
                raise SystemExit("The Godot release host did not honor the ZIP range request.")
            data = response.read(40 * 1024 * 1024)
        if name == TEMPLATE:
            # For this pinned ZIP: 30-byte local header, 30-byte filename, 28-byte extra field.
            if hashlib.sha256(data).hexdigest() != "d389835bd34c3f22631355f6df367fd05fa881efb22c65b3d3e01f68860227a6":
                raise SystemExit("The compressed Linux template failed SHA-256 verification.")
            data = zlib.decompress(data[88:], -zlib.MAX_WBITS)
        if hashlib.sha256(data).hexdigest() != expected:
            raise SystemExit(f"SHA-256 mismatch for {name}.")
        with tempfile.NamedTemporaryFile(dir=CACHE, delete=False) as temp:
            temp.write(data)
        Path(temp.name).chmod(0o755)
        os.replace(temp.name, dest)
    print(f"Verified Linux tools in {CACHE}", flush=True)


def export(work, portable, env):
    editor = shutil.which(os.environ.get("GODOT", "godot"))
    if not editor or subprocess.check_output([editor, "--version"], env=env, text=True).strip() != GODOT_VERSION:
        raise SystemExit(f"Set GODOT to the path of Godot {GODOT_VERSION}.")
    source = work / "source"
    # Keep imports, generated UIDs and editor changes out of the working tree.
    ignore = shutil.ignore_patterns(".*", "tests", "scripts", "linux", "docs", "dist", "build", "out",
                                    "*.pck", "*.AppImage", "*.log", "*.tmp", "*.save", "*.pem", "*.key")
    shutil.copytree(ROOT, source, ignore=ignore)
    (source / ".cache/linux").mkdir(parents=True)
    os.link(CACHE / TEMPLATE, source / ".cache/linux" / TEMPLATE)

    def godot(*args):
        cmd = [editor, "--headless", "--audio-driver", "Dummy", "--path", source, *args]
        result = subprocess.run(cmd, env=env, cwd=source, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True)
        # Godot can print a script error while returning success.
        if result.returncode or "ERROR:" in result.stdout:
            raise SystemExit(result.stdout + f"\nGodot failed during {args[0]}.")

    print("Importing and exporting with Godot 4.8...", flush=True)
    godot("--import")
    godot("--export-release", "Linux", portable / "redline")
    copyright_file = portable / "copyright"
    godot("--script", ROOT / "scripts/notices.gd", "--", copyright_file)
    with copyright_file.open("a", encoding="utf-8") as notices:
        for prefix in ("", "fonts/**/"):
            for pattern in ("LICENSE*", "OFL*", "COPYING*", "COPYRIGHT*"):
                for path in sorted(ROOT.glob(prefix + pattern)):
                    if path.is_file():
                        notices.write(f"\n{path.relative_to(ROOT)}\n{path.read_text(encoding='utf-8')}\n")


def build(work):
    home = work / "home"
    home.mkdir(mode=0o700)
    env = dict(os.environ, HOME=str(home), TMPDIR=str(work), ARCH="x86_64",
               XDG_DATA_HOME=str(home / "data"), XDG_CACHE_HOME=str(home / "cache"),
               XDG_CONFIG_HOME=str(home / "config"), XDG_STATE_HOME=str(home / "state"),
               XDG_RUNTIME_DIR=str(home))
    output = work / "artifacts"
    output.mkdir()
    portable = work / NAME
    portable.mkdir()
    export(work, portable, env)
    desktop = f"{APP_ID}.desktop"
    icon = f"{APP_ID}.svg"
    for filename in (desktop, "README.txt", "install.sh", "uninstall.sh"):
        shutil.copy(LINUX / filename, portable)
    shutil.copy(ROOT / "icon.svg", portable / icon)
    for filename in ("redline", "install.sh", "uninstall.sh"):
        (portable / filename).chmod(0o755)
    if shutil.which("desktop-file-validate"):
        subprocess.run(["desktop-file-validate", portable / desktop], env=env, check=True)
    print("Creating portable archive...", flush=True)
    with tarfile.open(output / f"{NAME}.tar.gz", "w:gz", compresslevel=4) as archive:
        archive.add(portable, arcname=NAME)

    app = work / "AppDir"
    doc = app / "usr/share/doc" / PACKAGE
    files = {
        "redline": app / "usr/bin/redline",
        desktop: app / "usr/share/applications" / desktop,
        icon: app / "usr/share/icons/hicolor/scalable/apps" / icon,
        "copyright": doc / "copyright",
        "README.txt": doc / "README.txt",
    }
    for filename, target in files.items():
        target.parent.mkdir(parents=True, exist_ok=True)
        os.link(portable / filename, target)

    if shutil.which("dpkg-deb"):
        print("Creating Debian package...", flush=True)
        control = app / "DEBIAN/control"
        control.parent.mkdir(mode=0o755)
        control.write_text(f"""Package: {PACKAGE}
Version: {VERSION}
Section: games
Priority: optional
Architecture: amd64
Maintainer: REDLINE Team <redline@localhost>
Installed-Size: {sum((p.stat().st_size + 1023) // 1024 for p in files.values())}
Depends: libc6 (>= 2.34), libgl1, libx11-6, libxcursor1, libxi6, libxinerama1, libxrandr2
Recommends: libpulse0, fonts-dejavu-core
Description: REDLINE: Midnight Rush
 Arcade street racing, drifting and police pursuits in Port Azure.
""", encoding="utf-8")
        subprocess.run(["dpkg-deb", "--root-owner-group", "-Zgzip", "-z5", "--build", app,
                        output / f"{PACKAGE}_{VERSION}_amd64.deb"], env=env, check=True)
        control.unlink()
        control.parent.rmdir()
    else:
        print("dpkg-deb unavailable; skipping optional Debian package.")

    print("Creating AppImage...", flush=True)
    for link, filename in (("AppRun", "redline"), (desktop, desktop), (icon, icon), (".DirIcon", icon)):
        (app / link).symlink_to(files[filename].relative_to(app))
    shutil.copy(LINUX / "AppImage-LICENSE", doc)
    subprocess.run([CACHE / TOOL, "--appimage-extract-and-run", "--no-appstream",
                    "--runtime-file", CACHE / RUNTIME, "--mksquashfs-opt", "-processors",
                    "--mksquashfs-opt", "2", app, output / f"{NAME}.AppImage"],
                   cwd=work, env=env, check=True)

    artifacts = sorted(output.iterdir())
    sums = output / "SHA256SUMS"
    sums.write_text("".join(f"{sha256(path)}  {path.name}\n" for path in artifacts), encoding="utf-8")
    dist = ROOT / "dist"
    dist.mkdir(exist_ok=True)
    for path in [*artifacts, sums]:
        path.replace(dist / path.name)
        print(dist / path.name)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tools-only", action="store_true", help="populate and verify .cache/linux only")
    args = parser.parse_args()
    obtain_tools()
    if not args.tools_only:
        with tempfile.TemporaryDirectory(dir=CACHE, prefix="build-") as scratch:
            build(Path(scratch))
