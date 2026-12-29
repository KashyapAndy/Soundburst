"""Check App Store listing fields in listing.md against Apple's character limits.

Usage: python3 AppStore/check_lengths.py
"""
import pathlib
import re
import sys

LIMITS = {
    "Name": 30,
    "Subtitle": 30,
    "Promotional text": 170,
    "Description": 4000,
    "What's New": 4000,
    "Keywords": 100,
    "App Review notes": 4000,
}

text = pathlib.Path(__file__).with_name("listing.md").read_text(encoding="utf-8")
sections = re.split(r"^## ", text, flags=re.MULTILINE)[1:]
failed = False
for section in sections:
    header, _, body = section.partition("\n")
    name = re.sub(r"\s*\[\d+\]\s*$", "", header).strip()
    if name not in LIMITS:
        continue
    value = body.strip()
    limit = LIMITS[name]
    status = "ok" if len(value) <= limit else "TOO LONG"
    failed |= len(value) > limit
    print(f"{name:18} {len(value):5} / {limit:<5} {status}")
sys.exit(1 if failed else 0)
