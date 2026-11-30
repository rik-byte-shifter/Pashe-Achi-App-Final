"""Train 3-class gesture.tflite from public-dataset CSVs in data/.

Classes: other, run, fall. No sos_gesture. SOS remains deterministic triple-shake.
"""
from __future__ import annotations

import json
import os
from collections import Counter, defaultdict
from pathlib import Path

import numpy as np
import tensorflow as tf
from sklearn.metrics import classification_report, confusion_matrix, f1_score
from sklearn.model_selection import LeaveOneGroupOut
from sklearn.utils.class_weight import compute_class_weight
from tensorflow import keras
from tensorflow.keras import layers

ROOT = Path(__file__).resolve().parent
DATA = ROOT / "data"
REPORTS = ROOT / "reports"
ASSET = ROOT.parents[1] / "assets" / "ml" / "gesture.tflite"

LABELS = ["other", "run", "fall"]
WIN, STEP = 100, 25
MAX_WINDOWS_PER_FILE = 40
MAX_OTHER_WINDOWS_PER_SUBJECT = 120
LOPO_MAX_FOLDS = 12  # subsample subjects for tractable LOPO
EPOCHS_LOPO = 12
EPOCHS_FINAL = 18
BATCH = 64
SEED = 42

np.random.seed(SEED)
tf.random.set_seed(SEED)


def augment(window: np.ndarray) -> np.ndarray:
    out = window + np.random.normal(0, 0.02, window.shape)
    out = out * np.random.uniform(0.9, 1.1)
    return np.roll(out, np.random.randint(-10, 10), axis=0).astype("float32")


def build_model() -> keras.Model:
    model = keras.Sequential(
        [
            layers.Input((WIN, 6)),
            layers.Conv1D(16, 5, activation="relu"),
            layers.MaxPool1D(2),
            layers.Conv1D(32, 5, activation="relu"),
            layers.GlobalAveragePooling1D(),
            layers.Dense(32, activation="relu"),
            layers.Dropout(0.3),
            layers.Dense(len(LABELS), activation="softmax"),
        ]
    )
    model.compile("adam", "sparse_categorical_crossentropy", metrics=["accuracy"])
    return model


def load_windows() -> tuple[np.ndarray, np.ndarray, np.ndarray]:
    X, y, g = [], [], []
    other_per_subj: dict[str, int] = defaultdict(int)
    files = sorted(DATA.glob("*.csv"))
    for path in files:
        parts = path.stem.split("__")
        if len(parts) < 3:
            continue
        label, person = parts[0], parts[1]
        if label not in LABELS:
            continue
        rows = np.loadtxt(path, delimiter=",", ndmin=2)
        if rows.ndim != 2 or rows.shape[1] < 6 or len(rows) < WIN:
            continue
        rows = rows[:, :6].astype(np.float64)
        rows[:, :3] /= 9.81
        rows[:, 3:] /= 5.0
        starts = list(range(0, len(rows) - WIN + 1, STEP))
        if len(starts) > MAX_WINDOWS_PER_FILE:
            idx = np.linspace(0, len(starts) - 1, MAX_WINDOWS_PER_FILE).astype(int)
            starts = [starts[i] for i in idx]
        for start in starts:
            if label == "other" and other_per_subj[person] >= MAX_OTHER_WINDOWS_PER_SUBJECT:
                break
            X.append(rows[start : start + WIN])
            y.append(LABELS.index(label))
            g.append(person)
            if label == "other":
                other_per_subj[person] += 1
    return np.asarray(X, dtype=np.float32), np.asarray(y), np.asarray(g)


def class_weights(y: np.ndarray) -> dict[int, float]:
    classes = np.unique(y)
    weights = compute_class_weight("balanced", classes=classes, y=y)
    return {int(c): float(w) for c, w in zip(classes, weights)}


def oversample_minority(X: np.ndarray, y: np.ndarray, target_ratio: float = 0.35) -> tuple[np.ndarray, np.ndarray]:
    """Oversample run/fall toward target_ratio of majority class size."""
    counts = Counter(y.tolist())
    maj = max(counts.values())
    parts_x = [X]
    parts_y = [y]
    for cls, count in counts.items():
        if count == 0:
            continue
        want = int(maj * target_ratio) if cls != LABELS.index("other") else count
        if want <= count:
            continue
        need = want - count
        idx = np.where(y == cls)[0]
        pick = np.random.choice(idx, size=need, replace=True)
        parts_x.append(np.array([augment(X[i]) for i in pick], dtype=np.float32))
        parts_y.append(np.full(need, cls, dtype=y.dtype))
    return np.concatenate(parts_x), np.concatenate(parts_y)


def select_lopo_groups(g: np.ndarray, y: np.ndarray) -> list:
    """Prefer subjects that contain fall or run; cap fold count."""
    by = defaultdict(set)
    for person, label in zip(g, y):
        by[person].add(int(label))
    fall_i, run_i = LABELS.index("fall"), LABELS.index("run")
    priority = sorted(
        by.keys(),
        key=lambda p: (fall_i in by[p]) + (run_i in by[p]),
        reverse=True,
    )
    chosen = priority[:LOPO_MAX_FOLDS]
    return chosen


def evaluate_lopo(X: np.ndarray, y: np.ndarray, g: np.ndarray) -> dict:
    chosen = set(select_lopo_groups(g, y))
    mask = np.array([p in chosen for p in g])
    Xc, yc, gc = X[mask], y[mask], g[mask]
    preds, truth = [], []
    fold_reports = []
    logo = LeaveOneGroupOut()
    for fold, (train_idx, test_idx) in enumerate(logo.split(Xc, yc, gc), start=1):
        Xtr, ytr = oversample_minority(Xc[train_idx], yc[train_idx])
        # light augment of minority already done; add mild noise pass on all
        extra = np.array([augment(row) for row in Xtr[::3]], dtype=np.float32)
        Xfit = np.concatenate([Xtr, extra])
        yfit = np.concatenate([ytr, ytr[::3]])
        cw = class_weights(yfit)
        model = build_model()
        model.fit(
            Xfit,
            yfit,
            epochs=EPOCHS_LOPO,
            batch_size=BATCH,
            class_weight=cw,
            verbose=0,
        )
        p = model.predict(Xc[test_idx], verbose=0).argmax(1)
        preds.extend(p.tolist())
        truth.extend(yc[test_idx].tolist())
        fold_reports.append(
            {
                "fold": fold,
                "held_out": str(gc[test_idx][0]),
                "n_test": int(len(test_idx)),
            }
        )
        print(f"LOPO fold {fold}/{len(chosen)} held_out={gc[test_idx][0]} n={len(test_idx)}")

    truth_a = np.array(truth)
    preds_a = np.array(preds)
    report = classification_report(
        truth_a, preds_a, labels=list(range(len(LABELS))), target_names=LABELS, output_dict=True, zero_division=0
    )
    cm = confusion_matrix(truth_a, preds_a, labels=list(range(len(LABELS)))).tolist()
    fall_i = LABELS.index("fall")
    fall_f1 = float(report["fall"]["f1-score"])
    fall_recall = float(report["fall"]["recall"])
    # ADL/other predicted as fall
    other_i = LABELS.index("other")
    other_as_fall = int(cm[other_i][fall_i]) if cm else 0
    other_total = int(sum(cm[other_i])) if cm else 0
    fp_fall_rate = (other_as_fall / other_total) if other_total else 0.0
    return {
        "folds": fold_reports,
        "subjects_eval": sorted(chosen),
        "classification_report": report,
        "confusion_matrix": cm,
        "fall_f1": fall_f1,
        "fall_recall": fall_recall,
        "fp_fall_rate_from_other": fp_fall_rate,
        "macro_f1": float(f1_score(truth_a, preds_a, average="macro", zero_division=0)),
        "window_counts": dict(Counter(truth_a.tolist())),
    }


def gate_ok(metrics: dict) -> tuple[bool, str]:
    """Ship only if fall recall usable and ADL→fall FP not catastrophic."""
    if metrics["fall_recall"] < 0.55:
        return False, f"fall recall {metrics['fall_recall']:.3f} < 0.55"
    if metrics["fall_f1"] < 0.45:
        return False, f"fall F1 {metrics['fall_f1']:.3f} < 0.45"
    if metrics["fp_fall_rate_from_other"] > 0.15:
        return False, f"other→fall FP rate {metrics['fp_fall_rate_from_other']:.3f} > 0.15"
    return True, "gates passed"


def train_final(X: np.ndarray, y: np.ndarray) -> keras.Model:
    Xfit, yfit = oversample_minority(X, y, target_ratio=0.4)
    extra = np.array([augment(row) for row in Xfit[::2]], dtype=np.float32)
    Xall = np.concatenate([Xfit, extra])
    yall = np.concatenate([yfit, yfit[::2]])
    cw = class_weights(yall)
    model = build_model()
    model.fit(Xall, yall, epochs=EPOCHS_FINAL, batch_size=BATCH, class_weight=cw, verbose=1)
    return model


def export_tflite(model: keras.Model) -> Path:
    ASSET.parent.mkdir(parents=True, exist_ok=True)
    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    data = converter.convert()
    ASSET.write_bytes(data)
    return ASSET


def main() -> None:
    REPORTS.mkdir(parents=True, exist_ok=True)
    print("Loading windows...")
    X, y, g = load_windows()
    counts = Counter(y.tolist())
    print(
        "windows",
        {LABELS[k]: v for k, v in sorted(counts.items())},
        "subjects",
        len(set(g.tolist())),
        "shape",
        X.shape,
    )
    if len(X) < 500:
        raise SystemExit("Too few windows; check import")

    print("Running LOPO evaluation...")
    metrics = evaluate_lopo(X, y, g)
    ok, reason = gate_ok(metrics)
    metrics["gate_ok"] = ok
    metrics["gate_reason"] = reason
    metrics["labels"] = LABELS
    metrics["scaling"] = {"acc": "/9.81", "gyro": "/5.0"}
    metrics["window"] = {"win": WIN, "step": STEP}
    (REPORTS / "lopo_metrics.json").write_text(json.dumps(metrics, indent=2), encoding="utf-8")
    print("Confusion matrix (rows=true, cols=pred) labels", LABELS)
    print(np.array(metrics["confusion_matrix"]))
    print(
        f"fall_f1={metrics['fall_f1']:.3f} fall_recall={metrics['fall_recall']:.3f} "
        f"fp_other_to_fall={metrics['fp_fall_rate_from_other']:.3f} gate={ok} ({reason})"
    )
    print(json.dumps(metrics["classification_report"], indent=2))

    if not ok:
        print("GATE FAILED — not exporting gesture.tflite")
        (REPORTS / "train_summary.json").write_text(
            json.dumps({"exported": False, "reason": reason, "metrics": metrics}, indent=2),
            encoding="utf-8",
        )
        raise SystemExit(2)

    print("Training final model...")
    model = train_final(X, y)
    path = export_tflite(model)
    summary = {
        "exported": True,
        "path": str(path),
        "bytes": path.stat().st_size,
        "labels": LABELS,
        "gate_reason": reason,
        "fall_f1": metrics["fall_f1"],
        "fall_recall": metrics["fall_recall"],
        "fp_fall_rate_from_other": metrics["fp_fall_rate_from_other"],
        "window_counts": {LABELS[int(k)]: int(v) for k, v in counts.items()},
        "subjects": len(set(g.tolist())),
    }
    (REPORTS / "train_summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    print("Wrote", path, path.stat().st_size, "bytes")


if __name__ == "__main__":
    os.chdir(ROOT)
    main()
