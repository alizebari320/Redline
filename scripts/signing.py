"""The release certificate: which key may sign Alpha Go, shared by build-android.py and release-key.py.

scripts/release-certificate.json holds the alias and the SHA-256 of the public certificate. Both are
public. Passwords travel only in the environment of a child process, never on a command line.
"""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]
CERTIFICATE = ROOT / "scripts/release-certificate.json"
VARIABLES = ("REDLINE_KEYSTORE", "REDLINE_KEYSTORE_USER", "REDLINE_KEYSTORE_PASSWORD")


def find_java():
    if os.environ.get("JAVA_HOME"):
        return Path(os.environ["JAVA_HOME"])
    java = shutil.which("java")
    if not java:
        raise SystemExit("A JDK is required.")
    return Path(java).resolve().parents[1]


def committed():
    """Alias and fingerprint from the repository. The fingerprint is empty until a key exists."""
    data = json.loads(CERTIFICATE.read_text())
    alias, sha256 = data["alias"], data["sha256"]
    if not alias or not re.fullmatch(r"([0-9a-f]{64})?", sha256):
        raise SystemExit(f"{CERTIFICATE} needs an alias and 64 lowercase hexadecimal digits.")
    return alias, sha256


def keytool(password, *args):
    """Run keytool with "-storepass:env STOREPASS" and return its output."""
    env = {key: value for key, value in os.environ.items() if key not in VARIABLES}
    result = subprocess.run([find_java() / "bin/keytool", *args, "-storepass:env", "STOREPASS"],
                            env=env | {"STOREPASS": password}, stdin=subprocess.DEVNULL, capture_output=True)
    if result.returncode:
        message = (result.stdout + result.stderr).decode(errors="replace").replace(password, "***").strip()
        raise SystemExit(f"keytool {args[0]} failed.\n{message}")
    return result.stdout


def fingerprint(store, password, alias):
    """SHA-256 of the certificate, as apksigner prints it."""
    return hashlib.sha256(keytool(password, "-exportcert", "-keystore", store, "-alias", alias)).hexdigest()


def require_release(store, password, alias):
    """Stop unless this is the one key that the repository names."""
    expected_alias, expected = committed()
    if not expected:
        raise SystemExit(f"{CERTIFICATE} has no fingerprint yet: release signing is disabled.")
    if alias != expected_alias:
        raise SystemExit(f"The release key has the alias {expected_alias}, not {alias}.")
    found = fingerprint(store, password, alias)
    if found != expected:
        raise SystemExit(f"Wrong signing key. Its certificate is {found}, the release certificate is {expected}.")
    return expected
