#!/usr/bin/env python3
"""Build the signed Android APK in dist/.

Requires Python 3, Godot 4.8, a JDK, and apksigner, zipalign, aapt and adb (on Debian and Ubuntu
the packages of those names; anywhere else an Android SDK in ANDROID_HOME).

The signing key is never part of the project. Its place comes from three variables:
  REDLINE_KEYSTORE           path of a PKCS12 keystore outside the repository
  REDLINE_KEYSTORE_PASSWORD  its password
  REDLINE_KEYSTORE_USER      alias of the key (default "redline")
--test-key makes a throwaway key instead, for emulators and automatic checks: such a build cannot
update an installed release. --abi x86_64 builds for emulators.
--trial --test-key builds a private, non-commercial preview from prepared local assets.
"""
import argparse
import hashlib
import os
from pathlib import Path
import re
import secrets
import shutil
import struct
import subprocess
import tempfile
from urllib.request import Request, urlopen
import zipfile
import zlib

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / ".cache/android"
TEMPLATE = CACHE / "android_release.apk"
APP_ID = "io.redline.midnightrush"
APP_NAME = "REDLINE: Midnight Rush"
TRIAL_ID = APP_ID + ".preview"
TRIAL_NAME = "REDLINE Preview"
GODOT_VERSION = "4.8.stable.official.6b1d9928d"
BUILD_TOOLS = "36.1.0"
VERSION = re.search(r'^config/version="([0-9]+\.[0-9]+\.[0-9]+)"$', (ROOT / "project.godot").read_text(), re.M)[1]
CODE = sum(int(part) * scale for part, scale in zip(VERSION.split("."), (10000, 100, 1)))
# One member of the official 1.35 GB template archive: its deflated bytes, then the file itself.
SOURCE = "https://github.com/godotengine/godot-builds/releases/download/4.8-stable/Godot_v4.8-stable_export_templates.tpz"
MEMBER = (120123663, 222186133)
SHA256 = "6318a9e7dc145a42da13f5223402efc3012dac2bafab33844ffcf4b876e34e48"


def obtain_template():
    if TEMPLATE.is_file() and hashlib.sha256(TEMPLATE.read_bytes()).hexdigest() == SHA256:
        return
    print("Fetching the Android template from GitHub releases...", flush=True)
    CACHE.mkdir(parents=True, exist_ok=True)
    with urlopen(Request(SOURCE, headers={"Range": "bytes=%d-%d" % MEMBER}), timeout=300) as response:
        if response.status != 206:
            raise SystemExit("The release host did not honor the ZIP range request.")
        data = zlib.decompress(response.read(), -zlib.MAX_WBITS)
    if hashlib.sha256(data).hexdigest() != SHA256:
        raise SystemExit("SHA-256 mismatch for the Android template.")
    TEMPLATE.write_bytes(data)


def find_sdk():
    for place in (os.environ.get("ANDROID_HOME"), os.environ.get("ANDROID_SDK_ROOT"), "/usr/lib/android-sdk"):
        if place and list(Path(place).glob("build-tools/*/apksigner")) and (Path(place) / "platform-tools/adb").exists():
            return Path(place)
    raise SystemExit("No Android SDK found. Set ANDROID_HOME, or install apksigner, zipalign, aapt and adb.")


def find_java():
    if os.environ.get("JAVA_HOME"):
        return Path(os.environ["JAVA_HOME"])
    java = shutil.which("java")
    if not java:
        raise SystemExit("A JDK is required.")
    return Path(java).resolve().parents[1]


def signing(work, java, test_key):
    if not test_key:
        path = os.environ.get("REDLINE_KEYSTORE", "")
        password = os.environ.get("REDLINE_KEYSTORE_PASSWORD", "")
        if not path or not password:
            raise SystemExit("Set REDLINE_KEYSTORE and REDLINE_KEYSTORE_PASSWORD, or use --test-key.")
        path = Path(path).resolve(strict=True)
        if path.is_relative_to(ROOT):
            raise SystemExit("Keep the keystore outside the repository.")
        return path, password, os.environ.get("REDLINE_KEYSTORE_USER", "redline")
    path, password = work / "test.p12", secrets.token_urlsafe(24)
    subprocess.run([java / "bin/keytool", "-genkeypair", "-keystore", path, "-storetype", "PKCS12", "-alias", "redline",
                    "-keyalg", "RSA", "-keysize", "2048", "-validity", "30", "-dname", "CN=REDLINE test build",
                    "-storepass:env", "STOREPASS"], env=os.environ | {"STOREPASS": password}, check=True, capture_output=True)
    return path, password, "redline"


def build(abi, test_key, verbose, trial=False):
    if trial and not test_key:
        raise SystemExit("The private --trial build requires --test-key. Release signing is disabled for previews.")
    obtain_template()
    sdk, java = find_sdk(), find_java()
    editor = shutil.which(os.environ.get("GODOT", "godot"))
    if not editor or subprocess.check_output([editor, "--version"], text=True).strip() != GODOT_VERSION:
        raise SystemExit(f"Set GODOT to the path of Godot {GODOT_VERSION}.")
    name = f"redline-midnight-rush-{VERSION}-android-{'arm64' if abi == 'arm64-v8a' else abi}{'-verbose' if verbose else ''}.apk"
    if trial:
        name = "private-trial-" + name  # Keep out of the release workflow's redline-* glob.
    dist = ROOT / "dist"
    dist.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="redline-android-") as temp:
        work = Path(temp)
        source, home = work / "source", work / "home"
        ignore = shutil.ignore_patterns(".*", "tests", "scripts", "linux", "server", "docs", "dist", "build", "out", "*.uid", "*.import",
                                        "*.pck", "*.apk", "*.AppImage", "*.log", "*.tmp", "*.save", "*.pem", "*.key", "*.p12", "*.keystore")
        shutil.copytree(ROOT, source, ignore=ignore)
        if (source / "trial").exists() or "res://trial/" in (source / "vehicles/extra.gd").read_text():
            raise SystemExit("Remove private trial assets from the source project before building.")
        if trial:
            from trial import install_trial
            try:
                install_trial(source)
            except FileNotFoundError as error:
                raise SystemExit(f"Missing private preview asset: {error.filename}") from error
        (source / ".cache/android").mkdir(parents=True)
        shutil.copy(TEMPLATE, source / ".cache/android/")
        presets = source / "export_presets.cfg"
        text = presets.read_text()
        head, android = text.split("[preset.2]", 1)
        for option in ("arm64-v8a", "x86_64"):
            android = re.sub(rf"(?m)^architectures/{option}=.*$", f"architectures/{option}={str(option == abi).lower()}", android)
        android = re.sub(r"(?m)^version/code=.*$", f"version/code={CODE}", android)
        android = re.sub(r"(?m)^version/name=.*$", f'version/name="{VERSION}"', android)
        if trial:
            android = re.sub(r"(?m)^package/unique_name=.*$", f'package/unique_name="{TRIAL_ID}"', android)
            android = re.sub(r"(?m)^package/name=.*$", f'package/name="{TRIAL_NAME}"', android)
            android = re.sub(r"(?m)^include_filter=.*$", 'include_filter="trial/CREDITS.txt,fonts/*/OFL.txt"', android)
        if verbose:
            android += 'command_line/extra_args="--verbose"\n'
        presets.write_text(head + "[preset.2]" + android)
        # Godot insists on one version of the build tools; any recent apksigner signs just as well.
        tools = sorted(sdk.glob("build-tools/*/apksigner"))[-1].parent
        kit = work / "sdk"
        (kit / "build-tools").mkdir(parents=True)
        (kit / "build-tools" / BUILD_TOOLS).symlink_to(tools)
        (kit / "platform-tools").symlink_to(sdk / "platform-tools")
        for unused in ("platforms/android-36", "cmdline-tools/latest", "ndk/29.0.14206865", "cmake/3.10.2.4988404"):
            (kit / unused).mkdir(parents=True) # looked for, but only used by Gradle builds
        settings = home / "config/godot"
        settings.mkdir(parents=True)
        (settings / "editor_settings-4.8.tres").write_text(
            '[gd_resource type="EditorSettings" format=3]\n\n[resource]\n'
            f'export/android/android_sdk_path = "{kit}"\nexport/android/java_sdk_path = "{java}"\n')
        store, password, user = signing(work, java, test_key)
        trial_signer = None
        if trial:
            cert = subprocess.check_output([java / "bin/keytool", "-exportcert", "-keystore", store, "-alias", user,
                                            "-storepass:env", "STOREPASS"], env=os.environ | {"STOREPASS": password})
            trial_signer = hashlib.sha256(cert).hexdigest()
        env = os.environ | {"HOME": str(home), "XDG_CONFIG_HOME": str(home / "config"), "XDG_DATA_HOME": str(home / "data"),
                            "XDG_CACHE_HOME": str(home / "cache"), "GODOT_ANDROID_KEYSTORE_RELEASE_PATH": str(store),
                            "GODOT_ANDROID_KEYSTORE_RELEASE_USER": user, "GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD": password}
        env.pop("REDLINE_KEYSTORE_PASSWORD", None)
        target = work / name
        print(f"Importing and exporting {name} with Godot 4.8...", flush=True)
        for args in (["--import"], ["--export-release", "Android", target]):
            result = subprocess.run([editor, "--headless", "--audio-driver", "Dummy", "--path", source, *args], env=env,
                                    stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            output = result.stdout.replace(password, "***")
            if result.returncode or "ERROR:" in output:
                raise SystemExit(output + f"\nGodot failed during {args[0]}.")
        check(target, abi, sdk, java, source, trial_signer)
        shutil.copy(target, dist / name)
    print(dist / name)


def check_assets(archive, source, trial):
    """Verify the installed resources, including Godot's imported thumbnail sheet."""
    files = sorted(n for n in archive.namelist() if n.startswith("assets/trial/"))
    if trial:
        scenes = sorted((source / "trial").glob("*.scn"))
        expected = [source / "trial/CREDITS.txt", *scenes]
        if len(scenes) != 12 or files != sorted(f"assets/trial/{p.name}" for p in expected):
            raise SystemExit("The preview needs exactly 12 native scenes and trial/CREDITS.txt.")
        for path in expected:
            data = archive.read(f"assets/trial/{path.name}")
            if data != path.read_bytes():
                raise SystemExit(f"Missing or altered preview content: {path.name}")
            if path.name == "CREDITS.txt" and data.count(b"https://creativecommons.org/licenses/") != 3:
                raise SystemExit("Expected one attribution with a license link per private vehicle.")
            if path.suffix == ".scn" and data[:4] not in (b"RSCC", b"RSRC"):
                raise SystemExit(f"Not a native Godot scene: {path.name}")
    elif files:
        raise SystemExit(f"Private trial files in a normal APK: {files}")

    # Six 256x128 tiles per row: 18 public cars, or 21 in the private preview.
    textures = list((source / ".godot/imported").glob("cars.webp-*.ctex"))
    if len(textures) != 1:
        raise SystemExit("Expected exactly one imported car thumbnail atlas.")
    texture = textures[0].relative_to(source).as_posix()
    try:
        remap = archive.read("assets/ui/cars.webp.import")
        data = archive.read(f"assets/{texture}")
    except KeyError as error:
        raise SystemExit(f"Missing car thumbnail atlas: {error}") from error
    if (f'path="res://{texture}"'.encode() not in remap or data != textures[0].read_bytes()
            or len(data) < 16 or data[:4] != b"GST2" or struct.unpack_from("<II", data, 8) != (1536, 512 if trial else 384)):
        raise SystemExit("Incorrect car thumbnail atlas for this build.")


def check(apk, abi, sdk, java, source, trial_signer):
    """The package is what it claims to be: signed, aligned, landscape, one architecture, no secrets."""
    tools = sorted(sdk.glob("build-tools/*/apksigner"))[-1].parent
    env = os.environ | {"JAVA_HOME": str(java), "PATH": f"{java}/bin:{os.environ['PATH']}"}

    def run(*args):
        result = subprocess.run(args, env=env, capture_output=True, text=True)
        if result.returncode:
            raise SystemExit(result.stdout + result.stderr)
        return result.stdout

    signature = run(tools / "apksigner", "verify", "--verbose", "--print-certs", apk)
    if not re.search(r"v2 scheme.*: true", signature):
        raise SystemExit("The APK has no v2 signature.\n" + signature)
    trial = trial_signer is not None
    if trial and re.findall(r"certificate SHA-256 digest: (\S+)", signature) != [trial_signer]:
        raise SystemExit("The private preview must be signed only with this build's test key.")
    align = shutil.which("zipalign") or tools / "zipalign"
    run(align, "-c", "4", apk)
    aapt = shutil.which("aapt") or tools / "aapt"
    badging = run(aapt, "dump", "badging", apk)
    app_id, label = (TRIAL_ID, TRIAL_NAME) if trial else (APP_ID, APP_NAME)
    for expected in (f"package: name='{app_id}'", f"versionCode='{CODE}'", f"versionName='{VERSION}'"):
        if expected not in badging:
            raise SystemExit(f"{expected} is missing.\n{badging}")
    for expected in (f"application-label:'{label}'", f"native-code: '{abi}'"):
        if expected not in badging.splitlines():
            raise SystemExit(f"{expected} is missing.\n{badging}")
    with zipfile.ZipFile(apk) as archive:
        names = archive.namelist()
        bad = [n for n in names if re.search(r"\.(p12|keystore|jks|pem|key)$|/tests/|/scripts/[^/]*\.py", n)]
        if bad:
            raise SystemExit(f"Unwanted files in the APK: {bad}")
        check_assets(archive, source, trial)
    print(f"{label} ({app_id})" + (", private atlas, 12 native scenes and credits" if trial else ""))
    print(f"Signed, aligned, version {VERSION} ({CODE}), {abi}, {apk.stat().st_size / 1e6:.1f} MB")
    print(*re.findall(r"certificate SHA-256 digest: \S+", signature)[:1])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--abi", choices=("arm64-v8a", "x86_64"), default="arm64-v8a")
    parser.add_argument("--test-key", action="store_true")
    parser.add_argument("--trial", action="store_true", help="private non-commercial preview; requires --test-key")
    parser.add_argument("--verbose-log", action="store_true", help="for scripts/check-android.py")
    options = parser.parse_args()
    build(options.abi, options.test_key, options.verbose_log, options.trial)
