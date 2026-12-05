# 随镜像发布的二进制

| 文件 | 说明 |
| --- | --- |
| `ninjadesktop-lite` | 主程序，当前打包版本 **1.0.11**，来自 `ninjadesktop-lite_1.0.11_amd64.deb` |
| `ninja-linux-amd64` | clash / mihomo 内核，同一 deb 包内 `core/` 目录，版本配套 |

两个文件会被 `Dockerfile` 的 `COPY bin/ /app/bin/` 烘焙进镜像，
**部署端不再需要映射 `./bin`**，只需要 `./config` 和 `./local`。

## 更新程序

把新版二进制发给助手，由助手替换本目录文件并提交到 GitHub；
GitHub Actions 会自动构建并推送新镜像。部署端执行：

```bash
docker compose pull
docker compose up -d
```

不要在部署机上直接替换 `./bin` —— 那目录已经不再映射到容器，改了不会生效。

## 要求

- linux/amd64 架构
- 非空文件；Dockerfile 构建时会统一 `chmod 0755`
- 文件名必须完全一致，入口脚本按这个路径检查内核

镜像内还预建了 `mihomo`、`kernel-linux-amd64`、`clash` 软链指向
`/app/bin/ninja-linux-amd64`，兼容程序按不同名字查找内核。
