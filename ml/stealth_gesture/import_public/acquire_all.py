"""Download freely accessible public datasets used by the gesture pipeline."""
from __future__ import annotations

import sys
from pathlib import Path

from common import DATASETS, disk_free_gb, download_file, ensure_dirs, extract_zip, save_manifest

# Official / mirrored free sources
UCI_HAPT_ZIP = "https://archive.ics.uci.edu/static/public/341/smartphone+based+recognition+of+human+activities+and+postural+transitions.zip"
SISFALL_ZIP = "https://huggingface.co/datasets/Trupal7/Sisfall_Dataset/resolve/main/SisFall_dataset.zip"
# ShakeUnlock: individual archives linked from usmile.at/downloads (relative under site)
USMILE = "https://usmile.at"
SHAKE_ACC_ZIP = "https://www.usmile.at/sites/default/files/datasets/shakeunlock/ShakeUnlock_acceleration.zip"
SHAKE_GYRO_ZIP = "https://www.usmile.at/sites/default/files/datasets/shakeunlock/ShakeUnlock_gyroscope.zip"
# Alternate guessed paths if needed are tried in order.


def try_download(urls: list[str], dest: Path, min_bytes: int) -> tuple[bool, str]:
    errors = []
    for url in urls:
        try:
            print(f"Downloading {url} -> {dest}")
            download_file(url, dest, min_bytes=min_bytes)
            return True, url
        except Exception as exc:  # noqa: BLE001
            errors.append(f"{url}: {exc}")
            print(f"  failed: {exc}")
    return False, "; ".join(errors)


def main() -> int:
    ensure_dirs()
    free = disk_free_gb(DATASETS)
    print(f"Free space on D: {free:.1f} GB")
    if free < 2.0:
        print("ERROR: need at least ~2 GB free")
        return 2

    status = {}

    uci_zip = DATASETS / "uci_hapt.zip"
    uci_dir = DATASETS / "uci_hapt"
    if not (uci_dir / "RawData").exists():
        ok, info = try_download([UCI_HAPT_ZIP], uci_zip, min_bytes=1_000_000)
        status["uci_hapt"] = {"ok": ok, "info": info}
        if ok:
            extract_zip(uci_zip, uci_dir)
            # Sometimes zip nests an inner folder
            if not (uci_dir / "RawData").exists():
                for child in uci_dir.iterdir():
                    if child.is_dir() and (child / "RawData").exists():
                        # flatten
                        for item in child.iterdir():
                            target = uci_dir / item.name
                            if not target.exists():
                                item.rename(target)
                        break
    else:
        status["uci_hapt"] = {"ok": True, "info": "already present"}

    sis_zip = DATASETS / "sisfall.zip"
    sis_dir = DATASETS / "sisfall"
    if not any(sis_dir.rglob("*.txt")):
        ok, info = try_download([SISFALL_ZIP], sis_zip, min_bytes=1_000_000)
        status["sisfall"] = {"ok": ok, "info": info}
        if ok:
            extract_zip(sis_zip, sis_dir)
    else:
        status["sisfall"] = {"ok": True, "info": "already present"}

    shake_dir = DATASETS / "shakeunlock"
    local_shake = (shake_dir / "acceleration").exists() and (shake_dir / "gyroscope").exists() and (
        shake_dir / "metadata_acceleration.csv"
    ).exists()
    shake_acc = shake_dir / "acc.zip"
    shake_gyro = shake_dir / "gyro.zip"
    if local_shake:
        status["shakeunlock"] = {
            "ok": True,
            "info": "local usmile_shakeunlock2014 layout present (acceleration/gyroscope/metadata)",
        }
    elif not any(shake_dir.rglob("*.csv")) and not any(shake_dir.rglob("*.log")):
        ok_a, info_a = try_download(
            [
                SHAKE_ACC_ZIP,
                "https://usmile.at/sites/default/files/datasets/shakeunlock/ShakeUnlock_acceleration.zip",
                "https://www.usmile.at/sites/default/files/dataset/ShakeUnlock_acceleration.zip",
            ],
            shake_acc,
            min_bytes=100_000,
        )
        ok_g, info_g = try_download(
            [
                SHAKE_GYRO_ZIP,
                "https://usmile.at/sites/default/files/datasets/shakeunlock/ShakeUnlock_gyroscope.zip",
                "https://www.usmile.at/sites/default/files/dataset/ShakeUnlock_gyroscope.zip",
            ],
            shake_gyro,
            min_bytes=100_000,
        )
        status["shakeunlock"] = {"ok": ok_a and ok_g, "acc": info_a, "gyro": info_g}
        if ok_a:
            extract_zip(shake_acc, shake_dir / "acc")
        if ok_g:
            extract_zip(shake_gyro, shake_dir / "gyro")
    else:
        status["shakeunlock"] = {"ok": True, "info": "already present"}

    # MobiAct requires agreement — document skip unless a free zip already exists locally.
    mobi = DATASETS / "mobiact"
    if any(mobi.rglob("*.txt")):
        status["mobiact"] = {"ok": True, "info": "local copy found"}
    else:
        status["mobiact"] = {
            "ok": False,
            "info": "skipped: requires email agreement at bmi.hmu.gr; using SisFall instead",
        }

    save_manifest("acquire", status)
    print(json_dumps(status))
    # Require at least UCI or SisFall
    if not (status.get("uci_hapt", {}).get("ok") or status.get("sisfall", {}).get("ok")):
        return 1
    return 0


def json_dumps(obj) -> str:
    import json

    return json.dumps(obj, indent=2)


if __name__ == "__main__":
    sys.exit(main())
