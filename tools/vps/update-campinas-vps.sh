#!/usr/bin/env bash
# Fast idempotent update for the dedicated Campinas VPS (play.liberether.com).
# Pulls latest origin/main into /opt/liber-mmo, re-imports Godot class cache,
# restarts War (UDP 7777) + the Infinity Tower PvE (UDP 7778) and PvP
# (UDP 7779) servers, and
# prints live unit status + active BUILD_ID.
#
# Usage (as root on VPS):
#   bash /opt/liber-mmo/tools/vps/update-campinas-vps.sh
set -euo pipefail

APP_DIR="${APP_DIR:-/opt/liber-mmo}"
GODOT_BIN="${GODOT_BIN:-/usr/local/bin/godot46}"

echo "[1/4] Fetching origin/main into ${APP_DIR}..."
git -C "$APP_DIR" fetch --depth 1 origin main
git -C "$APP_DIR" reset --hard origin/main
chown -R liber:liber "$APP_DIR"

BUILD_ID="$(grep -oE 'const BUILD_ID := "[^"]+"' "${APP_DIR}/scripts/game.gd" | head -n 1 || true)"
HEAD_SHA="$(git -C "$APP_DIR" rev-parse --short HEAD)"
echo "Synced HEAD=${HEAD_SHA} (${BUILD_ID})"

echo "[2/4] Refreshing Godot headless import & class cache..."
su -s /bin/bash liber -c "${GODOT_BIN} --headless --path '${APP_DIR}' --import"

echo "[3/4] Updating systemd unit files & restarting War + Tower PvE + Tower PvP..."
install -m 0644 "${APP_DIR}/tools/vps/liber-war.service" /etc/systemd/system/liber-war.service
install -m 0644 "${APP_DIR}/tools/vps/liber-tower@.service" /etc/systemd/system/liber-tower@.service
install -m 0644 "${APP_DIR}/tools/vps/liber-tower-pvp.service" /etc/systemd/system/liber-tower-pvp.service
systemctl daemon-reload
systemctl restart liber-war.service
# Retire legacy private tower rooms 7780..7789 if still enabled. UDP 7779 is
# the PvP Tower now, so its old templated room must stop first.
for p in $(seq 7780 7789); do
  systemctl disable --now "liber-tower@${p}.service" 2>/dev/null || true
done
systemctl disable --now "liber-tower@7779.service" 2>/dev/null || true
systemctl enable --now "liber-tower@7778.service"
systemctl restart "liber-tower@7778.service"
systemctl enable --now liber-tower-pvp.service
systemctl restart liber-tower-pvp.service

echo "[4/4] Verifying active services & UDP ports..."
sleep 2
systemctl is-active --quiet liber-war.service
systemctl is-active --quiet liber-tower@7778.service
systemctl is-active --quiet liber-tower-pvp.service
ss -ulnp | grep -E ':(7777|7778|7779)\b' || true
systemctl list-units 'liber-*' --no-pager
echo "VPS update complete: ${HEAD_SHA} (${BUILD_ID})"
