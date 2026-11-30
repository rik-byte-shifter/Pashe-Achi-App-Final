#!/usr/bin/env python3
"""Fetch/train all on-device models from local datasets into assets/ml/."""

from __future__ import annotations

import runpy
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent


def run(script: Path) -> None:
    print(f"\n=== {script} ===")
    runpy.run_path(str(script), run_name="__main__")


def main() -> None:
    run(HERE / "yamnet" / "fetch_yamnet.py")
    for name in (
        "bangla_safety",
        "flood_lstm",
        "har_crash",
        "acoustic_esc50",
        "disaster_vision",
    ):
        script = HERE / name / "train_export.py"
        if not script.exists():
            print(f"Skip missing {script}")
            continue
        try:
            run(script)
        except SystemExit as exc:
            print(f"Skip {name}: {exc}")
        except Exception as exc:  # noqa: BLE001
            print(f"Skip {name}: {exc}")
    print("\nDone.")


if __name__ == "__main__":
    main()
    sys.exit(0)
