"""Zastępnik `plutil` z macOS dla kontroli na Linuksie.

Obsługuje tylko wywołanie używane w ios/scripts/install-python-in-app.sh:
    plutil -replace <klucz> -string <wartość> <plik.plist>
"""

import plistlib
import sys


def main(argv: list[str]) -> int:
    if len(argv) != 5 or argv[0] != "-replace" or argv[2] != "-string":
        print(f"fake plutil: nieobsługiwane wywołanie: {argv}", file=sys.stderr)
        return 2
    key, value, path = argv[1], argv[3], argv[4]
    with open(path, "rb") as f:
        data = plistlib.load(f)
    data[key] = value
    with open(path, "wb") as f:
        plistlib.dump(data, f)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
