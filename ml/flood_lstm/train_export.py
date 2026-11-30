#!/usr/bin/env python3
"""Train flood waterlogging regressor from BMD historical rainfall + station elevation."""

from __future__ import annotations

import json
import urllib.request
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "ml"
OUT.mkdir(parents=True, exist_ok=True)

RAIN_CSV = (
    ROOT
    / "Bangladesh Historical Rainfall and Meteorological"
    / "Bangladesh Historical Rainfall and Meteorological"
    / "Final-Rainfall_Report.csv"
)

# Approximate coordinates for BMD-style stations (urban basins).
STATION_COORDS = {
    "dhaka": (23.81, 90.41),
    "chittagong": (22.36, 91.78),
    "sylhet": (24.89, 91.87),
    "khulna": (22.85, 89.54),
    "rajshahi": (24.37, 88.60),
    "barisal": (22.70, 90.37),
    "rangpur": (25.74, 89.25),
    "cox": (21.43, 91.98),
    "comilla": (23.46, 91.18),
    "mymensingh": (24.75, 90.41),
    "bogura": (24.85, 89.37),
    "jessore": (23.17, 89.21),
    "faridpur": (23.61, 89.84),
    "dinajpur": (25.63, 88.63),
    "tangail": (24.25, 89.92),
    "patuakhali": (22.36, 90.33),
    "satkhira": (22.72, 89.07),
    "chandpur": (23.23, 90.65),
    "feni": (23.02, 91.40),
    "habiganj": (24.38, 91.41),
    "kutubdia": (21.82, 91.85),
    "ambagan": (22.36, 91.82),
    "syedpur": (25.78, 88.89),
    "ishurdi": (24.13, 89.07),
    "srimangal": (24.31, 91.73),
    "teknaf": (20.86, 92.30),
    "hatiya": (22.10, 91.12),
    "sandwip": (22.49, 91.46),
    "mongla": (22.47, 89.60),
    "madaripur": (23.17, 90.21),
}


def match_station(name: str) -> tuple[float, float] | None:
    low = str(name).lower()
    for key, coords in STATION_COORDS.items():
        if key in low:
            return coords
    return None


def fetch_elevation(lat: float, lng: float) -> float:
    url = f"https://api.open-meteo.com/v1/elevation?latitude={lat}&longitude={lng}"
    try:
        with urllib.request.urlopen(url, timeout=20) as resp:
            data = json.loads(resp.read().decode())
        elev = data.get("elevation") or [10.0]
        return float(elev[0])
    except Exception:
        return 10.0


def build_elevation_table() -> dict[str, float]:
    table: dict[str, float] = {}
    for key, (lat, lng) in STATION_COORDS.items():
        elev = fetch_elevation(lat, lng)
        table[key] = elev
        print(f"elevation {key}={elev:.1f}m")
    # City aliases used by the app.
    table["dhaka_city"] = table.get("dhaka", 8.0)
    table["chittagong_city"] = table.get("chittagong", 18.0)
    table["sylhet_city"] = table.get("sylhet", 10.0)
    return table


def load_rows(elev_by_station: dict[str, float]):
    import pandas as pd

    df = pd.read_csv(RAIN_CSV, low_memory=False)
    xs, ys = [], []
    for _, row in df.iterrows():
        rain_mm = row.get("Total_Rainfall_(mm)")
        hum = row.get("Humidity")
        if pd.isna(rain_mm) or pd.isna(hum):
            continue
        rain_mm = float(rain_mm)
        hum = float(hum)
        # Monthly totals → coarse 3/6/12h monsoon intensity proxies.
        rain3 = rain_mm / 40.0
        rain6 = rain_mm / 25.0
        rain12 = rain_mm / 15.0
        station = str(row.get("Station", ""))
        coords = match_station(station)
        if coords is None:
            elev = 12.0
        else:
            key = next(k for k in STATION_COORDS if k in station.lower())
            elev = elev_by_station.get(key, 12.0)

        future = str(row.get("Rainfall_In_Future", "")).strip().lower()
        now = str(row.get("Rainfall", "")).strip().lower()
        if future == "yes" or (now == "yes" and rain_mm >= 100):
            target = 1.0
        elif future == "no" and rain_mm < 20:
            target = 0.05
        else:
            # Soft target from rainfall intensity + low elevation.
            z = -2.0 + 0.01 * rain_mm + 0.01 * (hum - 60) + 0.04 * max(0, 15 - elev)
            target = float(1 / (1 + np.exp(-z)))

        xs.append(
            [
                rain3 / 50.0,
                rain6 / 80.0,
                rain12 / 120.0,
                np.clip(hum / 100.0, 0, 1),
                1.0 - np.clip(elev / 50.0, 0, 1),
            ]
        )
        ys.append([target])

    x = np.asarray(xs, dtype=np.float32)
    y = np.asarray(ys, dtype=np.float32)
    print(f"Flood training rows: {len(x)}")
    return x, y


def main() -> None:
    try:
        import tensorflow as tf
    except ImportError as exc:
        raise SystemExit("tensorflow required") from exc

    elev = build_elevation_table()
    (OUT / "bd_elevation.json").write_text(json.dumps(elev, indent=2), encoding="utf-8")
    x, y = load_rows(elev)

    model = tf.keras.Sequential(
        [
            tf.keras.Input(shape=(5,)),
            tf.keras.layers.Dense(32, activation="relu"),
            tf.keras.layers.Dense(16, activation="relu"),
            tf.keras.layers.Dense(1, activation="sigmoid"),
        ]
    )
    model.compile(optimizer="adam", loss="mse", metrics=["mae"])
    model.fit(x, y, epochs=12, batch_size=256, validation_split=0.1, verbose=1)

    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    path = OUT / "flood_lstm.tflite"
    path.write_bytes(converter.convert())
    print(f"Wrote {path} ({path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
