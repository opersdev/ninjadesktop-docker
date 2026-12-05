# ninjadesktop-lite 容器镜像（/app 版）
# GitHub Actions 构建时把 bin/ 里的两个二进制打包进 /app/bin/，
# 部署端只需映射 ./config 和 ./local。
ARG BASE_IMAGE=debian:bookworm-slim
FROM ${BASE_IMAGE}

ENV HOME=/app \
    XDG_CONFIG_HOME=/app/config \
    XDG_DATA_HOME=/app/local \
    XDG_CACHE_HOME=/app/cache \
    TZ=Asia/Shanghai \
    NINJA_CONFIG=/app/config/ninjadesktop/appconfig.yaml \
    NINJA_WEBUI_PORT=9190 \
    PATH=/app/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

RUN apt-get update \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl tzdata iproute2 iptables procps \
      netcat-openbsd libcap2-bin file \
 && rm -rf /var/lib/apt/lists/* \
 && ln -snf /usr/share/zoneinfo/${TZ} /etc/localtime \
 && echo ${TZ} > /etc/timezone

WORKDIR /app

# 两个二进制随镜像发布；升级程序 = 更新仓库 bin/ 后由 Actions 重新构建
COPY bin/ /app/bin/
COPY entrypoint.sh healthcheck.sh /usr/local/bin/
# 脱敏配置样例放在镜像内（不在挂载目录里），首次启动可自动种子化
COPY config/ninjadesktop/appconfig.example.yaml /etc/ninjadesktop/appconfig.example.yaml

RUN chmod 0755 /usr/local/bin/entrypoint.sh /usr/local/bin/healthcheck.sh /app/bin/* \
 && sed -i 's/\r$//' /usr/local/bin/entrypoint.sh /usr/local/bin/healthcheck.sh \
 && mkdir -p /app/config/ninjadesktop /app/local /app/cache /etc/ninjadesktop \
 && ln -sf /app/bin/ninja-linux-amd64 /usr/local/bin/mihomo \
 && ln -sf /app/bin/ninja-linux-amd64 /usr/local/bin/kernel-linux-amd64 \
 && ln -sf /app/bin/ninja-linux-amd64 /usr/local/bin/clash \
 && ln -sf /app/bin/ninjadesktop-lite /usr/local/bin/ninjadesktop-lite \
 && echo "=== bundled binaries ===" \
 && file /app/bin/ninjadesktop-lite /app/bin/ninja-linux-amd64

# 9190 WebUI | 9799 controller | 7899 http | 7898 socks | 9997 mixed
EXPOSE 9190 9799 7899 7898 9997

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
    CMD ["/usr/local/bin/healthcheck.sh"]

ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
