"""Shared helpers for public-dataset importers."""
from __future__ import annotations

import csv
import json
import shutil
import zipfile
from pathlib import Path

import numpy as np
from scipy.interpolate import interp1d

ROOT = Path(__file__).resolve().parents[1]
DATASETS = ROOT / "datasets"
OUT_DATA = ROOT / "data"
PROXY_DATA = OUT_DATA / "proxy"
REPORTS = ROOT / "reports"
TARGET_HZ = 50.0
WIN = 100
MIN_SAMPLES = WIN


def ensure_dirs() -> None:
    for path in (DATASETS, OUT_DATA, PROXY_DATA, REPORTS):
        path.mkdir(parents=True, exist_ok=True)


def disk_free_gb(path: Path) -> float:
    usage = shutil.disk_usage(path)
    return usage.free / (1024**3)


def download_file(url: str, dest: Path, min_bytes: int = 1024) -> Path:
    """Resumable download via HTTP Range when supported."""
    import requests

    dest.parent.mkdir(parents=True, exist_ok=True)
    temp = dest.with_suffix(dest.suffix + ".part")
    headers = {}
    mode = "wb"
    existing = temp.stat().st_size if temp.exists() else 0
    if existing > 0:
        headers["Range"] = f"bytes={existing}-"
        mode = "ab"

    with requests.get(url, stream=True, timeout=120, headers=headers, allow_redirects=True) as response:
        response.raise_for_status()
        with open(temp, mode) as handle:
            for chunk in response.iter_content(chunk_size=1024 * 256):
                if chunk:
                    handle.write(chunk)
    if temp.stat().st_size < min_bytes:
        raise RuntimeError(f"Download too small: {temp} ({temp.stat().st_size} bytes) from {url}")
    temp.replace(dest)
    return dest


def extract_zip(zip_path: Path, dest_dir: Path) -> Path:
    dest_dir.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(zip_path, "r") as zf:
        zf.extractall(dest_dir)
    return dest_dir


def to_mps2(acc: np.ndarray) -> np.ndarray:
    """Detect g vs m/s^2 using median magnitude of first samples."""
    mag = np.linalg.norm(acc[: min(len(acc), 250)], axis=1)
    median = float(np.median(mag)) if len(mag) else 0.0
    if 0.4 <= median <= 2.5:
        return acc * 9.81
    return acc


def to_rads(gyro: np.ndarray) -> np.ndarray:
    """If values look like deg/s (large), convert to rad/s."""
    peak = float(np.percentile(np.abs(gyro), 95)) if gyro.size else 0.0
    if peak > 20:  # likely deg/s
        return np.deg2rad(gyro)
    return gyro


def resample_six_axis(acc: np.ndarray, gyro: np.ndarray, src_hz: float, dst_hz: float = TARGET_HZ) -> np.ndarray:
    """Return Nx6 array at dst_hz. Acc/gyro must already be same length or will be truncated."""
    n = min(len(acc), len(gyro))
    if n < 2:
        return np.zeros((0, 6), dtype=np.float64)
    acc = acc[:n]
    gyro = gyro[:n]
    duration = (n - 1) / float(src_hz)
    t_src = np.linspace(0.0, duration, n)
    n_dst = int(duration * dst_hz) + 1
    if n_dst < MIN_SAMPLES:
        return np.zeros((0, 6), dtype=np.float64)
    t_dst = np.linspace(0.0, duration, n_dst)
    cols = []
    for i in range(3):
        cols.append(interp1d(t_src, acc[:, i], kind="linear", fill_value="extrapolate")(t_dst))
    for i in range(3):
        cols.append(interp1d(t_src, gyro[:, i], kind="linear", fill_value="extrapolate")(t_dst))
    return np.column_stack(cols)


def write_csv(path: Path, rows: np.ndarray) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        for row in rows:
            writer.writerow([f"{float(v):.4f}" for v in row])


def save_manifest(name: str, payload: dict) -> None:
    REPORTS.mkdir(parents=True, exist_ok=True)
    (REPORTS / f"{name}_manifest.json").write_text(json.dumps(payload, indent=2), encoding="utf-8")
