#!/usr/bin/env python3
"""Test 1: add or remove one custom Aerials catalog entry. Touches only our own UUIDs.
Usage: test1.py add <clip.mov> <thumb.png> | test1.py remove
Prefix with --slot 2 to manage a second, separate entry.
Back up entries.json first; restart WallpaperAgent and WallpaperAerialsExtension afterwards.
"""
import json, os, shutil, sys
from pathlib import Path

SLOT = 1
if sys.argv[1:2] == ["--slot"]:
    SLOT = int(sys.argv[2])
    del sys.argv[1:3]
assert SLOT in (1, 2)
ASSET, CATEGORY, SUBCATEGORY = (f"7E57000{SLOT}-0000-4000-8000-0000000000{n}" for n in ("10", "01", "02"))
NAME = {1: "Test 1 Pattern", 2: "Test B Fractal"}[SLOT]

root = Path.home() / "Library/Application Support/com.apple.wallpaper/aerials"
manifest = root / "manifest/entries.json"
video = root / "videos" / f"{ASSET}.mov"
thumb = root / "thumbnails" / f"{ASSET}.png"

action = sys.argv[1]
data = json.loads(manifest.read_text())
others = lambda key, ident: [x for x in data[key] if x["id"] != ident]
before = (others("assets", ASSET), others("categories", CATEGORY))
data["assets"], data["categories"] = list(before[0]), list(before[1])

if action == "add":
    video.unlink(missing_ok=True)  # never write through a link into another video
    shutil.copyfile(sys.argv[2], video)
    shutil.copyfile(sys.argv[3], thumb)
    common = {"localizedDescriptionKey": NAME, "localizedNameKey": NAME, "preferredOrder": 0,
              "previewImage": thumb.as_uri(), "representativeAssetID": ASSET}
    data["categories"].append({"id": CATEGORY, **common,
                               "subcategories": [{"id": SUBCATEGORY, **common}]})
    data["assets"].append({
        "id": ASSET, "accessibilityLabel": NAME, "localizedNameKey": NAME,
        "categories": [CATEGORY], "subcategories": [SUBCATEGORY],
        "includeInShuffle": False, "showInTopLevel": True, "preferredOrder": 0,
        "pointsOfInterest": {"0": f"TEST{SLOT}_0"}, "shotID": f"TEST{SLOT}",
        "previewImage": thumb.as_uri(), "url-4K-SDR-240FPS": video.as_uri()})
elif action != "remove":
    sys.exit(__doc__)

tmp = manifest.with_suffix(".json.tmp")
tmp.write_text(json.dumps(data, indent=2))
os.replace(tmp, manifest)
if action == "remove":
    video.unlink(missing_ok=True)
    thumb.unlink(missing_ok=True)

after = json.loads(manifest.read_text())
assert [x for x in after["assets"] if x["id"] != ASSET] == before[0]
assert [x for x in after["categories"] if x["id"] != CATEGORY] == before[1]
print(f"{action} ok: {len(after['assets'])} assets, {len(after['categories'])} categories")
