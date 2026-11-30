#!/usr/bin/env python3
"""Train 1D-CNN HAR/crash model from UCI HAPT + SisFall + AAL waist phone streams."""

from __future__ import annotations

import json
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "ml"
OUT.mkdir(parents=True, exist_ok=True)

UCI = ROOT / "ml" / "stealth_gesture" / "datasets" / "uci_hapt"
SISFALL = ROOT / "ml" / "stealth_gesture" / "datasets" / "sisfall" / "SisFall_dataset"
AAL = (
    ROOT
    / "smartphone+dataset+for+human+activity+recognition+har+in+ambient+assisted+living+aal"
    / "dataset_uci"
)

LABELS = [
    "Walking",
    "Running",
    "Stairs",
    "Hard Fall",
    "High-G Vehicle Impact",
    "User Pursued/Running",
]
WIN = 100
FEAT = 6


def windows_from_six(six: np.ndarray, label: int, hop: int = 50):
    out_x, out_y = [], []
    if len(six) < WIN:
        return out_x, out_y
    # Normalize like the app: acc/9.81, gyro/5
    six = six.copy()
    six[:, :3] = six[:, :3] / 9.81
    six[:, 3:] = six[:, 3:] / 5.0
    for i in range(0, len(six) - WIN + 1, hop):
        out_x.append(six[i : i + WIN].astype(np.float32))
        out_y.append(label)
    return out_x, out_y


def load_uci_hapt():
    raw_root = UCI
    if not (raw_root / "RawData").exists():
        found = list(raw_root.rglob("RawData"))
        if not found:
            print("UCI HAPT RawData missing")
            return [], []
        raw_root = found[0].parent
    raw = raw_root / "RawData"
    labels = np.loadtxt(raw / "labels.txt", dtype=int)
    xs, ys = [], []
    # HAPT activity ids: 1 walk, 2 walk up, 3 walk down, 4 sit, 5 stand, 6 lay,
    # 7 stand-to-sit ... 12, plus some jogging variants in extended sets.
    map_act = {
        1: 0,  # Walking
        2: 2,  # Stairs
        3: 2,  # Stairs
        4: 0,
        5: 0,
        6: 0,
    }
    per_user = {}
    for row in labels:
        exp, user, activity, start, end = map(int, row)
        if activity not in map_act:
            continue
        per_user[user] = per_user.get(user, 0)
        if per_user[user] >= 60:
            continue
        acc_path = raw / f"acc_exp{exp:02d}_user{user:02d}.txt"
        gyro_path = raw / f"gyro_exp{exp:02d}_user{user:02d}.txt"
        if not acc_path.exists() or not gyro_path.exists():
            continue
        acc = np.loadtxt(acc_path)  # g
        gyro = np.loadtxt(gyro_path)
        a = acc[start - 1 : end] * 9.81
        g = gyro[start - 1 : end]
        n = min(len(a), len(g))
        if n < WIN:
            continue
        six = np.column_stack([a[:n], g[:n]])
        wx, wy = windows_from_six(six, map_act[activity], hop=75)
        xs.extend(wx)
        ys.extend(wy)
        per_user[user] += 1
    print(f"UCI HAPT windows: {len(xs)}")
    return xs, ys


def load_sisfall_falls():
    if not SISFALL.exists():
        print("SisFall missing")
        return [], []
    xs, ys = [], []
    # Fall trial codes commonly start with F
    files = list(SISFALL.rglob("*.txt")) + list(SISFALL.rglob("*.dat")) + list(SISFALL.rglob("*.csv"))
    count = 0
    for path in files:
        name = path.name.upper()
        if not name.startswith("F") and "FALL" not in name:
            # Also accept D01.. style daily; skip non-falls for crash class focus
            if not any(tag in name for tag in ["F01", "F02", "F03", "F04", "F05", "F06", "F07", "F08", "F09", "F10", "F11", "F12", "F13", "F14", "F15"]):
                continue
        try:
            raw = np.genfromtxt(path, delimiter=",")
            if raw.ndim == 1:
                raw = np.genfromtxt(path, delimiter=" ")
            if raw.ndim != 2 or raw.shape[1] < 3:
                continue
            # SisFall often has 9 columns (2 acc + gyro). Use first 3 as acc, next 3 gyro if present.
            acc = raw[:, :3].astype(np.float64)
            if raw.shape[1] >= 6:
                gyro = raw[:, 3:6].astype(np.float64)
            else:
                gyro = np.zeros_like(acc)
            # Many SisFall files are in g already for ADXL.
            if np.nanmax(np.abs(acc)) < 20:
                acc = acc * 9.81
            six = np.column_stack([acc, gyro])
            six = six[np.isfinite(six).all(axis=1)]
            wx, wy = windows_from_six(six, 3, hop=50)  # Hard Fall
            xs.extend(wx[:8])
            ys.extend(wy[:8])
            count += 1
            if count >= 400:
                break
        except Exception:
            continue
    print(f"SisFall fall windows: {len(xs)} from {count} files")
    return xs, ys


def load_aal_streams():
    """Waist phone continuous streams — carve walking / stairs windows."""
    if not (AAL / "final_acc_train.txt").exists():
        return [], []
    acc = np.loadtxt(AAL / "final_acc_train.txt", delimiter=",")
    gyro = np.loadtxt(AAL / "final_gyro_train.txt", delimiter=",")
    n = min(len(acc), len(gyro))
    six = np.column_stack([acc[:n], gyro[:n]])
    # Heuristic activity split by magnitude variance chunks.
    xs, ys = [], []
    chunk = 250
    for i in range(0, n - chunk, chunk):
        part = six[i : i + chunk]
        mag = np.linalg.norm(part[:, :3], axis=1)
        std = float(np.std(mag))
        mean = float(np.mean(mag))
        if std < 0.8:
            label = 0  # Walking / calm
        elif std < 2.0:
            label = 2  # Stairs-ish
        else:
            label = 5  # pursued / vigorous
        wx, wy = windows_from_six(part, label, hop=100)
        xs.extend(wx[:2])
        ys.extend(wy[:2])
    print(f"AAL windows: {len(xs)}")
    return xs, ys


def synthesize_crash(n: int = 400):
    xs, ys = [], []
    for _ in range(n):
        base = np.ones((WIN, FEAT), dtype=np.float32)
        base[:, 2] = 1.0
        hit = np.random.randint(30, 70)
        peak = 3.0 + np.random.rand() * 2.5
        base[hit : hit + 6] = [
            peak * np.random.randn(),
            peak * np.random.randn(),
            peak,
            0.8,
            -0.6,
            0.5,
        ]
        base += np.random.normal(0, 0.03, base.shape).astype(np.float32)
        # Already in g-ish units after app scaling expectation: leave as g for acc.
        xs.append(base)
        ys.append(4)  # High-G Vehicle Impact
    # Running / pursued synthetics
    t = np.linspace(0, 2 * np.pi, WIN)
    for _ in range(n // 2):
        run = np.stack(
            [
                0.45 * np.sin(t * 6),
                0.4 * np.cos(t * 6),
                1.3 + 0.4 * np.sin(t * 9),
                0.3 * np.sin(t * 4),
                0.3 * np.cos(t * 4),
                0.15 * np.sin(t * 5),
            ],
            axis=1,
        ).astype(np.float32)
        run += np.random.normal(0, 0.02, run.shape).astype(np.float32)
        xs.append(run)
        ys.append(1 if np.random.rand() < 0.5 else 5)
    return xs, ys


def main() -> None:
    try:
        import tensorflow as tf
    except ImportError as exc:
        raise SystemExit("tensorflow required") from exc

    xs, ys = [], []
    for loader in (load_uci_hapt, load_sisfall_falls, load_aal_streams, synthesize_crash):
        a, b = loader() if loader is not synthesize_crash else synthesize_crash()
        xs.extend(a)
        ys.extend(b)

    x = np.stack(xs).astype(np.float32)
    y_idx = np.asarray(ys, dtype=np.int32)
    print("HAR class counts:", {LABELS[i]: int((y_idx == i).sum()) for i in range(len(LABELS))})
    y = tf.keras.utils.to_categorical(y_idx, len(LABELS))

    # Shuffle
    idx = np.random.permutation(len(x))
    x, y = x[idx], y[idx]

    model = tf.keras.Sequential(
        [
            tf.keras.Input(shape=(WIN, FEAT)),
            tf.keras.layers.Conv1D(32, 5, activation="relu"),
            tf.keras.layers.Conv1D(32, 3, activation="relu"),
            tf.keras.layers.GlobalAveragePooling1D(),
            tf.keras.layers.Dense(64, activation="relu"),
            tf.keras.layers.Dense(len(LABELS), activation="softmax"),
        ]
    )
    model.compile(optimizer="adam", loss="categorical_crossentropy", metrics=["accuracy"])
    model.fit(x, y, epochs=8, batch_size=64, validation_split=0.1, verbose=1)

    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    path = OUT / "har_crash.tflite"
    path.write_bytes(converter.convert())
    (OUT / "har_crash_labels.json").write_text(
        json.dumps(
            {
                "labels": LABELS,
                "sources": ["UCI HAPT", "SisFall", "AAL waist phone", "synthetic crash"],
            },
            indent=2,
        ),
        encoding="utf-8",
    )
    print(f"Wrote {path} ({path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
