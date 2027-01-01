#!/usr/bin/env python3
"""Build the Linux releases in dist/: portable archive, AppImage, .deb, .rpm and server archive.

Requires Python 3 and Godot 4.8; dpkg-deb and rpmbuild are optional. The version comes from
project.godot. File order, owners and times are fixed (SOURCE_DATE_EPOCH, by default the time of
the last commit), and --check-reproducible builds twice and compares the results.
"""

import argparse
import hashlib
import gzip
import os
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile
from time import gmtime, strftime
from urllib.request import Request, urlopen
import zlib


ROOT = Path(__file__).resolve().parents[1]
LINUX = ROOT / "linux"
CACHE = ROOT / ".cache/linux"
PACKAGE = "redline-midnight-rush"
APP_ID = "io.redline.MidnightRush"
# The only place that states the version is project.godot.
VERSION = re.search(r'^config/version="([0-9][0-9A-Za-z.]*)"$', (ROOT / "project.godot").read_text(), re.M)[1]
NAME = f"{PACKAGE}-{VERSION}-linux-x86_64"
SERVER = f"redline-server-{VERSION}-linux-x86_64"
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


def epoch():
    if os.environ.get("SOURCE_DATE_EPOCH"):
        return int(os.environ["SOURCE_DATE_EPOCH"])
    result = subprocess.run(["git", "-C", ROOT, "log", "-1", "--format=%ct"], capture_output=True, text=True)
    return int(result.stdout) if result.returncode == 0 and result.stdout.strip() else 1767225600


EPOCH = epoch()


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


def export(work, portable, server, env):
    editor = shutil.which(os.environ.get("GODOT", "godot"))
    if not editor or subprocess.check_output([editor, "--version"], env=env, text=True).strip() != GODOT_VERSION:
        raise SystemExit(f"Set GODOT to the path of Godot {GODOT_VERSION}.")
    source = work / "source"
    # Keep imports, generated UIDs and editor changes out of the working tree.
    ignore = shutil.ignore_patterns(".*", "tests", "scripts", "linux", "docs", "dist", "build", "out",
                                    "*.uid", "*.import", "*.pck", "*.AppImage", "*.log", "*.tmp", "*.save", "*.pem", "*.key")
    shutil.copytree(ROOT, source, ignore=ignore)
    shutil.copy(ROOT / "vehicles/models/series.png.import", source / "vehicles/models") # compressed on the graphics chip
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
    godot("--export-release", "Linux Server", server / "redline-server.bin")
    copyright_file = portable / "copyright"
    godot("--script", ROOT / "scripts/notices.gd", "--", copyright_file)
    with copyright_file.open("a", encoding="utf-8") as notices:
        for prefix in ("", "fonts/**/"):
            for pattern in ("LICENSE*", "OFL*", "COPYING*", "COPYRIGHT*"):
                for path in sorted(ROOT.glob(prefix + pattern)):
                    if path.is_file():
                        notices.write(f"\n{path.relative_to(ROOT)}\n{path.read_text(encoding='utf-8')}\n")
        credits = ROOT / "ASSET_CREDITS.md" # the licences of the cars ask for it in every archive
        notices.write(f"\n{credits.name}\n{credits.read_text(encoding='utf-8')}\n")
    shutil.copy(copyright_file, server)


def normalize(folder):
    """Same permissions and times for every build, whatever the umask."""
    for path in [folder, *sorted(folder.rglob("*"))]:
        if not path.is_symlink():
            path.chmod(0o755 if path.is_dir() or os.access(path, os.X_OK) else 0o644)
        os.utime(path, (EPOCH, EPOCH), follow_symlinks=False)


def pack(folder, target):
    """A .tar.gz with sorted entries that belong to nobody in particular."""
    normalize(folder)

    def clean(entry):
        entry.uid = entry.gid = 0
        entry.uname = entry.gname = "root"
        entry.mtime = EPOCH
        return entry

    with target.open("wb") as raw, gzip.GzipFile("", "wb", 6, raw, EPOCH) as packed, \
            tarfile.open(fileobj=packed, mode="w", format=tarfile.PAX_FORMAT) as archive:
        for path in [folder, *sorted(folder.rglob("*"))]:
            archive.add(path, arcname=Path(folder.name) / path.relative_to(folder), recursive=False, filter=clean)


def rpm(work, tree, env, output):
    """The same file tree as the .deb, as one RPM. Library names work on every RPM distribution."""
    top = work / "rpm"
    top.mkdir()
    spec = top / "redline.spec"
    listed = "".join(f"{'%doc ' if '/share/doc/' in str(p) else ''}\"/{p.relative_to(tree)}\"\n"
                     for p in sorted(tree.rglob("*")) if p.is_file())
    spec.write_text(f"""Name: {PACKAGE}
Version: {VERSION}
Release: 1
Summary: Arcade street racing in Port Azure
License: LicenseRef-proprietary
BuildArch: x86_64
AutoReqProv: no
Requires: libc.so.6(GLIBC_2.34)(64bit), libGL.so.1()(64bit), libX11.so.6()(64bit), libXcursor.so.1()(64bit)
Requires: libXi.so.6()(64bit), libXinerama.so.1()(64bit), libXrandr.so.2()(64bit)
Recommends: libpulse.so.0()(64bit), libvulkan.so.1()(64bit), libwayland-client.so.0()(64bit)

%description
Arcade street racing, drifting and police pursuits in Port Azure.
Saves stay in ~/.local/share/redline-midnight-rush when the package is removed.

%files
%dir "/usr/share/doc/{PACKAGE}"
{listed}""", encoding="utf-8")
    macros = {"_topdir": top, "_rpmdir": top / "out", "_build_id_links": "none", "debug_package": "%{nil}", "__os_install_post": "%{nil}",
              "_buildhost": "localhost", "use_source_date_epoch_as_buildtime": "1", "clamp_mtime_to_source_date_epoch": "1",
              "_binary_payload": "w6.zstdio", "_docdir_fmt": "%{NAME}"}
    root = top / "root"
    shutil.copytree(tree, root, symlinks=True)
    normalize(root)
    defines = [word for key, value in macros.items() for word in ("--define", f"{key} {value}")]
    result = subprocess.run(["rpmbuild", "-bb", "--target", "x86_64-linux", "--buildroot", root, *defines, spec],
                            env=dict(env, RPM_BUILD_NCPUS="2"), cwd=top, capture_output=True, text=True)
    if result.returncode:
        raise SystemExit(result.stdout + result.stderr)
    built, = (top / "out").rglob("*.rpm")
    built.replace(output / f"{PACKAGE}-{VERSION}-1.x86_64.rpm")


def build(work):
    home = work / "home"
    home.mkdir(mode=0o700)
    env = dict(os.environ, HOME=str(home), TMPDIR=str(work), ARCH="x86_64",
               XDG_DATA_HOME=str(home / "data"), XDG_CACHE_HOME=str(home / "cache"),
               XDG_CONFIG_HOME=str(home / "config"), XDG_STATE_HOME=str(home / "state"),
               XDG_RUNTIME_DIR=str(home), SOURCE_DATE_EPOCH=str(EPOCH), LC_ALL="C.UTF-8")
    output = work / "artifacts"
    output.mkdir()
    portable = work / NAME
    portable.mkdir()
    server = work / SERVER
    server.mkdir()
    export(work, portable, server, env)
    desktop = f"{APP_ID}.desktop"
    icon = f"{APP_ID}.svg"
    metadata = f"{APP_ID}.metainfo.xml"
    for filename in (desktop, "README.txt", "install.sh", "uninstall.sh"):
        shutil.copy(LINUX / filename, portable)
    shutil.copy(LINUX / "icon.svg", portable / icon)
    (portable / metadata).write_text((LINUX / metadata).read_text(encoding="utf-8")
                                     .replace("@VERSION@", VERSION).replace("@DATE@", strftime("%Y-%m-%d", gmtime(EPOCH))), encoding="utf-8")
    for source in ("server/redline-server", "server/server.cfg", "linux/redline-server.service", "SERVER.md"):
        shutil.copy(ROOT / source, server)
    for filename in ("redline", "install.sh", "uninstall.sh"):
        (portable / filename).chmod(0o755)
    if shutil.which("desktop-file-validate"):
        subprocess.run(["desktop-file-validate", portable / desktop], env=env, check=True)
    if shutil.which("appstreamcli"):
        subprocess.run(["appstreamcli", "validate", "--no-net", portable / metadata], env=env, check=True)
    print("Creating portable archive...", flush=True)
    pack(portable, output / f"{NAME}.tar.gz")
    pack(server, output / f"{SERVER}.tar.gz")

    app = work / "AppDir"
    doc = app / "usr/share/doc" / PACKAGE
    files = {
        "redline": app / "usr/bin/redline",
        desktop: app / "usr/share/applications" / desktop,
        icon: app / "usr/share/icons/hicolor/scalable/apps" / icon,
        metadata: app / "usr/share/metainfo" / metadata,
        "copyright": doc / "copyright",
        "README.txt": doc / "README.txt",
    }
    for filename, target in files.items():
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(portable / filename, target)
    normalize(app)

    if shutil.which("rpmbuild"):
        print("Creating RPM package...", flush=True)
        rpm(work, app, env, output)
    else:
        print("rpmbuild unavailable; skipping optional RPM package.")
    if shutil.which("dpkg-deb"):
        print("Creating Debian package...", flush=True)
        control = app / "DEBIAN/control"
        control.parent.mkdir(mode=0o755)
        control.write_text(f"""Package: {PACKAGE}
Version: {VERSION}
Section: games
Priority: optional
Architecture: amd64
Maintainer: Alpha Go Team <redline@localhost>
Installed-Size: {sum((p.stat().st_size + 1023) // 1024 for p in files.values())}
Depends: libc6 (>= 2.34), libgl1, libx11-6, libxcursor1, libxi6, libxinerama1, libxrandr2
Recommends: libpulse0, libvulkan1, libwayland-client0, fonts-dejavu-core
Description: Alpha Go
 Arcade street racing, drifting and police pursuits in Port Azure.
""", encoding="utf-8")
        normalize(app)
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
    normalize(app)
    subprocess.run([CACHE / TOOL, "--appimage-extract-and-run", "--no-appstream",
                    "--runtime-file", CACHE / RUNTIME, "--mksquashfs-opt", "-processors",
                    "--mksquashfs-opt", "2", app, output / f"{NAME}.AppImage"],
                   cwd=work, env=env, check=True)

    artifacts = sorted(output.iterdir())
    sums = output / "SHA256SUMS"
    sums.write_text("".join(f"{sha256(path)}  {path.name}\n" for path in artifacts), encoding="utf-8")
    return [*artifacts, sums]


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tools-only", action="store_true", help="populate and verify .cache/linux only")
    parser.add_argument("--check-reproducible", action="store_true", help="build twice and compare")
    args = parser.parse_args()
    obtain_tools()
    if args.tools_only:
        raise SystemExit
    dist = ROOT / "dist"
    dist.mkdir(exist_ok=True)
    listed = dist / "SHA256SUMS"
    # build-android.py lists its APK in the same file.
    apks = [line for line in (listed.read_text().splitlines() if listed.is_file() else [])
            if line.endswith(".apk") and (dist / line.split("  ", 1)[1]).is_file()]
    sums = []
    for attempt in range(1 + args.check_reproducible):
        with tempfile.TemporaryDirectory(dir=CACHE, prefix="build-") as scratch:
            artifacts = build(Path(scratch))
            sums.append(artifacts[-1].read_text())
            if attempt == 0:
                for path in artifacts:
                    path.replace(dist / path.name)
                    print(dist / path.name, flush=True)
                with listed.open("a", encoding="utf-8") as out:
                    out.writelines(line + "\n" for line in apks)
    if args.check_reproducible:
        first, second = (set(text.splitlines()) for text in sums)
        for line in sorted(first):
            print("identical " if line in second else "DIFFERENT ", line.split()[-1])
        raise SystemExit(first != second)
