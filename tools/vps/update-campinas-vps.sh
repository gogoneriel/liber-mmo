#!/usr/bin/env bash
# Fast idempotent update for the dedicated Campinas VPS (play.liberether.com).
# Pulls latest origin/main into /opt/liber-mmo, re-imports Godot class cache,
# backs up the persistent character/auction files, restarts the unified MMORPG
# server (UDP 7777: Castle + Hunting Zones + War field) and the Infinity Tower
# PvE (UDP 7778) and PvP (UDP 7779) servers, and prints live unit status +
# active BUILD_ID.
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

echo "[3/4] Backing up persistent roster/auction files, then restarting MMORPG + Tower PvE + Tower PvP..."
LIBER_HOME="$(getent passwd liber | cut -d: -f6)"
BACKUP_DIR="/var/backups/liber-mmo/$(date -u +%Y%m%dT%H%M%SZ)"
mkdir -p "$BACKUP_DIR"
if [ -n "$LIBER_HOME" ] && [ -d "$LIBER_HOME/.local/share/godot/app_userdata" ]; then
  find "$LIBER_HOME/.local/share/godot/app_userdata" -maxdepth 2 \
    \( -name 'server_roster*.cfg' -o -name 'server_auction*.cfg' -o -name 'server_names*.cfg' -o -name 'server_economy*.cfg' -o -name 'server_bug_reports*.cfg' -o -name 'server_bug_clips*.cfg' -o -name 'server_activity*.cfg' -o -name 'server_gm_*.cfg' -o -name 'server_mint_grants*.cfg' -o -name 'server_wallet_nfts*.cfg' -o -name 'wallets*.cfg' \) \
    -exec cp -a {} "$BACKUP_DIR"/ \; 2>/dev/null || true
fi
if [ -f /var/lib/liber-mmo/gm_panel.db ]; then
  cp -a /var/lib/liber-mmo/gm_panel.db "$BACKUP_DIR"/ 2>/dev/null || true
fi
echo "Backup written to ${BACKUP_DIR} ($(ls -1 "$BACKUP_DIR" | wc -l) files)"
install -d -m 0750 -o liber -g liber /var/lib/liber-mmo
if [ ! -f /etc/liber-mmo/gm.env ]; then
  install -d -m 0750 -o root -g liber /etc/liber-mmo
  GM_TOK="$(openssl rand -hex 32)"
  umask 027
  printf 'LIBER_GM_TOKEN=%s\n' "$GM_TOK" > /etc/liber-mmo/gm.env
  chown root:liber /etc/liber-mmo/gm.env
  chmod 0640 /etc/liber-mmo/gm.env
  echo "Generated new /etc/liber-mmo/gm.env for the GM Panel."
fi
install -m 0644 "${APP_DIR}/tools/vps/liber-mmorpg.service" /etc/systemd/system/liber-mmorpg.service
install -m 0644 "${APP_DIR}/tools/vps/liber-tower@.service" /etc/systemd/system/liber-tower@.service
install -m 0644 "${APP_DIR}/tools/vps/liber-tower-pvp.service" /etc/systemd/system/liber-tower-pvp.service
install -m 0644 "${APP_DIR}/tools/vps/liber-war-demo.service" /etc/systemd/system/liber-war-demo.service
install -m 0644 "${APP_DIR}/tools/vps/liber-gm-panel.service" /etc/systemd/system/liber-gm-panel.service
install -m 0644 "${APP_DIR}/tools/vps/liber-mint-bridge.service" /etc/systemd/system/liber-mint-bridge.service
if command -v ufw >/dev/null 2>&1; then
  ufw allow 7780/udp >/dev/null 2>&1 || true
fi
# The old War-only server shared UDP 7777; the unified MMORPG server replaces it.
systemctl disable --now liber-war.service 2>/dev/null || true
rm -f /etc/systemd/system/liber-war.service
systemctl daemon-reload
systemctl enable --now liber-mmorpg.service
systemctl restart liber-mmorpg.service
# Retire legacy private tower rooms 7780..7789 if still enabled. UDP 7779 is
# the PvP Tower and UDP 7780 is the Demo War Room now.
for p in $(seq 7780 7789); do
  systemctl disable --now "liber-tower@${p}.service" 2>/dev/null || true
done
systemctl disable --now "liber-tower@7779.service" 2>/dev/null || true
systemctl enable --now "liber-tower@7778.service"
systemctl restart "liber-tower@7778.service"
systemctl enable --now liber-tower-pvp.service
systemctl restart liber-tower-pvp.service
systemctl enable --now liber-war-demo.service
systemctl restart liber-war-demo.service
systemctl enable --now liber-gm-panel.service
systemctl restart liber-gm-panel.service
systemctl enable --now liber-mint-bridge.service
systemctl restart liber-mint-bridge.service

echo "[4/4] Verifying active services & UDP ports..."
sleep 2
systemctl is-active --quiet liber-mmorpg.service
systemctl is-active --quiet liber-tower@7778.service
systemctl is-active --quiet liber-tower-pvp.service
systemctl is-active --quiet liber-war-demo.service
systemctl is-active --quiet liber-gm-panel.service
systemctl is-active --quiet liber-mint-bridge.service
ss -ulnp | grep -E ':(7777|7778|7779|7780)\b' || true
systemctl list-units 'liber-*' --no-pager
echo "VPS update complete: ${HEAD_SHA} (${BUILD_ID})"
