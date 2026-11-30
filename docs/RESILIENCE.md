# Personal Resilience Score

Compound risk score (0–100). Higher means higher estimated hazard pressure. Never labeled "safe".

## Components

| Component | Default weight | Source |
|---|---|---|
| Flood / rain | 30 | Open-Meteo hourly precipitation + community Waterlogging (when available) |
| Heat | 20 | NWS Rothfusz heat index from Open-Meteo temp + RH |
| Air | 15 | Open-Meteo US AQI |
| Storm | 15 | Open-Meteo weather codes / gusts + GDACS cyclone mentions |
| Community | 20 | `risk_cells` band for the user cell |

Missing sources are excluded from the weighted average (not treated as 0).

## Rain thresholds (monsoon-oriented)

Approximate hourly intensity from next-3h totals:

- ≥ 7.6 mm/h → moderate
- ≥ 15 mm/h → heavy
- ≥ 30 mm/h → extreme

Tune against Bangladesh Meteorological Department guidance before submission.

## Labels

Low / Moderate / High / Severe / insufficient data.
