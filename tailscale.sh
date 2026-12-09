#!/bin/bash
# Version: 3
# Changelog:
# - v1: Comando original en una sola línea dentro de sudo su -c.
# - v2: Creación explícita de /run/tailscale y /usr/local/tailscale, descarga segura de tarball, detección exacta de binarios extraídos, ejecución desacoplada de tailscaled con nohup y espera activa del socket antes de ejecutar tailscale up.
# - v3: Se agrega --tun=userspace-networking para compatibilidad con kernels antiguos de ChromeOS (ej. 3.8.11) donde CreateTUN falla con "file descriptor in bad state".

set -e

sudo bash -c '
set -e

INSTALL_DIR="/usr/local/tailscale"
RUN_DIR="/run/tailscale"
TMP_TGZ="/tmp/tailscale_latest_amd64.tgz"

mkdir -p "$INSTALL_DIR" "$RUN_DIR"

echo "[1/4] Descargando Tailscale (amd64)..."
curl -fsSL "https://pkgs.tailscale.com/stable/tailscale_latest_amd64.tgz" -o "$TMP_TGZ"

echo "[2/4] Extrayendo binarios..."
rm -rf "$INSTALL_DIR"/*
tar -xzf "$TMP_TGZ" -C "$INSTALL_DIR" --strip-components=1
rm -f "$TMP_TGZ"

chmod +x "$INSTALL_DIR/tailscale" "$INSTALL_DIR/tailscaled"

echo "[3/4] Iniciando tailscaled (userspace-networking)..."
pkill -f "$INSTALL_DIR/tailscaled" 2>/dev/null || true
rm -f "$RUN_DIR/tailscaled.sock"

nohup "$INSTALL_DIR/tailscaled" \
  --tun=userspace-networking \
  --socks5-server=localhost:1055 \
  --state="$INSTALL_DIR/tailscaled.state" \
  --socket="$RUN_DIR/tailscaled.sock" \
  >/tmp/tailscaled.log 2>&1 </dev/null &

for i in $(seq 1 15); do
  if [ -S "$RUN_DIR/tailscaled.sock" ]; then
    break
  fi
  sleep 1
done

if [ ! -S "$RUN_DIR/tailscaled.sock" ]; then
  echo "Error: tailscaled no creó el socket. Revisa /tmp/tailscaled.log:"
  cat /tmp/tailscaled.log
  exit 1
fi

echo "[4/4] Conectando Tailscale..."
"$INSTALL_DIR/tailscale" --socket="$RUN_DIR/tailscaled.sock" up
'
