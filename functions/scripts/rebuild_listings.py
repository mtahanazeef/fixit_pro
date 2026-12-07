r"""Rebuild every public provider listing in the EMULATOR.

Use it once if providers were approved before Phase 6, or if the emulator
data was imported without the listings:
    venv\Scripts\python.exe scripts\rebuild_listings.py
"""

import listings
from _emulator import init


def main():
    counts = listings.rebuild_all(init())
    print(f"Published {counts['published']}, removed {counts['removed']}.")


if __name__ == "__main__":
    main()
