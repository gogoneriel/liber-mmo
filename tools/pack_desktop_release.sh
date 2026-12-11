#!/usr/bin/env bash
# Stage LiberEther desktop releases (Windows, macOS, Linux), split each game .pck
# into a tiny code/UI pack (~8 MB) + deterministic heavy assets pack (~1.16 GB),
# pack cold-install archives, and emit version.json with per-file SHA-256 entries
# and community patch notes from tools/releases.json.
#
# Usage:
#   tools/pack_desktop_release.sh \
#     --build 10 \
#     --windows-exe build/desktop-10/staging/liber-mmo_windows.exe \
#     --windows-pck build/desktop-10/staging/liber-mmo_windows.pck \
#     --out build/desktop-10 \
#     [--launcher-exe build/desktop-10/staging/LiberEther.exe] \
#     [--mac-game build/desktop-10/staging/liber-mmo_macos_game.zip] \
#     [--launcher-mac build/desktop-10/staging/LiberEther.app] \
#     [--linux-bin build/desktop-10/staging/liber-mmo_linux.x86_64] \
#     [--linux-pck build/desktop-10/staging/liber-mmo_linux.pck] \
#     [--launcher-linux build/desktop-10/staging/LiberEther.x86_64] \
#     [--releases tools/releases.json] \
#     [--icon tools/launcher/icon.svg] \
#     [--cdn-prefix https://wallet.liberether.com/downloads/liberether]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD=""
WIN_EXE=""
WIN_PCK=""
OUT=""
LAUNCHER_EXE=""
MAC_GAME=""
LAUNCHER_MAC=""
LINUX_BIN=""
LINUX_PCK=""
LAUNCHER_LINUX=""
RELEASES_JSON="${SCRIPT_DIR}/releases.json"
ICON_FILE="${SCRIPT_DIR}/launcher/icon.svg"
CDN_PREFIX="https://wallet.liberether.com/downloads/liberether"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --build) BUILD="${2:-}"; shift 2 ;;
    --windows-exe) WIN_EXE="${2:-}"; shift 2 ;;
    --windows-pck) WIN_PCK="${2:-}"; shift 2 ;;
    --out) OUT="${2:-}"; shift 2 ;;
    --launcher-exe) LAUNCHER_EXE="${2:-}"; shift 2 ;;
    --mac-game) MAC_GAME="${2:-}"; shift 2 ;;
    --launcher-mac) LAUNCHER_MAC="${2:-}"; shift 2 ;;
    --linux-bin) LINUX_BIN="${2:-}"; shift 2 ;;
    --linux-pck) LINUX_PCK="${2:-}"; shift 2 ;;
    --launcher-linux) LAUNCHER_LINUX="${2:-}"; shift 2 ;;
    --releases) RELEASES_JSON="${2:-}"; shift 2 ;;
    --icon) ICON_FILE="${2:-}"; shift 2 ;;
    --cdn-prefix) CDN_PREFIX="${2:-}"; shift 2 ;;
    -h|--help)
      sed -n '2,23p' "$0"
      exit 0
      ;;
    *)
      echo "unknown arg: $1" >&2
      exit 2
      ;;
  esac
done

if [[ -z "$BUILD" || -z "$WIN_EXE" || -z "$WIN_PCK" || -z "$OUT" ]]; then
  echo "required: --build --windows-exe --windows-pck --out" >&2
  exit 2
fi
if [[ ! -f "$WIN_EXE" || ! -f "$WIN_PCK" ]]; then
  echo "windows exe/pck missing" >&2
  exit 1
fi

CDN_PREFIX="${CDN_PREFIX%/}"
REL="$OUT/release"
FILES="$OUT/files"
rm -rf "$REL" "$FILES"
mkdir -p "$REL/game" "$FILES"

printf '%s' "$BUILD" > "$REL/build.txt"
cp -f "$WIN_EXE" "$REL/game/liber-mmo_windows.exe"

echo "Splitting Windows PCK into lightweight code pack + cached assets pack..."
python3 "${SCRIPT_DIR}/split_pck.py" \
  "$WIN_PCK" \
  "$REL/game/liber-mmo_windows.pck" \
  "$REL/game/liber-mmo_assets.pck"

WIN_ZIP_ITEMS=(build.txt game)
if [[ -n "$LAUNCHER_EXE" && -f "$LAUNCHER_EXE" ]]; then
  cp -f "$LAUNCHER_EXE" "$REL/LiberEther.exe"
  WIN_ZIP_ITEMS+=(LiberEther.exe)
fi

(
  cd "$REL"
  rm -f "../liber-mmo_windows.zip"
  zip -qr "../liber-mmo_windows.zip" "${WIN_ZIP_ITEMS[@]}"
)

# Delta files for Windows (assets pack is shared with Linux when SHA-256 matches).
cp -f "$REL/build.txt" "$FILES/build.txt"
cp -f "$REL/game/liber-mmo_windows.exe" "$FILES/liber-mmo_windows.exe"
cp -f "$REL/game/liber-mmo_windows.pck" "$FILES/liber-mmo_windows.pck"
cp -f "$REL/game/liber-mmo_assets.pck" "$FILES/liber-mmo_assets.pck"

HAS_MAC=0
if [[ -n "$MAC_GAME" && -e "$MAC_GAME" ]]; then
  HAS_MAC=1
  MAC_REL="$OUT/mac_release"
  rm -rf "$MAC_REL"
  mkdir -p "$MAC_REL/game"
  printf '%s' "$BUILD" > "$MAC_REL/build.txt"
  if [[ -d "$MAC_GAME" ]]; then
    cp -a "$MAC_GAME" "$MAC_REL/game/LiberEtherGame.app"
  else
    TMP_MAC="$OUT/_mac_unpack"
    rm -rf "$TMP_MAC"
    mkdir -p "$TMP_MAC"
    unzip -qo "$MAC_GAME" -d "$TMP_MAC"
    APP_FOUND="$(find "$TMP_MAC" -maxdepth 2 -name '*.app' -type d | head -n 1)"
    if [[ -n "$APP_FOUND" ]]; then
      cp -a "$APP_FOUND" "$MAC_REL/game/LiberEtherGame.app"
    else
      echo "no .app found inside $MAC_GAME" >&2
      exit 1
    fi
    rm -rf "$TMP_MAC"
  fi

  MAC_RES_DIR="$MAC_REL/game/LiberEtherGame.app/Contents/Resources"
  MAC_FULL_PCK="$(find "$MAC_RES_DIR" -maxdepth 1 -name '*.pck' -type f | head -n 1)"
  if [[ -n "$MAC_FULL_PCK" ]]; then
    MAC_PCK_NAME="$(basename "$MAC_FULL_PCK")"
    echo "Splitting macOS PCK ($MAC_PCK_NAME)..."
    python3 "${SCRIPT_DIR}/split_pck.py" \
      "$MAC_FULL_PCK" \
      "$MAC_RES_DIR/${MAC_PCK_NAME}.code" \
      "$MAC_RES_DIR/liber-mmo_assets.pck"
    mv -f "$MAC_RES_DIR/${MAC_PCK_NAME}.code" "$MAC_FULL_PCK"
    cp -f "$MAC_FULL_PCK" "$FILES/liber-mmo_macos.pck"
    cp -f "$MAC_RES_DIR/liber-mmo_assets.pck" "$FILES/liber-mmo_macos_assets.pck"
  fi
  MAC_BIN="$(find "$MAC_REL/game/LiberEtherGame.app/Contents/MacOS" -maxdepth 1 -type f | head -n 1)"
  if [[ -n "$MAC_BIN" ]]; then
    cp -f "$MAC_BIN" "$FILES/liber-mmo_macos_bin"
  fi

  MAC_ZIP_ITEMS=(build.txt game)
  if [[ -n "$LAUNCHER_MAC" && -e "$LAUNCHER_MAC" ]]; then
    if [[ -d "$LAUNCHER_MAC" ]]; then
      cp -a "$LAUNCHER_MAC" "$MAC_REL/LiberEther.app"
    else
      TMP_LMAC="$OUT/_lmac_unpack"
      rm -rf "$TMP_LMAC"
      mkdir -p "$TMP_LMAC"
      unzip -qo "$LAUNCHER_MAC" -d "$TMP_LMAC"
      LAPP_FOUND="$(find "$TMP_LMAC" -maxdepth 2 -name '*.app' -type d | head -n 1)"
      if [[ -n "$LAPP_FOUND" ]]; then
        cp -a "$LAPP_FOUND" "$MAC_REL/LiberEther.app"
      else
        echo "no launcher .app found inside $LAUNCHER_MAC" >&2
        exit 1
      fi
      rm -rf "$TMP_LMAC"
    fi
    MAC_ZIP_ITEMS+=(LiberEther.app)
  fi
  (
    cd "$MAC_REL"
    rm -f "../liber-mmo_macos.zip"
    zip -qry "../liber-mmo_macos.zip" "${MAC_ZIP_ITEMS[@]}"
  )
fi

HAS_LINUX=0
if [[ -n "$LINUX_BIN" && -n "$LINUX_PCK" ]]; then
  if [[ ! -f "$LINUX_BIN" || ! -f "$LINUX_PCK" ]]; then
    echo "linux bin/pck missing" >&2
    exit 1
  fi
  HAS_LINUX=1
  LINUX_REL="$OUT/linux_release"
  rm -rf "$LINUX_REL"
  mkdir -p "$LINUX_REL/game"
  printf '%s' "$BUILD" > "$LINUX_REL/build.txt"
  cp -f "$LINUX_BIN" "$LINUX_REL/game/liber-mmo_linux.x86_64"
  chmod 0755 "$LINUX_REL/game/liber-mmo_linux.x86_64"

  echo "Splitting Linux PCK into lightweight code pack + cached assets pack..."
  python3 "${SCRIPT_DIR}/split_pck.py" \
    "$LINUX_PCK" \
    "$LINUX_REL/game/liber-mmo_linux.pck" \
    "$LINUX_REL/game/liber-mmo_assets.pck"

  LINUX_TAR_ITEMS=(build.txt game)
  if [[ -n "$LAUNCHER_LINUX" && -f "$LAUNCHER_LINUX" ]]; then
    cp -f "$LAUNCHER_LINUX" "$LINUX_REL/LiberEther.x86_64"
    chmod 0755 "$LINUX_REL/LiberEther.x86_64"
    LINUX_TAR_ITEMS+=(LiberEther.x86_64)
  fi
  if [[ -n "$ICON_FILE" && -f "$ICON_FILE" ]]; then
    cp -f "$ICON_FILE" "$LINUX_REL/icon.svg"
    LINUX_TAR_ITEMS+=(icon.svg)
  fi

  cat > "$LINUX_REL/install.sh" <<'INSTALL_EOF'
#!/usr/bin/env bash
# Install LiberEther MMO on Linux and create the app-menu shortcut.
set -euo pipefail

SRC_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTALL_DIR="${LIBER_INSTALL_DIR:-$HOME/.local/share/liberether}"
APP_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
BIN_DIR="$HOME/.local/bin"

mkdir -p "$INSTALL_DIR/game" "$APP_DIR" "$BIN_DIR"

if [[ "$(readlink -f "$SRC_DIR")" != "$(readlink -f "$INSTALL_DIR")" ]]; then
  cp -f "$SRC_DIR/build.txt" "$INSTALL_DIR/build.txt"
  cp -f "$SRC_DIR/LiberEther.x86_64" "$INSTALL_DIR/LiberEther.x86_64"
  cp -f "$SRC_DIR/game/liber-mmo_linux.x86_64" "$INSTALL_DIR/game/liber-mmo_linux.x86_64"
  cp -f "$SRC_DIR/game/liber-mmo_linux.pck" "$INSTALL_DIR/game/liber-mmo_linux.pck"
  if [[ -f "$SRC_DIR/game/liber-mmo_assets.pck" ]]; then
    cp -f "$SRC_DIR/game/liber-mmo_assets.pck" "$INSTALL_DIR/game/liber-mmo_assets.pck"
  fi
  if [[ -f "$SRC_DIR/icon.svg" ]]; then
    cp -f "$SRC_DIR/icon.svg" "$INSTALL_DIR/icon.svg"
  fi
fi

chmod 0755 "$INSTALL_DIR/LiberEther.x86_64" "$INSTALL_DIR/game/liber-mmo_linux.x86_64"
ln -sfn "$INSTALL_DIR/LiberEther.x86_64" "$BIN_DIR/liberether-mmo"

ICON_LINE="applications-games"
if [[ -f "$INSTALL_DIR/icon.svg" ]]; then
  ICON_LINE="$INSTALL_DIR/icon.svg"
fi

cat > "$APP_DIR/liberether-mmo.desktop" <<DESKTOP_EOF
[Desktop Entry]
Type=Application
Name=LiberEther MMO
Comment=Play LiberEther MMO
Exec=$INSTALL_DIR/LiberEther.x86_64
Path=$INSTALL_DIR
Icon=$ICON_LINE
Terminal=false
Categories=Game;
StartupWMClass=Godot_Engine
DESKTOP_EOF

if command -v update-desktop-database >/dev/null 2>&1; then
  update-desktop-database "$APP_DIR" >/dev/null 2>&1 || true
fi

echo "LiberEther MMO instalado em $INSTALL_DIR"
echo "Abra pelo menu de aplicativos (LiberEther MMO) ou rode: $INSTALL_DIR/LiberEther.x86_64"
INSTALL_EOF
  chmod 0755 "$LINUX_REL/install.sh"
  LINUX_TAR_ITEMS+=(install.sh)

  (
    cd "$LINUX_REL"
    rm -f "../liber-mmo_linux.tar.gz"
    tar -czf "../liber-mmo_linux.tar.gz" "${LINUX_TAR_ITEMS[@]}"
  )

  cp -f "$LINUX_REL/game/liber-mmo_linux.x86_64" "$FILES/liber-mmo_linux.x86_64"
  cp -f "$LINUX_REL/game/liber-mmo_linux.pck" "$FILES/liber-mmo_linux.pck"
  # Reuse shared liber-mmo_assets.pck if byte-identical to Windows; otherwise emit linux copy.
  if ! cmp -s "$LINUX_REL/game/liber-mmo_assets.pck" "$FILES/liber-mmo_assets.pck"; then
    cp -f "$LINUX_REL/game/liber-mmo_assets.pck" "$FILES/liber-mmo_linux_assets.pck"
  fi
fi

# Generate version.json cleanly via Python (valid JSON + releases changelog + delta manifests).
python3 - "$BUILD" "$CDN_PREFIX" "$FILES" "$OUT/version.json" "$RELEASES_JSON" "$HAS_LINUX" "$HAS_MAC" "$OUT" <<'PY_EOF'
import hashlib
import json
import os
import sys

build, cdn, files_dir, out_json, releases_path, has_linux, has_mac, out_root = sys.argv[1:9]
has_linux = has_linux == "1"
has_mac = has_mac == "1"

def entry(rel_path: str, file_name: str) -> dict:
    full = os.path.join(files_dir, file_name)
    h = hashlib.sha256()
    with open(full, "rb") as f:
        while True:
            chunk = f.read(1024 * 1024)
            if not chunk:
                break
            h.update(chunk)
    return {
        "path": rel_path,
        "url": f"{cdn}/{file_name}",
        "sha256": h.hexdigest(),
        "size": os.path.getsize(full),
    }

manifest = {
    "build": build,
    "patch_split": True,
    "windows": f"{cdn}/liber-mmo_windows.zip",
    "mac": f"{cdn}/liber-mmo_macos.zip",
}
if has_linux:
    manifest["linux"] = f"{cdn}/liber-mmo_linux.tar.gz"

manifest["windows_files"] = [
    entry("build.txt", "build.txt"),
    entry("game/liber-mmo_windows.exe", "liber-mmo_windows.exe"),
    entry("game/liber-mmo_windows.pck", "liber-mmo_windows.pck"),
    entry("game/liber-mmo_assets.pck", "liber-mmo_assets.pck"),
]

if has_linux:
    lin_assets = "liber-mmo_linux_assets.pck" if os.path.isfile(os.path.join(files_dir, "liber-mmo_linux_assets.pck")) else "liber-mmo_assets.pck"
    manifest["linux_files"] = [
        entry("build.txt", "build.txt"),
        entry("game/liber-mmo_linux.x86_64", "liber-mmo_linux.x86_64"),
        entry("game/liber-mmo_linux.pck", "liber-mmo_linux.pck"),
        entry("game/liber-mmo_assets.pck", lin_assets),
    ]

if has_mac:
    mac_res = os.path.join(out_root, "mac_release/game/LiberEtherGame.app/Contents/Resources")
    mac_pck_name = "LiberEther MMO.pck"
    if os.path.isdir(mac_res):
        for fn in sorted(os.listdir(mac_res)):
            if fn.endswith(".pck") and fn != "liber-mmo_assets.pck":
                mac_pck_name = fn
                break
    mac_bin_dir = os.path.join(out_root, "mac_release/game/LiberEtherGame.app/Contents/MacOS")
    mac_bin_name = "LiberEtherGame"
    if os.path.isdir(mac_bin_dir):
        for fn in sorted(os.listdir(mac_bin_dir)):
            if os.path.isfile(os.path.join(mac_bin_dir, fn)):
                mac_bin_name = fn
                break
    mac_files = [entry("build.txt", "build.txt")]
    if os.path.isfile(os.path.join(files_dir, "liber-mmo_macos_bin")):
        mac_files.append(entry(f"game/LiberEtherGame.app/Contents/MacOS/{mac_bin_name}", "liber-mmo_macos_bin"))
    if os.path.isfile(os.path.join(files_dir, "liber-mmo_macos.pck")):
        mac_files.append(entry(f"game/LiberEtherGame.app/Contents/Resources/{mac_pck_name}", "liber-mmo_macos.pck"))
    if os.path.isfile(os.path.join(files_dir, "liber-mmo_macos_assets.pck")):
        mac_files.append(entry("game/LiberEtherGame.app/Contents/Resources/liber-mmo_assets.pck", "liber-mmo_macos_assets.pck"))
    if len(mac_files) > 1:
        manifest["mac_files"] = mac_files

if os.path.isfile(releases_path):
    with open(releases_path, "r", encoding="utf-8") as rf:
        releases = json.load(rf)
        if isinstance(releases, list):
            manifest["releases"] = releases

with open(out_json, "w", encoding="utf-8") as wf:
    json.dump(manifest, wf, indent=2, ensure_ascii=False)
    wf.write("\n")
PY_EOF

echo "staged:   $REL"
echo "windows:  $OUT/liber-mmo_windows.zip ($(du -h "$OUT/liber-mmo_windows.zip" | awk '{print $1}'))"
if [[ -f "$OUT/liber-mmo_macos.zip" ]]; then
  echo "macos:    $OUT/liber-mmo_macos.zip ($(du -h "$OUT/liber-mmo_macos.zip" | awk '{print $1}'))"
fi
if [[ -f "$OUT/liber-mmo_linux.tar.gz" ]]; then
  echo "linux:    $OUT/liber-mmo_linux.tar.gz ($(du -h "$OUT/liber-mmo_linux.tar.gz" | awk '{print $1}'))"
fi
echo "files:    $FILES"
echo "manifest: $OUT/version.json"
cat "$OUT/version.json"
