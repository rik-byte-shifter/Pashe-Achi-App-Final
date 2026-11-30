#!/usr/bin/env python3
"""Download quantized YAMNet TFLite + AudioSet class map into assets/ml/."""

from __future__ import annotations

import csv
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "ml"
OUT.mkdir(parents=True, exist_ok=True)

# TensorFlow Hub / Google-hosted YAMNet TFLite (dynamic range quantized).
YAMNET_URLS = [
    "https://storage.googleapis.com/audioset/yamnet/yamnet.tflite",
    "https://tfhub.dev/google/lite-model/yamnet/classification/tflite/1?lite-format=tflite",
]

CLASS_MAP_URL = (
    "https://raw.githubusercontent.com/tensorflow/models/master/"
    "research/audioset/yamnet/yamnet_class_map.csv"
)


def download(url: str, dest: Path) -> bool:
    print(f"GET {url}")
    try:
        urllib.request.urlretrieve(url, dest)
        print(f"Wrote {dest} ({dest.stat().st_size} bytes)")
        return dest.stat().st_size > 1000
    except Exception as exc:  # noqa: BLE001
        print(f"Failed: {exc}")
        return False


def main() -> None:
    model_path = OUT / "yamnet.tflite"
    ok = False
    for url in YAMNET_URLS:
        if download(url, model_path):
            ok = True
            break
    if not ok:
        print("WARNING: could not download yamnet.tflite — acoustic path uses heuristics.")

    map_path = OUT / "yamnet_class_map.csv"
    if not download(CLASS_MAP_URL, map_path):
        # Minimal emergency-relevant stub so the Dart loader can index aliases.
        rows = [
            ("index", "mid", "display_name"),
            ("0", "/m/01jg1z", "Screaming"),
            ("1", "/m/07p6w8y", "Shout"),
            ("2", "/m/07qjznt", "Yell"),
            ("3", "/m/07pp_mv", "Glass"),
            ("4", "/m/032s66", "Gunshot, gunfire"),
            ("5", "/m/07r04", "Siren"),
            ("6", "/m/07q2zpw", "Smash, crash"),
            ("7", "/t/dd00134", "Car crashing"),
        ]
        with map_path.open("w", newline="", encoding="utf-8") as f:
            writer = csv.writer(f)
            writer.writerows(rows)
        print(f"Wrote stub class map {map_path}")


if __name__ == "__main__":
    main()
