# Public-dataset three-class gesture pipeline — final report

## Downloads

| Source | Status | Role |
|---|---|---|
| UCI HAPT (#341) | Downloaded + extracted (`datasets/uci_hapt`, RawData present) | `other` only (walk/sit/stand/lie/stairs/transitions) |
| SisFall (CC BY 4.0, HF mirror) | Downloaded + extracted (`datasets/sisfall`, 9443 files) | `fall` (F01–F15), `run` (D03/D04 jog), more `other` ADL |
| ShakeUnlock (usmile 2014, local) | **Integrated** at `datasets/shakeunlock/` | Phone proxy 519 files → `data/proxy/shake/`; calibrates SOS threshold + fall suppressor; never SOS class |
| MobiAct / MobiFall | **Skipped** (agreement/email required) | Stub records skip; SisFall used instead |

Disk check ran before download; extracts verified by importers (non-empty RawData / `.txt` trees).

## Import counts (50 Hz CSV)

| Label | Files |
|---|---|
| other | 3820 (UCI 1192 + SisFall 2633) |
| fall | 1798 |
| run | 74 |
| **total** | **5692** |

Format: `label__person__take.csv`, columns `ax,ay,az,gx,gy,gz` in m/s² + rad/s. SisFall: ADXL+ITG columns 0–5, 200 Hz → 50 Hz, raw→g / deg/s→rad/s.

## Training windows (after caps)

| Class | Windows |
|---|---|
| other | 8160 |
| run | 2960 |
| fall | 48540 |
| subjects | 68 |

Scaling matches the app: `acc/9.81`, `gyro/5`. Window 100×6, hop 25. Class weights + minority oversampling used.

## LOPO metrics (12 SisFall subjects)

Confusion matrix (rows=true, cols=pred) `['other','run','fall']`:

```text
[[ 1236    14   190]
 [    2   860    98]
 [ 3097   344 20859]]
```

| Metric | Value |
|---|---|
| fall F1 | 0.918 |
| fall recall | 0.858 |
| other→fall FP rate | 0.132 |
| macro F1 | 0.712 |
| Shipping gate | **passed** |

Full JSON: `ml/stealth_gesture/reports/lopo_metrics.json`.

## TFLite

- Path: `assets/ml/gesture.tflite` (~12.7 KB, quantized)
- Labels: `other`, `run`, `fall`
- `pubspec.yaml` already includes `assets/ml/`

## Flutter integration

- `GestureSosService`: labels `['other','run','fall']`; fall if `P(fall) > 0.9`; **no model SOS**
- `StealthSosService`: triple-shake always remains active alongside optional fall ML; load failure still skips ML only
- Recorder label hint updated to `other | run | fall`
- `flutter analyze` (touched files): no issues
- `flutter test`: all 37 passed

## Limitations (honest)

1. **Domain shift:** SisFall waist IMU ≠ hand-held phone; expect more FP/FN on-device until phone-held data exists.
2. **No learned SOS gesture:** phone-held stealth SOS is still **triple-shake only**.
3. **Run is sparse** (74 clips); run metrics are less trustworthy than fall.
4. **other→fall FP (~13%)** is near the shipping gate — fall prompts open “Are you OK?” with cancel; not medical-grade.
5. ShakeUnlock phone proxy integrated (watch streams skipped). Mixing shake into training `other` worsened SisFall ADL→fall FP, so shake stays proxy-only; app uses threshold 3.0g + rhythmic-shake fall suppressor (~43%→~15% fall-FP on shake windows).
6. Fall window count dominates after sliding windows; mitigated with class weights / oversampling but not eliminated.
