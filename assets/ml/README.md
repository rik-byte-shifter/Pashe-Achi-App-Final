# On-device ML assets (Pashe Achi)

Trained / fetched from local datasets under the project root.

| File | Role | Training source |
|------|------|-----------------|
| `yamnet.tflite` | Primary acoustic events (scream/gunshot/…) | Official AudioSet YAMNet (local AudioSet folder has CSVs only, no WAVs) |
| `yamnet_class_map.csv` | AudioSet class names | TensorFlow models repo |
| `acoustic_esc50.tflite` | Companion acoustic 1D-CNN | **ESC-50** WAVs (glass/siren/horn/cry proxies) |
| `acoustic_esc50_labels.json` | ESC-50 label list | ESC-50 |
| `flood_lstm.tflite` | Street waterlogging P(flood) | **Bangladesh Historical Rainfall** CSV |
| `bd_elevation.json` | BD urban basin elevations (m) | Open-Meteo elevation API (SRTM-derived) |
| `har_crash.tflite` | HAR / fall / crash 1D-CNN | **UCI HAPT + SisFall + AAL waist phone** |
| `har_crash_labels.json` | HAR labels | same |
| `bangla_safety.tflite` | Scam/smishing classifier | **BanglaBarta** + MFS seeds |
| `bangla_safety_vocab.json` | Token map | BanglaBarta |
| `disaster_vision.tflite` | Flood depth / road hazard | curated bootstrap |
| `gesture.tflite` | Legacy fall assist | stealth_gesture pipeline |
| `alert_type.json` / `alert_severity.json` | Danger-alert text models | text_classifier |

## Rebuild

```bash
python ml/export_all.py
```

Individual trainers:

- `ml/acoustic_esc50/train_export.py`
- `ml/flood_lstm/train_export.py`
- `ml/har_crash/train_export.py`
- `ml/bangla_safety/train_export.py`
- `ml/yamnet/fetch_yamnet.py`

Missing `.tflite` files fall back to heuristics automatically.
