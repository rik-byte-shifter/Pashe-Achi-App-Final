"""Convert SisFall (waist IMU, 200 Hz) to 50 Hz six-axis CSVs.

File columns (Readme):
  0-2 ADXL345 accel (raw), 3-5 ITG3200 gyro (raw), 6-8 MMA8451Q accel (raw)
Rows often end with ';'.
"""
from __future__ import annotations

import re
from collections import defaultdict
from pathlib import Path

import numpy as np

from common import DATASETS, OUT_DATA, resample_six_axis, save_manifest, write_csv

FALL_CODES = {f"F{i:02d}" for i in range(1, 16)}
RUN_CODES = {"D03", "D04"}  # jogging slowly / quickly
OTHER_CODES = {f"D{i:02d}" for i in range(1, 20)} - RUN_CODES

# Sensor conversion from SisFall sensor datasheets / common SisFall pipelines
ADXL_G_PER_LSB = 32.0 / 8192.0  # ±16g, 13-bit
ITG_DEG_PER_LSB = 1.0 / 14.375


def load_sisfall_txt(path: Path) -> tuple[np.ndarray, np.ndarray] | None:
    text = path.read_text(encoding="utf-8", errors="ignore").replace(";", "")
    try:
        raw = np.genfromtxt(text.splitlines(), delimiter=",", dtype=float)
    except Exception:
        return None
    if raw.ndim != 2 or raw.shape[1] < 6:
        return None
    acc_g = raw[:, 0:3] * ADXL_G_PER_LSB
    gyro_deg = raw[:, 3:6] * ITG_DEG_PER_LSB
    acc = acc_g * 9.81
    gyro = np.deg2rad(gyro_deg)
    return acc, gyro


def main() -> None:
    root = DATASETS / "sisfall"
    files = [f for f in root.rglob("*.txt") if re.match(r"^[DF]\d{2}_", f.name)]
    written = []
    counts = defaultdict(int)
    subjects = set()

    for path in files:
        parts = path.stem.split("_")
        if len(parts) < 3:
            continue
        code, subj = parts[0].upper(), parts[1]
        if code in FALL_CODES:
            label = "fall"
        elif code in RUN_CODES:
            label = "run"
        elif code in OTHER_CODES:
            label = "other"
        else:
            continue

        loaded = load_sisfall_txt(path)
        if loaded is None:
            continue
        acc, gyro = loaded
        six = resample_six_axis(acc, gyro, src_hz=200.0)
        if len(six) < 100:
            continue
        person = f"sis{subj}"
        take = path.stem.replace("__", "-")
        out = OUT_DATA / f"{label}__{person}__{take}.csv"
        write_csv(out, six)
        written.append(out.name)
        counts[label] += 1
        subjects.add(person)

    save_manifest(
        "sisfall",
        {
            "files_seen": len(files),
            "files_written": len(written),
            "counts": dict(counts),
            "subjects": len(subjects),
            "note": "Waist IMU; ADXL+ITG; 200Hz->50Hz; D03/D04=run; F*=fall",
        },
    )
    print(f"SisFall wrote {len(written)} files", dict(counts), "subjects", len(subjects))


if __name__ == "__main__":
    main()
