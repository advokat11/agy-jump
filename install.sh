#!/usr/bin/env bash
set -euo pipefail

SSH_HOST="${1:-jump}"
PORT="${2:-47891}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHARE_DIR="${HOME}/.local/share/agy-jump"
LOCAL_BIN="${HOME}/.local/bin"
UNIT_DIR="${HOME}/.config/systemd/user"
UNIT_FILE="${UNIT_DIR}/agy-jump-host.service"

echo "[1/5] Building pure-Blood binaries (agy-jump + portable agy-jump-client)..."
(
  cd "$SCRIPT_DIR"
  BLOOD_CPU=generic blood build --opt 1 -o "$SCRIPT_DIR/agy-jump"
  BLOOD_CPU=generic blood build agy_jump.client.main --opt 1 -o "$SCRIPT_DIR/agy-jump-client"
)

echo "[2/5] Installing binaries into ${SHARE_DIR} and symlinks into ${LOCAL_BIN}..."
mkdir -p "$SHARE_DIR" "$LOCAL_BIN"
# Remove any legacy Python/C runtime files if upgrading from earlier prototype
rm -rf "$SHARE_DIR"/*.py "$SHARE_DIR/__pycache__" "$SHARE_DIR/agy-jump-fuse" "$LOCAL_BIN/agy-jump-fuse"

install -m 755 "$SCRIPT_DIR/agy-jump" "$SHARE_DIR/agy-jump"
install -m 755 "$SCRIPT_DIR/agy-jump-client" "$SHARE_DIR/agy-jump-client"

ln -sf "$SHARE_DIR/agy-jump" "$LOCAL_BIN/agy-jump"
ln -sf "$SHARE_DIR/agy-jump" "$LOCAL_BIN/agy-jump-host"
ln -sf "$SHARE_DIR/agy-jump" "$LOCAL_BIN/agy-jump-hook"
ln -sf "$SHARE_DIR/agy-jump" "$LOCAL_BIN/agy-jump-exec"

echo "[3/5] Installing systemd --user service (${UNIT_FILE})..."
mkdir -p "$UNIT_DIR"
cat > "$UNIT_FILE" <<EOF
[Unit]
Description=Antigravity CLI Bridge Host for ssh ${SSH_HOST} (agy-jump, pure Blood)
After=network-online.target

[Service]
Type=simple
Environment="PATH=${LOCAL_BIN}:/usr/local/bin:/usr/bin:/bin"
ExecStart=${LOCAL_BIN}/agy-jump-host serve --host ${SSH_HOST} --port ${PORT}
Restart=always
RestartSec=3

[Install]
WantedBy=default.target
EOF

systemctl --user daemon-reload
systemctl --user enable --now agy-jump-host.service
systemctl --user restart agy-jump-host.service

echo "[4/5] Deploying portable pure-Blood agy client & token to ${SSH_HOST}..."
"$LOCAL_BIN/agy-jump-host" install-jump --host "$SSH_HOST" --port "$PORT"

echo "[5/5] Waiting briefly for reverse SSH tunnel and running doctor..."
sleep 2
"$LOCAL_BIN/agy-jump-host" doctor --host "$SSH_HOST" --port "$PORT"
