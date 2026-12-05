#!/usr/bin/env python3
"""Synchronise Verba/Localizable.xcstrings with the strings used in code.

xcodebuild extracts localizable strings into *.stringsdata files but (unlike
the Xcode IDE) does not update the String Catalog. This script collects the
keys from the latest Debug build, adds the German translations from
Scripts/translations_de.json and rewrites the catalog.

Usage: Scripts/sync_strings.py   (after building the Verba scheme in Debug)
"""
import glob
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "Verba", "Localizable.xcstrings")
TRANSLATIONS = os.path.join(ROOT, "Scripts", "translations_de.json")

pattern = os.path.expanduser(
    "~/Library/Developer/Xcode/DerivedData/Verba-*/Build/Intermediates.noindex/"
    "Verba.build/Debug/Verba.build/Objects-normal/*/*.stringsdata"
)
keys = {}
for path in glob.glob(pattern):
    with open(path) as f:
        data = json.load(f)
    for entry in data.get("tables", {}).get("Localizable", []):
        keys.setdefault(entry["key"], entry.get("comment", ""))

with open(TRANSLATIONS) as f:
    german = json.load(f)

strings = {}
missing = []
for key in sorted(k for k in keys if k):
    entry = {}
    if keys[key]:
        entry["comment"] = keys[key]
    translation = german.get(key)
    if translation is None:
        missing.append(key)
    else:
        entry["localizations"] = {
            "de": {"stringUnit": {"state": "translated", "value": translation}}
        }
    strings[key] = entry

catalog = {"sourceLanguage": "en", "strings": strings, "version": "1.0"}
with open(CATALOG, "w") as f:
    json.dump(catalog, f, ensure_ascii=False, indent=2, sort_keys=True)
    f.write("\n")

print(f"{len(strings)} strings, {len(missing)} without German translation")
for key in missing:
    print("  missing:", json.dumps(key, ensure_ascii=False))
unused = sorted(set(german) - set(keys))
for key in unused:
    print("  unused translation:", json.dumps(key, ensure_ascii=False))
sys.exit(1 if missing else 0)
