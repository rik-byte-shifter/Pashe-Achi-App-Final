"""Convert UCI HAPT raw smartphone signals to other__person__take.csv."""
from __future__ import annotations

from collections import defaultdict
from pathlib import Path

import numpy as np

from common import DATASETS, OUT_DATA, save_manifest, to_mps2, to_rads, write_csv

OTHER_IDS = set(range(1, 13))


def find_raw_root() -> Path:
    root = DATASETS / "uci_hapt"
    if (root / "RawData").exists():
        return root
    for child in root.rglob("RawData"):
        return child.parent
    raise FileNotFoundError("UCI HAPT RawData not found")


def main() -> None:
    root = find_raw_root()
    raw = root / "RawData"
    labels = np.loadtxt(raw / "labels.txt", dtype=int)
    written = []
    counts = defaultdict(int)
    per_user = defaultdict(int)

    for row in labels:
        exp, user, activity, start, end = map(int, row)
        if activity not in OTHER_IDS:
            continue
        # Cap volume: at most 40 clips per user to keep training tractable
        if per_user[user] >= 40:
            continue
        acc_path = raw / f"acc_exp{exp:02d}_user{user:02d}.txt"
        gyro_path = raw / f"gyro_exp{exp:02d}_user{user:02d}.txt"
        if not acc_path.exists() or not gyro_path.exists():
            continue
        acc = np.loadtxt(acc_path)
        gyro = np.loadtxt(gyro_path)
        a = acc[start - 1 : end]
        g = gyro[start - 1 : end]
        n = min(len(a), len(g))
        if n < 100:
            continue
        # UCI raw acc is in g
        a = to_mps2(a[:n])
        g = to_rads(g[:n])
        six = np.column_stack([a, g])
        person = f"uci{user:02d}"
        take = f"e{exp:02d}a{activity}s{start}"
        out = OUT_DATA / f"other__{person}__{take}.csv"
        write_csv(out, six)
        written.append(out.name)
        counts["other"] += 1
        per_user[user] += 1

    save_manifest(
        "uci_hapt",
        {
            "source": str(root),
            "files": len(written),
            "counts": dict(counts),
            "note": "All activities mapped to other; no fall/run in UCI HAPT; capped 40/user",
        },
    )
    print(f"UCI wrote {len(written)} files", dict(counts))


if __name__ == "__main__":
    main()
