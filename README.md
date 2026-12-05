# ninjadesktop-lite Docker 镜像（GitHub 自动构建版）

主程序和 clash 内核**已随镜像打包**，由 GitHub Actions 在每次提交后自动构建并推送到
GitHub Container Registry（GHCR）。部署端只需要准备两个目录：

```text
/docker/dpanel/compose/ninja-desktop/
├── docker-compose.yml          # 或 docker-compose.bridge.yml
├── .env
├── config/
│   └── ninjadesktop/
│       └── appconfig.yaml      # 从 appconfig.example.yaml 复制并填 webui_token
└── local/                      # 空目录即可，运行数据自动写入
```

不需要 `Dockerfile`、不需要 `bin/`、不需要在本机 `docker compose build`。

---

## 1. 镜像地址与仓库

- 源码仓库：`https://github.com/opersdev/ninjadesktop-docker`
- 镜像：`ghcr.io/opersdev/ninjadesktop-docker:latest`
- 每次 push 到 `main` 自动构建；镜像同时打上 `latest`、程序版本号、短 commit SHA 标签
- 手动触发：仓库 Actions 页面 → **Build and publish Docker image** → Run workflow

## 2. 首次部署

### 2.1 准备目录

在部署机上创建目录，只需要 compose 文件、`.env` 和两个数据目录：

```bash
mkdir -p /docker/dpanel/compose/ninja-desktop/config/ninjadesktop
mkdir -p /docker/dpanel/compose/ninja-desktop/local
cd /docker/dpanel/compose/ninja-desktop
```

把仓库里的 `docker-compose.yml`、`.env` 放进来；再从仓库的
`config/ninjadesktop/appconfig.example.yaml` 复制出 `config/ninjadesktop/appconfig.yaml`，
把 `webui_token` 改成自己的值。

> 如果 `config/ninjadesktop/appconfig.yaml` 不存在，容器首次启动会自动从镜像内的脱敏样例
> 生成一份，并打印提示。**务必随后填入真实 token 并重启容器**。

### 2.2 若仓库/镜像是私有

GHCR 私有包需要登录（PAT 至少勾选 `read:packages`；用 GH CLI 生成的 token 通常已含）：

```bash
echo "<PAT>" | docker login ghcr.io -u <GitHub用户名> --password-stdin
```

公开仓库的镜像可直接拉取，跳过这步。

### 2.3 启动

```bash
docker compose pull
docker compose up -d
docker compose logs -f
docker inspect --format '{{.State.Health.Status}}' ninjadesktop
```

WebUI：

```text
http://<宿主机IP>:9190/?token=<appconfig.yaml 里的 webui_token>
```

首次使用没有登录态，需要在容器里登录一次：

```bash
docker compose exec ninjadesktop ninjadesktop-lite login 你的邮箱
```

登录态、设备 ID、geodata 保存在 `./local/ninjadesktop/`，容器重建不丢。

---

## 3. 更新程序

流程是「给文件 → 提交 → 自动构建 → 部署端拉新镜像」：

1. 把新版 `ninjadesktop-lite` / `ninja-linux-amd64` 发给助手；
2. 助手替换仓库 `bin/` 下对应文件并 push；
3. GitHub Actions 自动构建镜像并推送到 GHCR（可在 Actions 页面看进度）；
4. 部署端：

```bash
cd /docker/dpanel/compose/ninja-desktop
docker compose pull
docker compose up -d
docker compose logs -f
```

`pull_policy: always` 已配置；`up -d` 会在镜像 digest 变化时自动重建容器。

---

## 4. 目录映射与数据落点

| 宿主机 | 容器 | 内容 |
| --- | --- | --- |
| `./config` | `/app/config` | `XDG_CONFIG_HOME`，配置在 `ninjadesktop/appconfig.yaml` |
| `./local` | `/app/local` | `XDG_DATA_HOME`，登录凭据、设备 ID、geodata、内核数据 |

容器内 `HOME=/app`、`WORKDIR=/app`，程序不往 `/root` 写任何文件。
配置是**目录映射内的普通文件**，程序用 `rename` 原子写回，不会报
`device or resource busy`（早期单文件直挂的坑已规避）。

---

## 5. 网络模式

| | `docker-compose.yml`（默认） | `docker-compose.bridge.yml` |
| --- | --- | --- |
| 网络 | `network_mode: host` | bridge + 端口映射 |
| 配置里的 `192.168.200.240` | 原样使用 | 启动脚本改写为 `0.0.0.0` |
| 端口 | 直接占用宿主机端口 | 9190/9799 只绑 `127.0.0.1`，代理端口对外 |
| 启动命令 | `docker compose up -d` | `docker compose -f docker-compose.bridge.yml up -d` |

端口：9190 WebUI / 9799 controller / 9997 mixed / 7898 socks / 7899 http。

host 模式要求宿主机真的拥有 `192.168.200.240`；换机器请改配置里的 IP，或改用 bridge 方案。
Windows / Docker Desktop 没有 host 网络，只能用 bridge。

开启 TUN 时取消 compose 里 `cap_add: NET_ADMIN` 和 `/dev/net/tun` 的注释，并把配置里的
`tun_mode` 改为 `true`。

---

## 6. 配置说明

`config/ninjadesktop/appconfig.yaml` 关键项：

```yaml
webui_listen: 192.168.200.240   # WebUI 监听地址；bridge 模式会被自动改成 0.0.0.0
webui_port: 9190
webui_token: REPLACE_WITH_YOUR_TOKEN   # 必须改成自己的 token
mixed_port: 9997
socks_port: 7898
http_port: 7899
controller_addr: 192.168.200.240:9799
route_mode: rule
allow_lan: true
tun_mode: false
```

仓库只保留脱敏样例 `appconfig.example.yaml`；真实配置含 token，已被 `.gitignore` 排除。
容器启动日志会打印程序自己的 `TOKEN=...`，请限制日志查看权限。

---

## 7. 排错

| 现象 | 处理 |
| --- | --- |
| `unauthorized: authentication required` 拉取镜像 | 私有包需 `docker login ghcr.io`；PAT 勾 `read:packages` |
| `manifest unknown` | 镜像还没构建完，看 Actions 是否成功；确认 `.env` 里地址正确 |
| `config not found` | 把 `appconfig.yaml` 放到 `./config/ninjadesktop/` |
| 容器反复重启 | `docker compose logs`；host 模式检查配置 IP 是否属于宿主机 |
| `ports are not available` | 端口被占用/保留；改 bridge 方案的映射端口 |
| 一直 `unhealthy` | 检查 `webui_listen`/`webui_port`；`docker compose exec ninjadesktop netstat -tlnp` |
| 更新了二进制但没生效 | 部署端必须 `docker compose pull && docker compose up -d`，不是只 restart |
| 登录态丢失 | 确认 `./local` 映射存在；重新执行 `login` |

---

## 8. 本地开发/验证（可选）

仓库本身可以本地构建，二进制来自 `bin/`：

```bash
docker build -t ninjadesktop-local .
docker run --rm -p 127.0.0.1:19190:9190 \
  -v "$PWD/config:/app/config" -v "$PWD/local:/app/local" \
  -e NINJA_REWRITE_LISTEN=1 -e NINJA_START_ARGS=--headless \
  ninjadesktop-local
```

本机 Docker Hub 访问受限时可用 `--build-arg BASE_IMAGE=docker.m.daocloud.io/library/debian:bookworm-slim`。

已验证：`docker build` 成功打包两个二进制，`WebUI ready`、宿主机 HTTP 200、健康检查通过，
`/root` 下无程序文件。CI 使用 GitHub 官方 runner，不依赖国内镜像源。
