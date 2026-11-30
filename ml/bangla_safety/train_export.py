#!/usr/bin/env python3
"""Train Bangla/Banglish scam classifier from BanglaBarta + curated MFS seeds → TFLite."""

from __future__ import annotations

import json
import re
from collections import Counter
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "ml"
OUT.mkdir(parents=True, exist_ok=True)

FEATURE = 256
SCAM = ["likely_ok", "suspicious", "scam"]

BANGLABARTA = (
    ROOT
    / "BangalaBarta bangla_spam_sms smishing"
    / "BangalaBarta bangla_spam_sms smishing.csv"
)

# Extra English/Banglish MFS patterns the Bangla-only corpus under-covers.
SEED = [
    # scam
    ("Your bKash account will close. Send OTP to 01700000000 now", "scam"),
    ("ভুল করে টাকা চলে গেছে, পিন দিয়ে টাকা ফেরত পাঠান", "scam"),
    ("You won a lottery prize click here", "scam"),
    ("Job offer visa processing fee required", "scam"),
    ("নগদ ওটিপি দিন নইলে একাউন্ট বন্ধ", "scam"),
    ("Rocket PIN verify now account blocked", "scam"),
    ("Share your OTP to receive money", "scam"),
    ("Send PIN to confirm cash out", "scam"),
    # likely_ok — official OTP delivery / receipts
    (
        "Do NOT share your OTP or PIN with anyone. Your bKash OTP for PAYMENT of Tk.760.00 to Bangladesh Railway is 627992. Expires in 2 min.",
        "likely_ok",
    ),
    (
        "Cash In Tk 2,000.00 from 01713906024 successful. Fee Tk 0.00. Balance Tk 2,034.61. TrxID DK735YVBVL",
        "likely_ok",
    ),
    (
        "Payment of Tk 380.00 to Shohoj Limited is successful. Balance Tk 39.61. TrxID DK5638S9GW",
        "likely_ok",
    ),
    ("Your Nagad OTP is 482913. Do not share with anyone.", "likely_ok"),
    ("Meeting at 5pm near campus", "likely_ok"),
    ("আপনার বিকাশ ওটিপি ১২৩৪৫৬। কাউকে শেয়ার করবেন না।", "likely_ok"),
    # suspicious promo-ish
    ("Limited offer click this link to claim discount", "suspicious"),
]


def tokenize(text: str):
    return re.findall(r"[\w\u0980-\u09FF]+", text.lower())


def build_vocab(texts):
    counts = Counter()
    for t in texts:
        counts.update(tokenize(t))
    most = [w for w, _ in counts.most_common(FEATURE)]
    return {w: i for i, w in enumerate(most)}


def featurize(text: str, vocab: dict[str, int]):
    out = np.zeros(FEATURE, dtype=np.float32)
    for tok in tokenize(text):
        if tok in vocab:
            out[vocab[tok]] += 1.0
    for n in (2, 3, 4):
        for i in range(max(0, len(text) - n + 1)):
            gram = text.lower()[i : i + n]
            out[hash(gram) % FEATURE] += 0.25
    norm = np.linalg.norm(out)
    if norm > 0:
        out /= norm
    return out


def map_label(raw: str) -> str:
    value = str(raw).strip().lower()
    if value in {"smish", "smishing", "spam", "scam", "phishing"}:
        return "scam"
    if value in {"promo", "promotional", "ads", "suspicious"}:
        return "suspicious"
    return "likely_ok"


def load_banglabarta() -> list[tuple[str, str]]:
    if not BANGLABARTA.exists():
        print(f"WARNING: BanglaBarta CSV missing at {BANGLABARTA}")
        return []
    try:
        import pandas as pd
    except ImportError as exc:
        raise SystemExit("pandas required: pip install pandas") from exc

    df = pd.read_csv(BANGLABARTA)
    rows: list[tuple[str, str]] = []
    for _, row in df.iterrows():
        text = str(row.get("text", "")).strip()
        if len(text) < 3:
            continue
        rows.append((text, map_label(row.get("label", "normal"))))
    print(f"Loaded BanglaBarta rows: {len(rows)}")
    return rows


def main() -> None:
    try:
        import tensorflow as tf
    except ImportError as exc:
        raise SystemExit("tensorflow required: pip install tensorflow") from exc

    pairs = load_banglabarta()
    # Upsample curated MFS seeds so English OTP/receipt patterns stick.
    pairs.extend(SEED * 30)

    texts = [t for t, _ in pairs]
    y_idx = [SCAM.index(label) for _, label in pairs]
    print("Class counts:", {name: y_idx.count(i) for i, name in enumerate(SCAM)})

    vocab = build_vocab(texts)
    x = np.stack([featurize(t, vocab) for t in texts])
    y = tf.keras.utils.to_categorical(y_idx, len(SCAM)).astype(np.float32)

    model = tf.keras.Sequential(
        [
            tf.keras.Input(shape=(FEATURE,)),
            tf.keras.layers.Dense(96, activation="relu"),
            tf.keras.layers.Dropout(0.2),
            tf.keras.layers.Dense(48, activation="relu"),
            tf.keras.layers.Dense(len(SCAM), activation="softmax"),
        ]
    )
    model.compile(optimizer="adam", loss="categorical_crossentropy", metrics=["accuracy"])
    model.fit(x, y, epochs=10, batch_size=32, validation_split=0.1, verbose=1)

    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    tflite = converter.convert()
    path = OUT / "bangla_safety.tflite"
    path.write_bytes(tflite)
    (OUT / "bangla_safety_vocab.json").write_text(
        json.dumps(vocab, ensure_ascii=False, indent=2), encoding="utf-8"
    )
    (OUT / "bangla_safety_labels.json").write_text(
        json.dumps({"labels": SCAM, "source": "BanglaBarta+MFS seeds"}, indent=2),
        encoding="utf-8",
    )
    print(f"Wrote {path} ({path.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
