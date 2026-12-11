#!/usr/bin/env bash
# Stage a LiberEther desktop release folder, zip it, and emit version.json
# with per-file sha256 entries for the launcher's partial-update path.
#
# Usage:
#   tools/pack_desktop_release.sh \
#     --build 7 \
#     --windows-exe build/liber-mmo_windows.exe \
#     --windows-pck build/liber-mmo_windows.pck \
#     --out build/desktop-7 \
#     [--launcher-exe path/to/LiberEther.exe] \
#     [--mac-game path/to/LiberEtherGame.app] \
#     [--cdn-prefix https://wallet.liberether.com/downloads/liberether]
#
# Writes:
#   $OUT/release/{build.txt,game/...}   staged install tree (zip contents)
#   $OUT/liber-mmo_windows.zip
#   $OUT/files/…                        individual uploadables
#   $OUT/version.json                   ready to publish to the CDN

set -euo pipefail

BUILD=""
WIN_EXE=""
WIN_PCK=""
OUT=""
LAUNCHER_EXE=""
MAC_GAME=""
CDN_PREFIX="https://wallet.liberether.com/downloads/liberether"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --build) BUILD="${2:-}"; shift 2 ;;
    --windows-exe) WIN_EXE="${2:-}"; shift 2 ;;
    --windows-pck) WIN_PCK="${2:-}"; shift 2 ;;
    --out) OUT="${2:-}"; shift 2 ;;
    --launcher-exe) LAUNCHER_EXE="${2:-}"; shift 2 ;;
    --mac-game) MAC_GAME="${2:-}"; shift 2 ;;
    --cdn-prefix) CDN_PREFIX="${2:-}"; shift 2 ;;
    -h|--help)
      sed -n '2,20p' "$0"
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
if [[ -n "$LAUNCHER_EXE" && -f "$LAUNCHER_EXE" ]]; then
  cp -f "$LAUNCHER_EXE" "$REL/LiberEther.exe"
fi

# Cold-install zip (launcher itself is excluded from extract on update).
(
  cd "$REL"
  rm -f "../liber-mmo_windows.zip"
  zip -qr "../liber-mmo_windows.zip" build.txt game
)

# Individual files for partial updates.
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

MAC_BLOCK=""
if [[ -n "$MAC_GAME" && -e "$MAC_GAME" ]]; then
  MAC_REL="$OUT/mac_release"
  mkdir -p "$MAC_REL/game"
  printf '%s' "$BUILD" > "$MAC_REL/build.txt"
  rm -rf "$MAC_REL/game/LiberEtherGame.app"
  if [[ -d "$MAC_GAME" ]]; then
    cp -a "$MAC_GAME" "$MAC_REL/game/LiberEtherGame.app"
  else
    # Assume a zip of the .app
    mkdir -p "$MAC_REL/game"
    unzip -qo "$MAC_GAME" -d "$MAC_REL/game"
  fi
  (
    cd "$MAC_REL"
    rm -f "../liber-mmo_macos.zip"
    zip -qry "../liber-mmo_macos.zip" build.txt game
  )
  # Flatten mac payload for per-file listing is awkward (.app tree).
  # Keep zip-only for mac until the launcher grows recursive mac_files support.
  MAC_BLOCK=$(cat <<EOF
  "mac": "${CDN_PREFIX}/liber-mmo_macos.zip",
EOF
)
else
  MAC_BLOCK=$(cat <<EOF
  "mac": "${CDN_PREFIX}/liber-mmo_macos.zip",
EOF
)
fi

cat > "$OUT/version.json" <<EOF
{
  "build": "${BUILD}",
  "windows": "${CDN_PREFIX}/liber-mmo_windows.zip",
${MAC_BLOCK}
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
  ]
}
EOF

echo "staged: $REL"
echo "zip:    $OUT/liber-mmo_windows.zip ($(du -h "$OUT/liber-mmo_windows.zip" | awk '{print $1}'))"
echo "files:  $FILES"
echo "manifest: $OUT/version.json"
cat "$OUT/version.json"
