"""Import ShakeUnlock phone streams as PROXY (+ optional other hard-negatives).

Never maps to sos_gesture. Phone models only (GTI9505, XT1032); watches skipped.
Source layout expected under datasets/shakeunlock/:
  acceleration/*.log, gyroscope/*.log,
  metadata_acceleration.csv, metadata_gyroscope.csv
"""
from __future__ import annotations

import csv
from collections import defaultdict
from pathlib import Path

import numpy as np

from common import DATASETS, PROXY_DATA, resample_six_axis, save_manifest, write_csv

PHONE_MODELS = {"GTI9505", "XT1032"}
# Proxy only — do not inject into training labels (SisFall LOPO FP rises if mixed).


def _load_log(path: Path) -> tuple[np.ndarray, np.ndarray] | None:
    """Return (timestamps_ms, xyz) from tab-separated ShakeUnlock .log."""
    try:
        raw = np.loadtxt(path, delimiter="\t")
    except Exception:
        try:
            raw = np.loadtxt(path)
        except Exception:
            return None
    if raw.ndim != 2 or raw.shape[1] < 4 or len(raw) < 50:
        return None
    return raw[:, 0], raw[:, 1:4]


def _estimate_hz(t_ms: np.ndarray) -> float:
    dt = np.diff(t_ms)
    dt = dt[dt > 0]
    if len(dt) == 0:
        return 50.0
    med = float(np.median(dt))
    if med <= 0:
        return 50.0
    hz = 1000.0 / med
    return float(np.clip(hz, 20.0, 200.0))


def _phone_rows(meta_path: Path) -> list[dict]:
    rows = []
    with meta_path.open(encoding="utf-8", newline="") as handle:
        for row in csv.DictReader(handle):
            if row.get("device_Model", "").upper() in PHONE_MODELS:
                rows.append(row)
    return rows


def _gyro_name_for_acc(acc_name: str) -> str:
    return acc_name.replace("-Accel-", "-Gyro-").replace("_Accel_", "_Gyro_")


def main() -> None:
    root = DATASETS / "shakeunlock"
    acc_dir = root / "acceleration"
    gyro_dir = root / "gyroscope"
    meta_acc = root / "metadata_acceleration.csv"
    if not acc_dir.exists() or not gyro_dir.exists() or not meta_acc.exists():
        raise FileNotFoundError(
            f"ShakeUnlock layout incomplete under {root}. "
            "Need acceleration/, gyroscope/, metadata_acceleration.csv"
        )

    PROXY_DATA.mkdir(parents=True, exist_ok=True)
    (PROXY_DATA / "shake").mkdir(parents=True, exist_ok=True)

    written_proxy = []
    subjects = set()
    skipped = defaultdict(int)

    for row in _phone_rows(meta_acc):
        acc_name = row["file_Name"]
        gyro_name = _gyro_name_for_acc(acc_name)
        acc_path = acc_dir / acc_name
        gyro_path = gyro_dir / gyro_name
        if not acc_path.exists():
            skipped["missing_acc"] += 1
            continue
        if not gyro_path.exists():
            skipped["missing_gyro"] += 1
            continue

        acc_loaded = _load_log(acc_path)
        gyro_loaded = _load_log(gyro_path)
        if acc_loaded is None or gyro_loaded is None:
            skipped["bad_parse"] += 1
            continue

        t_a, acc = acc_loaded
        t_g, gyro = gyro_loaded
        src_hz = 0.5 * (_estimate_hz(t_a) + _estimate_hz(t_g))
        # Acc already m/s^2, gyro already rad/s per dataset docs
        six = resample_six_axis(acc, gyro, src_hz=src_hz)
        if len(six) < 100:
            skipped["too_short"] += 1
            continue

        subj = row.get("subject_ID", "00").zfill(3)
        person = f"shake{subj}"
        take = Path(acc_name).stem[:90]
        proxy_out = PROXY_DATA / "shake" / f"shake_proxy__{person}__{take}.csv"
        write_csv(proxy_out, six)
        written_proxy.append(proxy_out.name)
        subjects.add(person)

    save_manifest(
        "shakeunlock",
        {
            "proxy_files": len(written_proxy),
            "subjects": len(subjects),
            "phone_models": sorted(PHONE_MODELS),
            "skipped": dict(skipped),
            "note": "PROXY ONLY under data/proxy/shake — never sos_gesture / never training labels",
        },
    )
    print(
        f"ShakeUnlock proxy wrote {len(written_proxy)} files, "
        f"subjects={len(subjects)}, skipped={dict(skipped)}"
    )


if __name__ == "__main__":
    main()
