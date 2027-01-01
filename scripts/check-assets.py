#!/usr/bin/env python3
"""Compare vehicles/models/ with the licence records in docs/assets.json.

Fails when a file has no record, a record lacks proof, or a file changed without
--write, which records the sha256 of each file after scripts/pack-cars.gd ran.
"""
import hashlib
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST = ROOT / "docs/assets.json"
NEEDED = ("title", "author", "owner", "url", "page", "commit", "sha256", "licence", "licence_url", "licence_source", "evidence", "covers", "redistribution", "attribution", "changes")
ALLOWED = {"CC0-1.0", "CC-BY-4.0", "MIT"}


def main():
    manifest = json.loads(MANIFEST.read_text())
    problems, covered = [], set()
    credits = (ROOT / "ASSET_CREDITS.md").read_text()
    for entry in manifest["used"]:
        problems += [f"{entry['id']}: no {key}" for key in NEEDED if not entry.get(key)]
        if entry["licence"] not in ALLOWED:
            problems.append(f"{entry['id']}: {entry['licence']} does not allow public redistribution")
        if entry["licence_source"] not in credits:
            problems.append(f"{entry['id']}: missing from ASSET_CREDITS.md")
        files = {}
        for folder in entry["outputs"]:
            place = ROOT / folder
            for path in [place] if place.is_file() else sorted(place.rglob("*")):
                if path.is_file() and path.suffix != ".import":
                    files[path.relative_to(ROOT).as_posix()] = hashlib.sha256(path.read_bytes()).hexdigest()
        if "--write" in sys.argv:
            entry["files"] = files
        elif entry.get("files") != files:
            problems.append(f"{entry['id']}: its files are not the recorded ones")
        covered.update(files)
    for path in sorted((ROOT / "vehicles/models").rglob("*")):
        if path.is_file() and path.suffix != ".import" and path.relative_to(ROOT).as_posix() not in covered:
            problems.append(f"{path.relative_to(ROOT)}: no licence record")
    if "--write" in sys.argv:
        MANIFEST.write_text(json.dumps(manifest, indent="\t", ensure_ascii=False) + "\n")
    print("\n".join(problems) if problems else f"ok  {len(covered)} files from {len(manifest['used'])} licensed models")
    sys.exit(bool(problems))


main()
