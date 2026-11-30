# Evaluation notes

## ML assets

Shipped on-device text models (synthetic training set, Dhaka + nationwide):

- `assets/ml/alert_type.json`
- `assets/ml/alert_severity.json`
- Dataset: `ml/text_classifier/alerts.csv` (158 rows, all `source=synthetic`)

Held-out macro-F1 (small synthetic split): type ≈ 0.62, severity ≈ 0.41. Keyword **rules still win first** for high-confidence / emergency text. Do not claim production-grade accuracy yet.

### Gesture (`gesture.tflite`)

Three-class 1D-CNN: `other`, `run`, `fall` (no `sos_gesture`).

| Item | Value |
|---|---|
| Sources | UCI HAPT (#341) → `other`; SisFall → `fall` / `run` (D03/D04 jog) / more `other` |
| Format | 50 Hz, 100×6 windows, hop 25; scale `acc/9.81`, `gyro/5` |
| LOPO (12 SisFall subjects) | fall F1 ≈ 0.92, fall recall ≈ 0.86, other→fall FP ≈ 0.13 |
| SOS | Deterministic triple-shake only; ML never fires SOS |

**ShakeUnlock (local usmile 2014):** phone streams live under `ml/stealth_gesture/datasets/shakeunlock/` and export to `data/proxy/shake/` (519 clips, 26 subjects). Used to calibrate triple-shake (`shakeThresholdGravity = 3.0`) and an intentional-shake suppressor that cut model fall-FP on shake windows from ~0.43 → ~0.15. Never mapped to an SOS class. See `ml/stealth_gesture/reports/shakeunlock_calibration.json`.

Limitations: SisFall is waist IMU (domain shift vs hand-held phone); run class is sparse (74 clips); other→fall FP near the shipping gate — treat fall prompts as cautious, not medical-grade. Full metrics: `ml/stealth_gesture/reports/lopo_metrics.json`.

## Offline assistant

Golden Q&A should prefer verified numbers only (999, 102, 109, 1098). Invented Bangla emergency numbers are refused.

## Demo seed

`python ml/pipeline/seed_demo.py --confirm` writes clearly labeled demo alerts. Never run against production without intent.
