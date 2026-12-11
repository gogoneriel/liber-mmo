#!/usr/bin/env bash
# Stage LiberEther desktop releases (Windows, macOS, Linux), pack the archives,
# and emit version.json with per-file sha256 entries for partial updates.
#
# Usage:
#   tools/pack_desktop_release.sh \
#     --build 8 \
#     --windows-exe build/desktop-8/staging/liber-mmo_windows.exe \
#     --windows-pck build/desktop-8/staging/liber-mmo_windows.pck \
#     --out build/desktop-8 \
#     [--launcher-exe build/desktop-8/staging/LiberEther.exe] \
#     [--mac-game build/desktop-8/staging/liber-mmo_macos_game.zip] \
#     [--launcher-mac build/desktop-8/staging/LiberEther.app] \
#     [--linux-bin build/desktop-8/staging/liber-mmo_linux.x86_64] \
#     [--linux-pck build/desktop-8/staging/liber-mmo_linux.pck] \
#     [--launcher-linux build/desktop-8/staging/LiberEther.x86_64] \
#     [--icon tools/launcher/icon.svg] \
#     [--cdn-prefix https://wallet.liberether.com/downloads/liberether]
#
# Writes:
#   $OUT/release/{build.txt,LiberEther.exe,game/...}   staged Windows install tree
#   $OUT/liber-mmo_windows.zip                         cold install + launcher
#   $OUT/liber-mmo_macos.zip                           when --mac-game is passed
#   $OUT/liber-mmo_linux.tar.gz                        when --linux-bin is passed
#   $OUT/files/…                                       individual delta files
#   $OUT/version.json                                  ready to publish to the wallet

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
    --icon) ICON_FILE="${2:-}"; shift 2 ;;
    --cdn-prefix) CDN_PREFIX="${2:-}"; shift 2 ;;
    -h|--help)
      sed -n '2,26p' "$0"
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
mkdir -p "$REL/game" "$FILES"

printf '%s' "$BUILD" > "$REL/build.txt"
cp -f "$WIN_EXE" "$REL/game/liber-mmo_windows.exe"
cp -f "$WIN_PCK" "$REL/game/liber-mmo_windows.pck"

WIN_ZIP_ITEMS=(build.txt game)
if [[ -n "$LAUNCHER_EXE" && -f "$LAUNCHER_EXE" ]]; then
  cp -f "$LAUNCHER_EXE" "$REL/LiberEther.exe"
  WIN_ZIP_ITEMS+=(LiberEther.exe)
fi

# Cold-install Windows zip (includes LiberEther.exe; the launcher skips it on self-update).
(
  cd "$REL"
  rm -f "../liber-mmo_windows.zip"
  zip -qr "../liber-mmo_windows.zip" "${WIN_ZIP_ITEMS[@]}"
)

# Individual Windows files for partial updates.
cp -f "$REL/build.txt" "$FILES/build.txt"
cp -f "$REL/game/liber-mmo_windows.exe" "$FILES/liber-mmo_windows.exe"
cp -f "$REL/game/liber-mmo_windows.pck" "$FILES/liber-mmo_windows.pck"

sha_of() { sha256sum "$1" | awk '{print $1}'; }
size_of() { wc -c < "$1" | tr -d ' '; }

sha_build=$(sha_of "$FILES/build.txt")
size_build=$(size_of "$FILES/build.txt")
sha_exe=$(sha_of "$FILES/liber-mmo_windows.exe")
size_exe=$(size_of "$FILES/liber-mmo_windows.exe")
sha_pck=$(sha_of "$FILES/liber-mmo_windows.pck")
size_pck=$(size_of "$FILES/liber-mmo_windows.pck")

if [[ -n "$MAC_GAME" && -e "$MAC_GAME" ]]; then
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

LINUX_URL_LINE=""
LINUX_FILES_BLOCK=""
if [[ -n "$LINUX_BIN" && -n "$LINUX_PCK" ]]; then
  if [[ ! -f "$LINUX_BIN" || ! -f "$LINUX_PCK" ]]; then
    echo "linux bin/pck missing" >&2
    exit 1
  fi
  LINUX_REL="$OUT/linux_release"
  rm -rf "$LINUX_REL"
  mkdir -p "$LINUX_REL/game"
  printf '%s' "$BUILD" > "$LINUX_REL/build.txt"
  cp -f "$LINUX_BIN" "$LINUX_REL/game/liber-mmo_linux.x86_64"
  chmod 0755 "$LINUX_REL/game/liber-mmo_linux.x86_64"
  cp -f "$LINUX_PCK" "$LINUX_REL/game/liber-mmo_linux.pck"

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
  sha_lin_bin=$(sha_of "$FILES/liber-mmo_linux.x86_64")
  size_lin_bin=$(size_of "$FILES/liber-mmo_linux.x86_64")
  sha_lin_pck=$(sha_of "$FILES/liber-mmo_linux.pck")
  size_lin_pck=$(size_of "$FILES/liber-mmo_linux.pck")

  LINUX_URL_LINE=$(cat <<EOF
  "linux": "${CDN_PREFIX}/liber-mmo_linux.tar.gz",
EOF
)
  LINUX_FILES_BLOCK=$(cat <<EOF
,
  "linux_files": [
    {
      "path": "build.txt",
      "url": "${CDN_PREFIX}/build.txt",
      "sha256": "${sha_build}",
      "size": ${size_build}
    },
    {
      "path": "game/liber-mmo_linux.x86_64",
      "url": "${CDN_PREFIX}/liber-mmo_linux.x86_64",
      "sha256": "${sha_lin_bin}",
      "size": ${size_lin_bin}
    },
    {
      "path": "game/liber-mmo_linux.pck",
      "url": "${CDN_PREFIX}/liber-mmo_linux.pck",
      "sha256": "${sha_lin_pck}",
      "size": ${size_lin_pck}
    }
  ]
EOF
)
fi

cat > "$OUT/version.json" <<EOF
{
  "build": "${BUILD}",
  "windows": "${CDN_PREFIX}/liber-mmo_windows.zip",
  "mac": "${CDN_PREFIX}/liber-mmo_macos.zip",
${LINUX_URL_LINE}
  "windows_files": [
    {
      "path": "build.txt",
      "url": "${CDN_PREFIX}/build.txt",
      "sha256": "${sha_build}",
      "size": ${size_build}
    },
    {
      "path": "game/liber-mmo_windows.exe",
      "url": "${CDN_PREFIX}/liber-mmo_windows.exe",
      "sha256": "${sha_exe}",
      "size": ${size_exe}
    },
    {
      "path": "game/liber-mmo_windows.pck",
      "url": "${CDN_PREFIX}/liber-mmo_windows.pck",
      "sha256": "${sha_pck}",
      "size": ${size_pck}
    }
  ]${LINUX_FILES_BLOCK}
}
EOF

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
