#!/bin/sh
# /app 版入口：二进制已随镜像打包在 /app/bin，配置/数据由 ./config ./local 映射
set -eu

APP_BIN="${NINJA_APP_BIN:-/app/bin/ninjadesktop-lite}"
KERNEL_BIN="${NINJA_KERNEL_BIN:-/app/bin/ninja-linux-amd64}"
CONFIG_SEED="${NINJA_CONFIG_SEED:-/etc/ninjadesktop/appconfig.example.yaml}"
CONFIG_TARGET="${NINJA_CONFIG:-/app/config/ninjadesktop/appconfig.yaml}"
START_ARGS="${NINJA_START_ARGS:---headless}"

log() { echo "[ninja] $*" >&2; }

# 1) 二进制检查（已随镜像打包，不需要额外映射）
for BIN in "$APP_BIN" "$KERNEL_BIN"; do
    if [ ! -f "$BIN" ]; then
        log "ERROR: bundled binary missing: $BIN"
        log "image was built without bin/ - rebuild the image from the repository"
        exit 1
    fi
    chmod 0755 "$BIN" 2>/dev/null || true
done
log "bin    : $APP_BIN"
log "kernel : $KERNEL_BIN"

# 2) 目录与配置（XDG_CONFIG_HOME=/app/config，目录映射内的文件可原子写）
mkdir -p "$(dirname "$CONFIG_TARGET")" /app/local /app/cache
if [ ! -f "$CONFIG_TARGET" ]; then
    if [ -f "$CONFIG_SEED" ]; then
        cp "$CONFIG_SEED" "$CONFIG_TARGET"
        log "config seeded from $CONFIG_SEED"
        log "IMPORTANT: edit ./config/ninjadesktop/appconfig.yaml and set webui_token"
    else
        log "ERROR: config not found: $CONFIG_TARGET"
        log "put appconfig.yaml into ./config/ninjadesktop/ (mapped to /app/config)"
        exit 1
    fi
fi

# 3) 桥接网络需监听 0.0.0.0；用写回而非 sed -i，不替换文件 inode
if [ "${NINJA_REWRITE_LISTEN:-0}" = "1" ]; then
    TMP=$(mktemp)
    sed -E \
        -e 's/^([[:space:]]*webui_listen:).*/\1 0.0.0.0/' \
        -e 's/^([[:space:]]*controller_addr:).*/\1 0.0.0.0:9799/' \
        "$CONFIG_TARGET" > "$TMP"
    cat "$TMP" > "$CONFIG_TARGET"
    rm -f "$TMP"
    log "listen addresses rewritten to 0.0.0.0 for bridge mode"
fi

PORT=$(awk '/^[[:space:]]*webui_port:/{print $2}' "$CONFIG_TARGET" 2>/dev/null | tr -d '\r' | head -n1)
if [ -n "${PORT:-}" ]; then
    export NINJA_WEBUI_PORT="$PORT"
fi

LISTEN=$(awk '/^[[:space:]]*webui_listen:/{print $2}' "$CONFIG_TARGET" 2>/dev/null | tr -d '\r' | head -n1)
log "HOME=$HOME  WORKDIR=/app"
log "config : $CONFIG_TARGET"
log "webui  : ${LISTEN:-0.0.0.0}:${NINJA_WEBUI_PORT}"
log "command: cd /app && $APP_BIN start ${START_ARGS}"

cd /app

# start 是前台命令；同时兼容「拉起后台服务后立即返回」的其它版本
# shellcheck disable=SC2086
"$APP_BIN" start ${START_ARGS} &
APP_PID=$!
START_TS=$(date +%s)

stop() {
    log "stopping..."
    trap - TERM INT
    kill -TERM "$APP_PID" 2>/dev/null || true
    "$APP_BIN" stop >/dev/null 2>&1 || true
    wait "$APP_PID" 2>/dev/null || true
    exit 0
}
trap stop TERM INT

set +e
wait "$APP_PID"
RC=$?
set -e
ELAPSED=$(( $(date +%s) - START_TS ))

if [ "$RC" -eq 0 ] && [ "$ELAPSED" -lt 5 ]; then
    log "start returned in ${ELAPSED}s (daemon style), keeping container alive"
    FAILS=0
    while :; do
        if /usr/local/bin/healthcheck.sh >/dev/null 2>&1; then
            FAILS=0
        else
            FAILS=$((FAILS + 1))
            log "health check failed ($FAILS/3)"
        fi
        if [ "$FAILS" -ge 3 ]; then
            log "service unreachable, exiting"
            exit 1
        fi
        sleep 5
    done
fi

log "start exited with code $RC after ${ELAPSED}s"
exit "$RC"
