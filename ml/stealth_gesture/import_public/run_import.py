"""Run all available converters after acquire_all."""
from __future__ import annotations

import traceback

from common import OUT_DATA, ensure_dirs, save_manifest


def main() -> None:
    ensure_dirs()
    # clear previous training CSVs but keep proxy
    for path in OUT_DATA.glob("*__*__*.csv"):
        path.unlink()

    results = {}
    for name, mod in [
        ("uci_hapt", "uci_hapt"),
        ("sisfall", "sisfall"),
        ("shakeunlock", "shakeunlock"),
        ("mobiact", "mobiact"),
    ]:
        try:
            module = __import__(mod)
            module.main()
            results[name] = "ok"
        except Exception as exc:  # noqa: BLE001
            results[name] = f"error: {exc}"
            traceback.print_exc()

    files = list(OUT_DATA.glob("*__*__*.csv"))
    from collections import Counter

    counts = Counter(p.name.split("__")[0] for p in files)
    save_manifest("import_summary", {"results": results, "files": len(files), "counts": dict(counts)})
    print("IMPORT SUMMARY", results, dict(counts), "total", len(files))


if __name__ == "__main__":
    main()
