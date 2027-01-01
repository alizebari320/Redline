#!/usr/bin/env python3
"""Offline smoke test for trusted local Linux builds: checksums, contents, headless starts,
installation, removal and the dedicated server. Requires Python 3.11.4+, dpkg-deb and rpm.

--xvfb also opens a real window of the portable build on a private X server."""

import argparse
import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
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


def window(work, exe, env):
    """Open the game on a private X server with software rendering until frames were drawn."""
    result = subprocess.run(["xvfb-run", "-a", "-s", "-screen 0 640x360x24 +extension GLX", exe, "--display-driver", "x11", "--resolution", "640x360",
                             "--audio-driver", "Dummy", "--verbose", "--quit-after", "70"], env=dict(env, PATH=os.environ["PATH"]), cwd=work,
                            capture_output=True, text=True, timeout=540)
    text = result.stdout + result.stderr
    check(result.returncode == 0 and "REDLINE state: menu" in text and "SCRIPT ERROR" not in text, f"no menu in a window\n{text[-3000:]}")
    device = re.search(r"(?:Vulkan|OpenGL).* Using (?:Vulkan )?Device.*", text)
    print(f"PASS menu in an X11 window ({device[0] if device else 'unknown device'})", flush=True)


def smoke(work, xvfb):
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
    rpm = DIST / f"{PACKAGE}-{version}-1.x86_64.rpm"
    server = DIST / f"redline-server-{version}-linux-x86_64.tar.gz"
    sums = [line for line in (DIST / "SHA256SUMS").read_text().splitlines() if not line.endswith(".apk")]
    for path in (archive, deb, image, rpm, server):
        check(f"{digest(path)}  {path.name}" in sums, f"missing or incorrect checksum: {path.name}")
    check(len(sums) == 5, "expected exactly five checksums")
    print(f"PASS {version} SHA256SUMS (5/5)", flush=True)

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
    # Compare what rpm itself reports; cpio may be missing, so files are checked by digest.
    query = subprocess.run(["rpm", "-qp", "--qf", "%{NAME} %{VERSION} %{ARCH}\\n[%{FILENAMES} %{FILEDIGESTS} %{FILEMODES:octal} %{FILEUSERNAME}\\n]", rpm],
                           env=env, capture_output=True, text=True)
    lines = query.stdout.splitlines()
    check(query.returncode == 0 and lines[0] == f"{PACKAGE} {version} x86_64", f"unreadable RPM {query.stderr}")
    packed = {line.split()[0]: line.split()[1:] for line in lines[1:]}
    plain = {str(p.relative_to(work / "debian")): p for p in (work / "debian").rglob("*") if p.is_file()}
    for path, file in plain.items():
        entry = packed.get("/" + path, ["missing"])
        check(entry[0] == digest(file), f"RPM differs: {path}")
        check(entry[1] == ("100755" if path.endswith("bin/redline") else "100644") and entry[2] == "root", f"RPM permissions: {path} {entry}")
    print(f"PASS RPM header and {len(plain)} files identical to the Debian package", flush=True)
    metadata = (work / f"debian/usr/share/metainfo/{APP_ID}.metainfo.xml").read_text()
    check(f'version="{version}"' in metadata and "@" not in metadata, "AppStream metadata")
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
    if xvfb:
        window(work, portable / "redline", env)
    with tarfile.open(server) as package:
        package.extractall(work, filter="data")
    folder = work / f"redline-server-{version}-linux-x86_64"
    for name in ("SERVER.md", "server.cfg", "redline-server.service", "copyright"):
        check((folder / name).stat().st_size > 200, f"server package: {name}")
    run(folder / "redline-server", "--config", folder / "server.cfg", "--check")
    print("PASS server package starts and accepts its sample configuration", flush=True)
    result = subprocess.run([sys.executable, ROOT / "scripts/check-server.py", "--package", folder], capture_output=True, text=True, timeout=300)
    check(result.returncode == 0, "check-server.py\n" + result.stdout + result.stderr)
    print("PASS packaged server with several players, crash, restart and stop", flush=True)
    run(local_image, "--appimage-extract-and-run", *FLAGS)
    installer(run, portable, Path(env["HOME"]), Path(env["XDG_DATA_HOME"]))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--xvfb", action="store_true")
    options = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="redline-packages-") as scratch:
        smoke(Path(scratch).resolve(), options.xvfb)
