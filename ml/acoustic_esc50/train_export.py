#!/usr/bin/env python3
"""Train emergency acoustic 1D-CNN from ESC-50 WAVs (raw 16 kHz PCM) → TFLite.

Local AudioSet folder has CSVs only (no clips). Pretrained YAMNet (AudioSet) stays
primary for scream/gunshot; this ESC-50 companion strengthens glass/siren/horn.
"""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "ml"
OUT.mkdir(parents=True, exist_ok=True)

ESC_ROOT = ROOT / "ESC-50-master" / "ESC-50-master"
AUDIO = ESC_ROOT / "audio"
META = ESC_ROOT / "meta" / "esc50.csv"

LABELS = [
    "Scream",
    "Shout",
    "Glass Break",
    "Gunshot",
    "Vehicle Crash",
    "Siren",
    "Other",
]

MAP = {
    "crying_baby": "Scream",
    "laughing": "Shout",
    "glass_breaking": "Glass Break",
    "fireworks": "Gunshot",
    "car_horn": "Vehicle Crash",
    "siren": "Siren",
    "thunderstorm": "Other",
    "door_wood_knock": "Other",
    "engine": "Other",
    "train": "Other",
    "airplane": "Other",
    "helicopter": "Other",
    "chainsaw": "Other",
    "hand_saw": "Other",
    "vacuum_cleaner": "Other",
    "washing_machine": "Other",
    "rain": "Other",
    "sea_waves": "Other",
    "wind": "Other",
    "water_drops": "Other",
    "pouring_water": "Other",
    "footsteps": "Other",
    "clapping": "Other",
    "coughing": "Other",
    "sneezing": "Other",
    "breathing": "Other",
    "snoring": "Other",
    "dog": "Other",
    "cat": "Other",
    "chirping_birds": "Other",
    "crickets": "Other",
    "crow": "Other",
    "insects": "Other",
    "church_bells": "Other",
    "clock_alarm": "Other",
    "clock_tick": "Other",
    "keyboard_typing": "Other",
    "mouse_click": "Other",
    "can_opening": "Other",
    "drinking_sipping": "Other",
    "toilet_flush": "Other",
    "brushing_teeth": "Other",
    "door_wood_creaks": "Other",
    "crackling_fire": "Other",
    "frog": "Other",
    "hen": "Other",
    "pig": "Other",
    "rooster": "Other",
    "sheep": "Other",
}

SR = 16000
SAMPLES = 16000  # 1 second — matches live hop-friendly windows


def load_wav(path: Path) -> np.ndarray:
    import librosa

    y, _ = librosa.load(path, sr=SR, mono=True)
    if len(y) < SAMPLES:
        y = np.pad(y, (0, SAMPLES - len(y)))
    else:
        mid = len(y) // 2
        y = y[mid - SAMPLES // 2 : mid + SAMPLES // 2]
    return y.astype(np.float32)


def load_dataset():
    import pandas as pd

    df = pd.read_csv(META)
    xs, ys = [], []
    for _, row in df.iterrows():
        cat = str(row["category"])
        label = MAP.get(cat)
        if label is None:
            continue
        path = AUDIO / str(row["filename"])
        if not path.exists():
            continue
        try:
            wav = load_wav(path)
        except Exception as exc:  # noqa: BLE001
            print(f"skip {path.name}: {exc}")
            continue
        xs.append(wav)
        ys.append(LABELS.index(label))
    x = np.stack(xs)[..., None]  # (N, 16000, 1)
    y = np.asarray(ys, dtype=np.int32)
    print(
        "ESC-50 clips:",
        len(x),
        {LABELS[i]: int((y == i).sum()) for i in range(len(LABELS))},
    )
    return x, y


def main() -> None:
    try:
        import tensorflow as tf
    except ImportError as exc:
        raise SystemExit("tensorflow required") from exc

    x, y_idx = load_dataset()
    y = tf.keras.utils.to_categorical(y_idx, len(LABELS))

    model = tf.keras.Sequential(
        [
            tf.keras.Input(shape=(SAMPLES, 1)),
            tf.keras.layers.Conv1D(16, 64, strides=4, activation="relu"),
            tf.keras.layers.MaxPool1D(4),
            tf.keras.layers.Conv1D(32, 16, strides=2, activation="relu"),
            tf.keras.layers.MaxPool1D(4),
            tf.keras.layers.Conv1D(32, 8, activation="relu"),
            tf.keras.layers.GlobalAveragePooling1D(),
            tf.keras.layers.Dense(64, activation="relu"),
            tf.keras.layers.Dense(len(LABELS), activation="softmax"),
        ]
    )
    model.compile(optimizer="adam", loss="categorical_crossentropy", metrics=["accuracy"])
    model.fit(x, y, epochs=10, batch_size=16, validation_split=0.15, verbose=1)

    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    path = OUT / "acoustic_esc50.tflite"
    path.write_bytes(converter.convert())
    (OUT / "acoustic_esc50_labels.json").write_text(
        json.dumps(
            {
                "labels": LABELS,
                "source": "ESC-50",
                "sample_rate": SR,
                "samples": SAMPLES,
                "note": "Companion to YAMNet (AudioSet). AudioSet WAVs were not present locally.",
            },
            indent=2,
        ),
        encoding="utf-8",
    )
    print(f"Wrote {path} ({path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
