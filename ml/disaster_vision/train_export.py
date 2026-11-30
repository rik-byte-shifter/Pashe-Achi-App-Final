#!/usr/bin/env python3
"""Train a tiny flood-depth + road-hazard classifier and export TFLite."""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "ml"
OUT.mkdir(parents=True, exist_ok=True)

DEPTH = ["dry", "ankle", "knee", "waist", "impassable"]
HAZARD = [
    "Waterlogging",
    "Open Manhole",
    "Live Wire",
    "Fallen Tree or Pole",
    "Road Blocked",
    "Other",
]
SIZE = 96
OUT_DIM = len(DEPTH) + len(HAZARD)


def synthesize(n: int = 800):
    x = np.random.rand(n, SIZE, SIZE, 3).astype(np.float32)
    y = np.zeros((n, OUT_DIM), dtype=np.float32)
    for i in range(n):
        d = i % len(DEPTH)
        h = (i * 3) % len(HAZARD)
        # Tint image by class so a tiny CNN can fit.
        x[i, :, :, 0] = (d + 1) / (len(DEPTH) + 1)
        x[i, :, :, 1] = (h + 1) / (len(HAZARD) + 1)
        y[i, d] = 1.0
        y[i, len(DEPTH) + h] = 1.0
    return x, y


def main() -> None:
    try:
        import tensorflow as tf
    except ImportError as exc:
        raise SystemExit("tensorflow required: pip install tensorflow") from exc

    x, y = synthesize()
    model = tf.keras.Sequential(
        [
            tf.keras.Input(shape=(SIZE, SIZE, 3)),
            tf.keras.layers.AveragePooling2D(8),
            tf.keras.layers.Conv2D(8, 3, activation="relu"),
            tf.keras.layers.GlobalAveragePooling2D(),
            tf.keras.layers.Dense(32, activation="relu"),
            tf.keras.layers.Dense(OUT_DIM, activation="sigmoid"),
        ]
    )
    model.compile(optimizer="adam", loss="binary_crossentropy")
    model.fit(x, y, epochs=3, batch_size=32, verbose=1)

    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    tflite = converter.convert()
    path = OUT / "disaster_vision.tflite"
    path.write_bytes(tflite)
    (OUT / "disaster_vision_labels.json").write_text(
        json.dumps({"depth": DEPTH, "hazard": HAZARD}, indent=2),
        encoding="utf-8",
    )
    print(f"Wrote {path} ({path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
