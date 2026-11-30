"""MobiAct / MobiFall stub.

MobiAct requires a signed data-use agreement / email registration.
This pipeline skips it cleanly and uses SisFall (CC BY 4.0) for falls + jogging.
"""
from __future__ import annotations

from common import save_manifest


def main() -> None:
    save_manifest(
        "mobiact",
        {
            "status": "skipped",
            "reason": "Agreement/email required for automated access; SisFall used instead",
            "files_written": 0,
        },
    )
    print("MobiAct skipped (agreement required); using SisFall for fall/run")


if __name__ == "__main__":
    main()
