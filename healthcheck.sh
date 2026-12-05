#!/bin/sh
# 按 /app/config 里的实际监听地址与端口探活：连上即视为健康
CFG="${NINJA_CONFIG:-/app/config/ninjadesktop/appconfig.yaml}"

PORT=$(awk '/^[[:space:]]*webui_port:/{print $2}' "$CFG" 2>/dev/null | tr -d '\r' | head -n1)
IP=$(awk '/^[[:space:]]*webui_listen:/{print $2}' "$CFG" 2>/dev/null | tr -d '\r' | head -n1)

PORT="${PORT:-${NINJA_WEBUI_PORT:-9190}}"
IP="${IP:-127.0.0.1}"

case "$IP" in
    ""|0.0.0.0|::|localhost) IP=127.0.0.1 ;;
esac

curl -s --max-time 3 -o /dev/null "http://${IP}:${PORT}/"
