#!/usr/bin/env bash

set -euo pipefail

if [[ "${EUID}" -ne 0 ]]; then
  echo "Please run this script as root."
  exit 1
fi

REALITY_SERVER_NAME="${REALITY_SERVER_NAME:-${1:-www.microsoft.com}}"
XRAY_PORT="${XRAY_PORT:-${2:-443}}"

echo "[1/7] Installing dependencies..."
if command -v apt-get >/dev/null 2>&1; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -y
  apt-get install -y curl ca-certificates openssl
elif command -v dnf >/dev/null 2>&1; then
  dnf install -y curl ca-certificates openssl
elif command -v yum >/dev/null 2>&1; then
  yum install -y curl ca-certificates openssl
else
  echo "Unsupported package manager. Please install curl, ca-certificates, and openssl manually."
  exit 1
fi

echo "[2/7] Installing Xray..."
bash <(curl -fsSL https://raw.githubusercontent.com/XTLS/Xray-install/main/install-release.sh) install -u root

echo "[3/7] Generating credentials..."
UUID="$(/usr/local/bin/xray uuid)"
KEY_OUTPUT="$(/usr/local/bin/xray x25519)"
PRIVATE_KEY="$(printf '%s\n' "${KEY_OUTPUT}" | awk -F': *' 'tolower($1) ~ /^private[[:space:]]*key$/ {print $2; exit}')"
PUBLIC_KEY="$(printf '%s\n' "${KEY_OUTPUT}" | awk -F': *' 'tolower($1) ~ /^public[[:space:]]*key$/ || tolower($1) ~ /^password[[:space:]]*\(publickey\)$/ {print $2; exit}')"
SHORT_ID="$(openssl rand -hex 8)"

if [[ -z "${PRIVATE_KEY}" || -z "${PUBLIC_KEY}" ]]; then
  echo "Failed to parse REALITY key pair from xray output:"
  printf '%s\n' "${KEY_OUTPUT}"
  exit 1
fi

echo "[4/7] Writing Xray config..."
install -d /usr/local/etc/xray
cat >/usr/local/etc/xray/config.json <<EOF
{
  "log": {
    "loglevel": "warning"
  },
  "inbounds": [
    {
      "listen": "0.0.0.0",
      "port": ${XRAY_PORT},
      "protocol": "vless",
      "settings": {
        "clients": [
          {
            "id": "${UUID}",
            "flow": "xtls-rprx-vision"
          }
        ],
        "decryption": "none"
      },
      "streamSettings": {
        "network": "tcp",
        "security": "reality",
        "realitySettings": {
          "show": false,
          "dest": "${REALITY_SERVER_NAME}:443",
          "serverNames": [
            "${REALITY_SERVER_NAME}"
          ],
          "privateKey": "${PRIVATE_KEY}",
          "shortIds": [
            "${SHORT_ID}"
          ]
        }
      }
    }
  ],
  "outbounds": [
    {
      "protocol": "freedom",
      "tag": "direct"
    },
    {
      "protocol": "blackhole",
      "tag": "block"
    }
  ]
}
EOF

echo "[5/7] Validating config..."
/usr/local/bin/xray run -test -config /usr/local/etc/xray/config.json

echo "[6/7] Starting service..."
systemctl enable xray
systemctl restart xray

echo "[7/7] Detecting public IPv4..."
PUBLIC_IP="$(curl -4 -fsSL ifconfig.me || true)"
if [[ -z "${PUBLIC_IP}" ]]; then
  PUBLIC_IP="$(hostname -I | awk '{print $1}')"
fi

echo
echo "Xray status:"
systemctl --no-pager --full status xray | sed -n '1,12p'
echo
echo "Client parameters:"
echo "Address: ${PUBLIC_IP}"
echo "Port: ${XRAY_PORT}"
echo "UUID: ${UUID}"
echo "Flow: xtls-rprx-vision"
echo "Security: reality"
echo "SNI: ${REALITY_SERVER_NAME}"
echo "Public Key: ${PUBLIC_KEY}"
echo "Short ID: ${SHORT_ID}"
echo "Fingerprint: chrome"
echo
echo "VLESS URL:"
echo "vless://${UUID}@${PUBLIC_IP}:${XRAY_PORT}?encryption=none&flow=xtls-rprx-vision&security=reality&sni=${REALITY_SERVER_NAME}&fp=chrome&pbk=${PUBLIC_KEY}&sid=${SHORT_ID}&type=tcp&headerType=none#xray-reality"
echo
echo "Make sure your cloud firewall/security group allows TCP port ${XRAY_PORT}."
