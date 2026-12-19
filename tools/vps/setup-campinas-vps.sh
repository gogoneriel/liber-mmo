#!/usr/bin/env bash
# Idempotent bootstrap for a dedicated Ubuntu 24.04 LTS LiberEther MMO VPS
# (Campinas, BR — KVM 4: 4 vCPU, 16 GB RAM).
#
# Runs:
#   - 1x War server on UDP 7777 (up to 32 players)
#   - 1x Infinity Tower PvE on UDP 7778 (soft cap ~40)
#   - 1x Infinity Tower PvP on UDP 7779 (soft cap ~40)
#
# Usage (as root on the VPS):
#   LIBER_MMO_AUTH_SECRET=<64-hex> bash setup-campinas-vps.sh
set -euo pipefail

GODOT_VER="4.6.3-stable"
GODOT_ZIP="Godot_v${GODOT_VER}_linux.x86_64.zip"
GODOT_BIN="Godot_v${GODOT_VER}_linux.x86_64"
GODOT_URL="https://github.com/godotengine/godot/releases/download/${GODOT_VER}/${GODOT_ZIP}"
REPO_URL="${REPO_URL:-https://github.com/gogoneriel/liber-mmo.git}"
APP_DIR="/opt/liber-mmo"

echo "[1/7] Installing system packages..."
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -y -qq curl git unzip ufw ca-certificates libfontconfig1

echo "[2/7] Creating dedicated 'liber' system user..."
id -u liber >/dev/null 2>&1 || useradd --system --home "$APP_DIR" --shell /usr/sbin/nologin liber

echo "[3/7] Installing Godot ${GODOT_VER} headless binary..."
if [ ! -x /usr/local/bin/godot46 ]; then
  tmp_dir="$(mktemp -d)"
  curl -fsSL "$GODOT_URL" -o "${tmp_dir}/${GODOT_ZIP}"
  unzip -q -o "${tmp_dir}/${GODOT_ZIP}" -d "$tmp_dir"
  install -m 0755 "${tmp_dir}/${GODOT_BIN}" /usr/local/bin/godot46
  rm -rf "$tmp_dir"
fi

echo "[4/7] Syncing liber-mmo repository to ${APP_DIR}..."
if [ ! -d "${APP_DIR}/.git" ]; then
  git clone --depth 1 "$REPO_URL" "$APP_DIR"
else
  git -C "$APP_DIR" fetch --depth 1 origin main
  git -C "$APP_DIR" reset --hard origin/main
fi
chown -R liber:liber "$APP_DIR"
su -s /bin/bash liber -c "/usr/local/bin/godot46 --headless --path '$APP_DIR' --import"

echo "[5/7] Writing /etc/liber-mmo/auth.env and /etc/liber-mmo/gm.env..."
install -d -m 0750 -o root -g liber /etc/liber-mmo
install -d -m 0750 -o liber -g liber /var/lib/liber-mmo
if [ -n "${LIBER_MMO_AUTH_SECRET:-}" ]; then
  umask 027
  printf 'LIBER_MMO_AUTH_SECRET=%s\n' "$LIBER_MMO_AUTH_SECRET" > /etc/liber-mmo/auth.env
  chown root:liber /etc/liber-mmo/auth.env
  chmod 0640 /etc/liber-mmo/auth.env
elif [ ! -f /etc/liber-mmo/auth.env ]; then
  SECRET="$(openssl rand -hex 32)"
  umask 027
  printf 'LIBER_MMO_AUTH_SECRET=%s\n' "$SECRET" > /etc/liber-mmo/auth.env
  chown root:liber /etc/liber-mmo/auth.env
  chmod 0640 /etc/liber-mmo/auth.env
  echo "Generated new /etc/liber-mmo/auth.env — copy its LIBER_MMO_AUTH_SECRET into Vercel (Liberview)."
fi
if [ -n "${LIBER_GM_TOKEN:-}" ]; then
  umask 027
  printf 'LIBER_GM_TOKEN=%s\n' "$LIBER_GM_TOKEN" > /etc/liber-mmo/gm.env
  chown root:liber /etc/liber-mmo/gm.env
  chmod 0640 /etc/liber-mmo/gm.env
elif [ ! -f /etc/liber-mmo/gm.env ]; then
  GM_TOK="$(openssl rand -hex 32)"
  umask 027
  printf 'LIBER_GM_TOKEN=%s\n' "$GM_TOK" > /etc/liber-mmo/gm.env
  chown root:liber /etc/liber-mmo/gm.env
  chmod 0640 /etc/liber-mmo/gm.env
  echo "Generated new /etc/liber-mmo/gm.env — read LIBER_GM_TOKEN as root to sign in to the GM Panel."
fi

echo "[6/7] Applying UDP kernel tuning & UFW firewall (22/tcp, 7777/udp, 7778/udp, 7779/udp, 7780/udp)..."
install -m 0644 "${APP_DIR}/tools/vps/99-liber-mmo.conf" /etc/sysctl.d/99-liber-mmo.conf
sysctl --system >/dev/null
ufw allow 22/tcp
ufw allow 7777/udp
ufw allow 7778/udp
ufw allow 7779/udp
ufw allow 7780/udp
ufw --force enable

echo "[7/7] Installing & starting systemd services (MMORPG 7777 + Tower PvE 7778 + Tower PvP 7779 + Demo War 7780 + GM Panel 8787)..."
install -m 0644 "${APP_DIR}/tools/vps/liber-mmorpg.service" /etc/systemd/system/liber-mmorpg.service
install -m 0644 "${APP_DIR}/tools/vps/liber-tower@.service" /etc/systemd/system/liber-tower@.service
install -m 0644 "${APP_DIR}/tools/vps/liber-tower-pvp.service" /etc/systemd/system/liber-tower-pvp.service
install -m 0644 "${APP_DIR}/tools/vps/liber-war-demo.service" /etc/systemd/system/liber-war-demo.service
install -m 0644 "${APP_DIR}/tools/vps/liber-gm-panel.service" /etc/systemd/system/liber-gm-panel.service
install -m 0644 "${APP_DIR}/tools/vps/liber-mint-bridge.service" /etc/systemd/system/liber-mint-bridge.service
systemctl daemon-reload
systemctl enable --now liber-mmorpg.service
systemctl enable --now "liber-tower@7778.service"
systemctl enable --now liber-tower-pvp.service
systemctl enable --now liber-war-demo.service
systemctl enable --now liber-gm-panel.service
systemctl enable --now liber-mint-bridge.service

echo "Done. Active LiberEther MMO units:"
systemctl list-units 'liber-*' --no-pager
