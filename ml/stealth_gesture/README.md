# Stealth gesture ML (public datasets)

Three-class on-device model: `other`, `run`, `fall`.

- **SOS is not learned.** Stealth SOS stays deterministic triple-shake in `StealthSosService`.
- **Fall** class drives the existing “Are you OK?” confirm path.
- Training data comes from public datasets under `datasets/` via `import_public/`.
- Output: `assets/ml/gesture.tflite` (exported only if LOPO gates pass).

## Pipeline

```text
python import_public/acquire_all.py
python import_public/run_import.py
python train.py
```

Use the project venv at `ml/stealth_gesture/.venv`.

## Format

CSVs in `data/`: `label__person__take.csv` with columns `ax,ay,az,gx,gy,gz` at 50 Hz (m/s², rad/s). Windows are 100×6, hop 25; scaling matches the app (`acc/9.81`, `gyro/5`).

## ShakeUnlock (local)

Place the original usmile files under `datasets/shakeunlock/`:

- `acceleration/` — `usmile_shakeunlock2014` accel `.log` files
- `gyroscope/` — matching gyro `.log` files
- `metadata_acceleration.csv`, `metadata_gyroscope.csv`

Then run `import_public/shakeunlock.py`. Phone streams only (GTI9505 / XT1032) go to `data/proxy/shake/` — never as `sos_gesture`. Use `calibrate_shake.py` to tune the triple-shake threshold and verify fall suppression.
