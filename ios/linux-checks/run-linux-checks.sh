#!/bin/bash
# Kontrole na Linuksie przed przebiegiem macOS (workflow ios-prebuild-checks.yml).
#
# Zakłada, że wcześniej wykonano `ios/python/build_python_bundle.py all`
# (ios/build/support/Python.xcframework i ios/build/python-app).
#
# Polecenia:
#   build-phase  — krok budowania Xcode (ios/scripts/install-python-in-app.sh) na
#                  prawdziwym Python.xcframework, z zastępnikiem plutil: plaster
#                  urządzenia i symulatora, dwukrotnie (budowanie przyrostowe),
#                  bez testów CPythona; jeśli jest ios/build/provider-packs, także
#                  wariant z paczkami wbudowanymi (PROGRAMISTA_PROVIDER_PACKS=bundled)
#   c            — warstwa C z CPythonem 3.13: start, 8 wątków naraz, błędy, .pyc
#   swift        — pakiet SwiftPM: ProgramistaKit + kod mostu aplikacji
#                  (ios/Programista/Bridge) + warstwa C + prawdziwy Python; wymaga
#                  Swift 6.3.3 (workflow: obraz swift:6.3.3-noble). Opcja --offline
#                  pomija kroki z siecią.
#   all          — wszystkie powyższe
set -euo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
BUILD="$REPO/ios/build"
CHECKS="$BUILD/linux-checks"
GLUE_DIR="$REPO/ios/Programista/Python"

python_config() {
  local py
  py=$(uv python find 3.13)
  "$py" - <<'EOF'
import sys
import sysconfig
print(sysconfig.get_paths()["include"])
print(sysconfig.get_config_var("LIBDIR"))
print(sysconfig.get_config_var("LDLIBRARY"))
print(sys.base_prefix)
EOF
}

prepare_python() {
  mapfile -t CONFIG < <(python_config)
  PY_INCLUDE=${CONFIG[0]}
  PY_LIBDIR=${CONFIG[1]}
  PY_LDLIBRARY=${CONFIG[2]}
  PY_PREFIX=${CONFIG[3]}
  echo "CPython: prefiks $PY_PREFIX, nagłówki $PY_INCLUDE, biblioteka $PY_LIBDIR/$PY_LDLIBRARY"
  # Układ zasobów jak w paczce .app: python/ (PYTHONHOME), app/, app_packages/.
  RES="$CHECKS/resources"
  rm -rf "$RES"
  mkdir -p "$RES"
  ln -s "$PY_PREFIX" "$RES/python"
  ln -s "$BUILD/python-app/app" "$RES/app"
  ln -s "$BUILD/python-app/app_packages" "$RES/app_packages"
}

check_build_phase() {
  local platform=$1 name=$2 packs=${3:-live}
  local bundle="$CHECKS/$name/Programista.app"
  local fakebin="$CHECKS/fakebin"
  mkdir -p "$bundle" "$fakebin"
  printf '#!/bin/sh\nexec python3 "%s" "$@"\n' "$REPO/ios/linux-checks/fake_plutil.py" > "$fakebin/plutil"
  chmod +x "$fakebin/plutil"

  for run in 1 2; do
    echo "--- $name: przebieg $run ---"
    PATH="$fakebin:$PATH" \
      PROJECT_DIR="$REPO/ios" \
      CODESIGNING_FOLDER_PATH="$bundle" \
      EFFECTIVE_PLATFORM_NAME="$platform" \
      ARCHS=arm64 \
      PRODUCT_BUNDLE_IDENTIFIER=io.github.syntezatorpl.programista \
      CODE_SIGNING_ALLOWED=NO \
      PROGRAMISTA_PROVIDER_PACKS="$packs" \
      bash "$REPO/ios/scripts/install-python-in-app.sh"
  done
  echo "Rozmiar paczki .app ($name): $(du -sh "$bundle" | cut -f1)"

  python3 - "$bundle" "$packs" <<'EOF'
import plistlib
import sys
from pathlib import Path

bundle = Path(sys.argv[1])
errors = []
frameworks = sorted((bundle / "Frameworks").glob("*.framework"))
fworks = sorted((bundle / "python").rglob("*.fwork"))
if not frameworks or len(frameworks) != len(fworks):
    errors.append(f"frameworki {len(frameworks)} != pliki .fwork {len(fworks)}")
for fwork in fworks:
    target = bundle / fwork.read_text().strip()
    if not target.is_file():
        errors.append(f"{fwork.name} wskazuje na brakujący {target}")
for framework in frameworks:
    info = plistlib.loads((framework / "Info.plist").read_bytes())
    executable = info.get("CFBundleExecutable")
    if executable != framework.stem or not (framework / executable).is_file():
        errors.append(f"{framework.name}: CFBundleExecutable={executable}")
    if not info.get("CFBundleIdentifier", "").startswith("io.github.syntezatorpl.programista."):
        errors.append(f"{framework.name}: CFBundleIdentifier={info.get('CFBundleIdentifier')}")
    origin = framework / f"{framework.stem}.origin"
    if not origin.is_file() or not (bundle / origin.read_text().strip()).is_file():
        errors.append(f"{framework.name}: zły plik .origin")
for required in ("python/lib/python3.13/os.py", "app/programista_bridge/bridge.py",
                 "app/tvguide_app/core/http.py", "app_packages/requests/__init__.py",
                 "app_packages/certifi/cacert.pem"):
    if not (bundle / required).is_file():
        errors.append(f"brak {required}")
for forbidden in ("app/tvguide_app/gui", "app/programista_bridge/pytest_plugin.py",
                  "app/programista_bridge/__main__.py"):
    if (bundle / forbidden).exists():
        errors.append(f"niepotrzebny {forbidden}")
leftovers = [str(p.relative_to(bundle)) for p in bundle.rglob("*.so")]
if leftovers:
    errors.append(f"pozostałe .so: {leftovers[:5]}")
names = [f.stem for f in frameworks]
for module in ("_ssl", "_sqlite3", "zlib", "pyexpat", "_hashlib"):
    if module not in names:
        errors.append(f"brak frameworka {module}")
# Odchudzenie: bez testów CPythona i modułów testowych.
stdlib = bundle / "python" / "lib" / "python3.13"
if (stdlib / "test").exists():
    errors.append("w paczce zostały testy CPythona (python/lib/python3.13/test)")
test_like = ("_test", "xxlimited", "_xxtestfuzz", "_ctypes_test", "xxsubtype")
leftover_tests = [f.name for f in frameworks if f.stem.startswith(test_like)]
leftover_tests += [p.name for p in (stdlib / "lib-dynload").glob("*") if p.name.startswith(test_like)]
if leftover_tests:
    errors.append(f"moduły testowe w paczce: {leftover_tests}")
unused = ("idlelib", "tkinter", "turtledemo", "turtle.py", "ensurepip", "venv", "pydoc_data")
leftover_unused = [name for name in unused if (stdlib / name).exists()]
if leftover_unused:
    errors.append(f"nieużywane moduły biblioteki standardowej w paczce: {leftover_unused}")
for needed in ("unittest/__init__.py", "json/__init__.py", "sqlite3/__init__.py", "importlib/__init__.py"):
    if not (stdlib / needed).is_file():
        errors.append(f"brak {needed} (odchudzanie usunęło za dużo)")
# Paczki dostawców: w wariancie domyślnym brak, we wbudowanym komplet z bundled.json.
packs_dir = bundle / "provider_packs"
if sys.argv[2] == "bundled":
    import json
    manifest = json.loads((packs_dir / "bundled.json").read_text(encoding="utf-8"))
    for kind, info in manifest["packs"].items():
        if not (packs_dir / kind / info["version"] / "pack.json").is_file():
            errors.append(f"brak wbudowanej paczki {kind} {info['version']}")
    if list(packs_dir.rglob("__pycache__")):
        errors.append("__pycache__ w paczkach wbudowanych")
    print(f"Paczki wbudowane: {sorted(manifest['packs'])}")
elif packs_dir.exists():
    errors.append("provider_packs w aplikacji w wariancie live")
privacy = [f.name for f in frameworks if (f / "PrivacyInfo.xcprivacy").is_file()]
print(f"Frameworki modułów: {len(frameworks)}; z manifestem prywatności: {privacy}")
print("Moduły: " + ", ".join(names))
if errors:
    print("BŁĘDY:\n- " + "\n- ".join(errors))
    sys.exit(1)
print("Układ paczki .app: OK")
EOF
}

run_build_phase() {
  check_build_phase -iphoneos device
  check_build_phase -iphonesimulator simulator
  if [ -f "$BUILD/provider-packs/bundled.json" ]; then
    check_build_phase -iphoneos device-bundled bundled
    # Przełączenie z powrotem na live w tej samej paczce usuwa provider_packs.
    check_build_phase -iphoneos device-bundled live
  else
    echo "Brak $BUILD/provider-packs — wariant z paczkami wbudowanymi pominięty."
  fi
}

run_c() {
  prepare_python
  cc -std=gnu17 -Wall -Wextra -Werror -isystem "$PY_INCLUDE" -I "$GLUE_DIR" \
    "$GLUE_DIR/ProgramistaPython.c" "$REPO/ios/linux-checks/glue_driver.c" \
    -L "$PY_LIBDIR" -lpython3.13 -Wl,-rpath,"$PY_LIBDIR" -lpthread -ldl -lm \
    -o "$CHECKS/glue-driver"
  rm -rf "$CHECKS/work-c"
  mkdir -p "$CHECKS/work-c"
  find -L "$RES/app" "$RES/app_packages" -name __pycache__ -prune -exec rm -rf {} +
  "$CHECKS/glue-driver" "$RES" "$CHECKS/work-c"
  # Kod bajtowy trafił do katalogu cache, a nie obok źródeł aplikacji.
  local pyc in_resources
  pyc=$(find "$CHECKS/work-c/pycache" -name '*.pyc' | wc -l)
  in_resources=$(find -L "$RES/app" "$RES/app_packages" -name '*.pyc' | wc -l)
  echo "Pliki .pyc w katalogu cache: $pyc; obok źródeł aplikacji: $in_resources"
  if [ "$pyc" -eq 0 ] || [ "$in_resources" -ne 0 ]; then
    echo "BŁĄD: .pyc poza katalogiem cache albo brak .pyc" >&2
    exit 1
  fi
}

run_swift() {
  prepare_python
  swift --version
  # Pakiet SwiftPM składany na potrzeby kontroli: ProgramistaKit (zależność lokalna),
  # warstwa C jako cel C i kod mostu aplikacji z ios/Programista/Bridge (kopie plików,
  # tryb języka Swift 6 — ostrzejszy niż tryb 5 celu aplikacji w Xcode).
  local pkg="$CHECKS/swift-package"
  rm -rf "$pkg"
  mkdir -p "$pkg/Sources/ProgramistaPython/include" "$pkg/Sources/AppBridgeCheck"
  cp "$GLUE_DIR/ProgramistaPython.c" "$pkg/Sources/ProgramistaPython/"
  cp "$GLUE_DIR/ProgramistaPython.h" "$pkg/Sources/ProgramistaPython/include/"
  cp "$REPO"/ios/Programista/Bridge/*.swift "$pkg/Sources/AppBridgeCheck/"
  cp "$REPO"/ios/linux-checks/SwiftDriver/*.swift "$pkg/Sources/AppBridgeCheck/"
  cat > "$pkg/Package.swift" <<MANIFEST
// swift-tools-version: 6.0
// Wygenerowane przez ios/linux-checks/run-linux-checks.sh — nie edytować.
import PackageDescription

let package = Package(
    name: "AppBridgeCheck",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "$REPO/ios/ProgramistaKit")],
    targets: [
        .target(
            name: "ProgramistaPython",
            path: "Sources/ProgramistaPython",
            cSettings: [.unsafeFlags(["-std=gnu17", "-isystem", "$PY_INCLUDE"])],
            linkerSettings: [.unsafeFlags(["-L$PY_LIBDIR", "-lpython3.13", "-Xlinker", "-rpath", "-Xlinker", "$PY_LIBDIR"])]
        ),
        .executableTarget(
            name: "AppBridgeCheck",
            dependencies: ["ProgramistaPython", .product(name: "ProgramistaKit", package: "ProgramistaKit")],
            path: "Sources/AppBridgeCheck"
        ),
    ]
)
MANIFEST
  (cd "$pkg" && swift build -Xswiftc -warnings-as-errors)
  rm -rf "$CHECKS/work-swift"
  mkdir -p "$CHECKS/work-swift"
  local packs=(--fixtures "$REPO/ios/ProgramistaKit/Fixtures")
  if [ -f "$BUILD/provider-packs/bundled.json" ]; then
    packs+=(--bundled-packs "$BUILD/provider-packs")
  fi
  "$pkg/.build/debug/AppBridgeCheck" "$RES" "$CHECKS/work-swift" "${packs[@]}" "$@"
}

mkdir -p "$CHECKS"
case "${1:-all}" in
  build-phase) run_build_phase ;;
  c) run_c ;;
  swift) shift; run_swift "$@" ;;
  all) run_build_phase; run_c; run_swift ;;
  *) echo "Nieznane polecenie: $1" >&2; exit 2 ;;
esac
