#!/usr/bin/env python3
"""Offline smoke test for trusted local Linux builds. Requires Python 3.11.4+ and dpkg-deb."""

import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile
from time import monotonic


ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
PACKAGE = "redline-midnight-rush"
APP_ID = "io.redline.MidnightRush"
FLAGS = ("--headless", "--audio-driver", "Dummy", "--quit-after", "12")


def check(ok, message):
    if not ok:
        raise SystemExit(f"FAIL: {message}")


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def installer(run, portable, home, data):
    install = portable / "install.sh"
    app = data / APP_ID
    desktop = data / f"applications/{APP_ID}.desktop"
    icon = data / f"icons/hicolor/scalable/apps/{APP_ID}.svg"
    link = home / ".local/bin/redline"
    exe = app / "redline"
    for path in (app, desktop, icon, link):
        path.parent.mkdir(parents=True, exist_ok=True)

    # Each pre-existing destination must independently block a fresh installation.
    for path in (app, desktop, icon):
        if path == app:
            path.mkdir()
        marker = path / "keep" if path == app else path
        marker.write_text("mine")
        run(install, expected=1)
        run(portable / "uninstall.sh")
        check(marker.read_text() == "mine", f"overwritten collision: {path}")
        marker.unlink()
        if path == app:
            path.rmdir()

    run(install)
    check(link.is_symlink() and link.resolve() == exe, "missing command shortcut")
    check(f'Exec="{exe}"' in desktop.read_text().splitlines(), "incorrect desktop command")
    check(icon.read_bytes() == (portable / icon.name).read_bytes(), "incorrect installed icon")
    run(link, *FLAGS)
    save = data / PACKAGE / "driver.json"
    save.parent.mkdir(exist_ok=True)
    save.write_bytes(b"keep this profile")
    exe.unlink()
    exe.write_bytes(b"old version")
    run(install)
    check(digest(exe) == digest(portable / "redline") and os.access(exe, os.X_OK), "failed update")
    check(save.read_bytes() == b"keep this profile", "update changed save")
    run(app / "uninstall.sh")
    for path in (app, desktop, icon, link):
        check(not os.path.lexists(path), f"left behind: {path}")
    check(save.read_bytes() == b"keep this profile", "removal changed save")

    # A foreign command is allowed to coexist, even if its target is missing.
    for symlink in (False, True):
        if symlink:
            link.symlink_to("unrelated-command")
        else:
            link.write_text("unrelated-command")
        for script in (install, portable / "uninstall.sh"):
            run(script)
            check(exe.is_file() == (script == install), f"unexpected install state after {script.name}")
            target = os.readlink(link) if symlink else link.read_text()
            check(target == "unrelated-command", f"foreign command changed by {script.name}")
            check(save.read_bytes() == b"keep this profile", f"save changed by {script.name}")
        link.unlink()
    print("PASS portable install, installed launch, update, removal, save retention and collisions")


def smoke(work):
    env = {"PATH": os.defpath, "LANG": "C.UTF-8"}
    for key in ("HOME", "TMPDIR", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME",
                "XDG_STATE_HOME", "XDG_RUNTIME_DIR"):
        path = work / ("test data" if key == "XDG_DATA_HOME" else key)
        path.mkdir(mode=0o700)
        env[key] = str(path)

    def run(*cmd, expected=0):
        start = monotonic()
        p = subprocess.run(cmd, env=env, cwd=work, text=True, timeout=60,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        check(p.returncode == expected, f"{cmd} exited {p.returncode}\n{p.stdout}")
        if "--headless" in cmd:
            check("Godot Engine v4.8" in p.stdout and "ERROR:" not in p.stdout,
                  f"{cmd} did not start cleanly\n{p.stdout}")
            print(f"PASS {Path(cmd[0]).relative_to(work)} ({monotonic() - start:.2f}s)", flush=True)

    version = re.search(r'config/version="([^"]+)"', (ROOT / "project.godot").read_text())[1]
    name = f"{PACKAGE}-{version}-linux-x86_64"
    archive = DIST / f"{name}.tar.gz"
    deb = DIST / f"{PACKAGE}_{version}_amd64.deb"
    image = DIST / f"{name}.AppImage"
    sums = (DIST / "SHA256SUMS").read_text().splitlines()
    for path in (archive, deb, image):
        check(f"{digest(path)}  {path.name}" in sums, f"missing or incorrect checksum: {path.name}")
    check(len(sums) == 3, "expected exactly three checksums")
    print(f"PASS {version} SHA256SUMS (3/3)", flush=True)

    with tarfile.open(archive) as package:
        package.extractall(work, filter="data")
    portable = work / name
    notices = (portable / "copyright").read_text()
    for marker in ("Godot Engine — https://godotengine.org/license", "Permission is hereby granted",
                   "Third-party components"):
        check(marker in notices, f"missing notice: {marker}")
    for font in ("barlow", "barlowcondensed"):
        license_path = f"fonts/{font}/OFL.txt"
        check(f"{license_path}\n{(ROOT / license_path).read_text()}" in notices,
              f"missing or incomplete notice: {license_path}")
    run(portable / "redline", *FLAGS)

    run("dpkg-deb", "--extract", deb, work / "debian")
    # Keep the runtime's extraction and any adjacent portable configuration away from dist/.
    local_image = Path(shutil.copy(image, work))
    run(local_image, "--appimage-extract")
    appdir = work / "squashfs-root"
    doc = Path("usr/share/doc") / PACKAGE
    binary = digest(portable / "redline")
    for base in (work / "debian", appdir):
        check((base / doc / "copyright").read_text() == notices, f"notices differ: {base.name}")
        check(digest(base / "usr/bin/redline") == binary, f"executable differs: {base.name}")
    check((appdir / doc / "AppImage-LICENSE").read_bytes() == (ROOT / "linux/AppImage-LICENSE").read_bytes(),
          "incorrect AppImage license")
    print("PASS matching game binaries and notices, including AppImage runtime license")
    run(work / "debian/usr/bin/redline", *FLAGS)
    run(local_image, "--appimage-extract-and-run", *FLAGS)
    installer(run, portable, Path(env["HOME"]), Path(env["XDG_DATA_HOME"]))


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="redline-packages-") as scratch:
        smoke(Path(scratch).resolve())
