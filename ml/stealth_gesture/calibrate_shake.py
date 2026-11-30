"""Calibrate triple-shake threshold and measure fall-model FP on ShakeUnlock phone proxy."""
from __future__ import annotations

import json
from pathlib import Path

import numpy as np
import tensorflow as tf

ROOT = Path(__file__).resolve().parent
PROXY = ROOT / "data" / "proxy" / "shake"
REPORTS = ROOT / "reports"
ASSET = ROOT.parents[1] / "assets" / "ml" / "gesture.tflite"
WIN, STEP = 100, 25
LABELS = ["other", "run", "fall"]


def peak_g(rows: np.ndarray) -> float:
    mag = np.linalg.norm(rows[:, :3], axis=1) / 9.81
    return float(np.max(mag)) if len(mag) else 0.0


def shake_event_count(rows: np.ndarray, threshold_g: float, window_s: float = 2.0, hz: float = 50.0) -> int:
    """Count how many times |a|/g crosses threshold with local peaks (proxy for ShakeDetector hits)."""
    mag = np.linalg.norm(rows[:, :3], axis=1) / 9.81
    above = mag >= threshold_g
    # rising edges
    edges = np.where(above[1:] & ~above[:-1])[0] + 1
    if len(edges) == 0:
        return 0
    # collapse peaks within 150ms
    min_gap = int(0.15 * hz)
    kept = [int(edges[0])]
    for e in edges[1:]:
        if e - kept[-1] >= min_gap:
            kept.append(int(e))
    # count sliding 2s windows with >=3 peaks
    win = int(window_s * hz)
    triggers = 0
    i = 0
    while i < len(kept):
        j = i
        while j < len(kept) and kept[j] - kept[i] <= win:
            j += 1
        if j - i >= 3:
            triggers += 1
            # jump past this window
            t_end = kept[i] + win
            while i < len(kept) and kept[i] <= t_end:
                i += 1
        else:
            i += 1
    return triggers


def looks_like_intentional_shake(scaled: np.ndarray, peak_g: float = 2.2, min_peaks: int = 4, min_gap: int = 8) -> bool:
    """Mirror GestureSosService.looksLikeIntentionalShake (acc already in g)."""
    mag = np.linalg.norm(scaled[:, :3], axis=1)
    peaks = 0
    last = -min_gap
    for i in range(1, len(mag) - 1):
        if mag[i] >= peak_g and mag[i] >= mag[i - 1] and mag[i] >= mag[i + 1] and i - last >= min_gap:
            peaks += 1
            last = i
    return peaks >= min_peaks


def eval_tflite_fall_fp(files: list[Path]) -> dict:
    if not ASSET.exists():
        return {"skipped": True, "reason": "no gesture.tflite"}
    interpreter = tf.lite.Interpreter(model_path=str(ASSET))
    interpreter.allocate_tensors()
    inp = interpreter.get_input_details()[0]
    out = interpreter.get_output_details()[0]
    fall_i = LABELS.index("fall")
    windows = 0
    fall_hits = 0
    fall_hits_after_suppress = 0
    suppressed = 0
    for path in files:
        rows = np.loadtxt(path, delimiter=",", ndmin=2)
        if len(rows) < WIN:
            continue
        scaled = rows[:, :6].astype(np.float32).copy()
        scaled[:, :3] /= 9.81
        scaled[:, 3:] /= 5.0
        for start in range(0, len(scaled) - WIN + 1, STEP):
            window = scaled[start : start + WIN]
            windows += 1
            interpreter.set_tensor(inp["index"], window[None, ...])
            interpreter.invoke()
            is_fall = float(interpreter.get_tensor(out["index"])[0][fall_i]) > 0.9
            if is_fall:
                fall_hits += 1
            if looks_like_intentional_shake(window):
                suppressed += 1
                continue
            if is_fall:
                fall_hits_after_suppress += 1
    rate_raw = (fall_hits / windows) if windows else 0.0
    rate_sup = (fall_hits_after_suppress / windows) if windows else 0.0
    return {
        "windows": windows,
        "fall_hits_raw": fall_hits,
        "fall_fp_rate_raw": rate_raw,
        "shake_windows_suppressed": suppressed,
        "fall_hits_after_suppress": fall_hits_after_suppress,
        "fall_fp_rate_after_suppress": rate_sup,
    }


def main() -> None:
    REPORTS.mkdir(parents=True, exist_ok=True)
    files = sorted(PROXY.glob("shake_proxy__*.csv"))
    if not files:
        raise SystemExit(f"No proxy files in {PROXY}")

    peaks = []
    trigger_at = {2.2: 0, 2.5: 0, 2.8: 0, 3.0: 0, 3.5: 0}
    files_with_trigger = {k: 0 for k in trigger_at}
    for path in files:
        rows = np.loadtxt(path, delimiter=",", ndmin=2)
        peaks.append(peak_g(rows))
        for thr in trigger_at:
            n = shake_event_count(rows, thr)
            trigger_at[thr] += n
            if n > 0:
                files_with_trigger[thr] += 1

    peaks_a = np.array(peaks)
    # Choose threshold that still fires on most intentional shake clips (>=85%)
    chosen = 2.8
    for thr in [2.5, 2.8, 3.0]:
        coverage = files_with_trigger[thr] / len(files)
        if coverage >= 0.85:
            chosen = thr
            break
    # If 2.8 already covers well keep it; prefer slightly higher if coverage still strong
    if files_with_trigger[3.0] / len(files) >= 0.85:
        chosen = 3.0
    elif files_with_trigger[2.8] / len(files) >= 0.85:
        chosen = 2.8
    elif files_with_trigger[2.5] / len(files) >= 0.85:
        chosen = 2.5

    fall_fp = eval_tflite_fall_fp(files)
    report = {
        "proxy_files": len(files),
        "peak_g": {
            "p50": float(np.percentile(peaks_a, 50)),
            "p90": float(np.percentile(peaks_a, 90)),
            "p99": float(np.percentile(peaks_a, 99)),
            "max": float(np.max(peaks_a)),
        },
        "triple_shake_triggers_total": trigger_at,
        "files_with_at_least_one_trigger": files_with_trigger,
        "recommended_shake_threshold_g": chosen,
        "current_app_threshold_g": 3.0,
        "fall_model_on_shake": fall_fp,
        "note": "ShakeUnlock is intentional phone shake; used to calibrate SOS shake, never as sos_gesture class",
    }
    out = REPORTS / "shakeunlock_calibration.json"
    out.write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(json.dumps(report, indent=2))
    print("Wrote", out)


if __name__ == "__main__":
    main()
