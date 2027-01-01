#!/usr/bin/env python3
"""Look after the Android release key on this computer.

  release-key.py status            is there a key, and is it the one the repository names?
  release-key.py run -- COMMAND    run one command that may sign with the key
  release-key.py create            make the first key; refuses if there is any key already

The key lives outside the repository, in REDLINE_KEY_HOME (default ~/.local/share/alpha-go-release):
  release.p12   the PKCS12 keystore
  password      its password, one line
The folder must have mode 0700 and both files 0600. Losing them means that no update can ever be
installed over a published version, so keep a private backup. Nothing here replaces or deletes a
key, and no secret is printed or put on a command line.
"""
import os
from pathlib import Path
import secrets
import shutil
import stat
import subprocess
import sys
import tempfile

from signing import ROOT, VARIABLES, committed, fingerprint, keytool, require_release

DEFAULT = Path("~/.local/share/alpha-go-release").expanduser()
HOME = Path(os.environ.get("REDLINE_KEY_HOME") or DEFAULT).expanduser().absolute()
STORE, PASSWORD = "release.p12", "password"


def private(path, mode, kind):
    """Only the user may own or read it, and it is no symbolic link."""
    info = path.lstat()
    if not kind(info.st_mode) or info.st_uid != os.getuid() or stat.S_IMODE(info.st_mode) != mode:
        raise SystemExit(f"{path} must be yours, no link, and have mode {mode:04o}.")


def outside():
    if HOME.resolve().is_relative_to(ROOT):
        raise SystemExit("Keep the key outside the repository.")


def load():
    """The keystore's path and its password."""
    outside()
    for name in (HOME, HOME / STORE, HOME / PASSWORD):
        if not os.path.lexists(name):
            raise SystemExit(f"No release key: {name} does not exist.")
    private(HOME, 0o700, stat.S_ISDIR)
    private(HOME / STORE, 0o600, stat.S_ISREG)
    private(HOME / PASSWORD, 0o600, stat.S_ISREG)
    password = (HOME / PASSWORD).read_text().removesuffix("\n")
    if not password or "\n" in password:
        raise SystemExit(f"{HOME / PASSWORD} must hold exactly one line.")
    return HOME / STORE, password


def status():
    alias, expected = committed()
    print("Release certificate:", expected or "not recorded yet", flush=True)
    store, password = load()
    found = fingerprint(store, password, alias)
    print("Keystore:           ", store)
    print("Its certificate:    ", found)
    print("Match:              ", "yes" if found == expected else "NO")
    return int(found != expected)


def run(command):
    store, password = load()
    alias = committed()[0]
    require_release(store, password, alias)
    env = os.environ | dict(zip(VARIABLES, (str(store), alias, password)))
    try:
        code = subprocess.run(command, env=env).returncode
    except OSError as error:
        raise SystemExit(f"{command[0]}: {error.strerror}") from None
    return code if code >= 0 else 128 - code


def create():
    alias, expected = committed()
    if expected:
        raise SystemExit("The repository already names a release certificate. A new key could not update that app.")
    if os.environ.get("REDLINE_KEYSTORE"):
        raise SystemExit("REDLINE_KEYSTORE already names a key.")
    outside()
    for place in (HOME, DEFAULT):
        if place.is_symlink() or place.exists() and (not place.is_dir() or any(place.iterdir())):
            raise SystemExit(f"{place} is not empty. Nothing was changed.")
    os.umask(0o077)
    HOME.parent.mkdir(parents=True, exist_ok=True)
    # Everything is made beside the final place and moved there in one step. The move fails,
    # rather than replaces anything, if a key has appeared there meanwhile.
    work = Path(tempfile.mkdtemp(prefix=".alpha-go-key-", dir=HOME.parent))
    try:
        password = secrets.token_urlsafe(48)
        (work / PASSWORD).write_text(password + "\n")
        keytool(password, "-genkeypair", "-keystore", work / STORE, "-storetype", "PKCS12", "-alias", alias,
                "-keyalg", "RSA", "-keysize", "4096", "-validity", "10000", "-dname", "CN=Alpha Go Team")
        for name in (STORE, PASSWORD):
            (work / name).chmod(0o600)
        found = fingerprint(work / STORE, password, alias)
        work.rename(HOME)
    finally:
        shutil.rmtree(work, ignore_errors=True)  # Already gone after the move.
    print("SHA-256: ", found)
    print("Keystore:", HOME / STORE)
    print("Password:", HOME / PASSWORD)
    return 0


if __name__ == "__main__":
    match sys.argv[1:]:
        case ["status"]:
            sys.exit(status())
        case ["create"]:
            sys.exit(create())
        case ["run", "--", _, *_]:
            sys.exit(run(sys.argv[3:]))
        case ["-h" | "--help"]:
            print(__doc__)
        case _:
            sys.exit(__doc__)
