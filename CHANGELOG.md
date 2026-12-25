# Changelog

## 仓库整理 — 2026-12-25

- 新增 `docs/README.md` 文档索引和 `docs/network-topology-20261225.md`、`docs/ipv6-gl-mt3000-20261225.md` 两份 2026-12-25 网络记录。
- README 顶部增加目录与文档导航，并补充仓库结构。
- 新增 `.gitattributes`，统一文本换行。

## v1.1.1 — 2026-12-25

- 集成 SSH 固化：`install.sh` 同时安装 `third_party/lemoeo-AX6S/auto_ssh.sh` 到
  `/data/auto_ssh/auto_ssh.sh`，并设置 `firewall.auto_ssh` include（reload=1）。
- 新增 `SSH.md` 说明；不包含任何 host key。

## v1.1.0 — 2026-12-25

首次公开发布。

- 原厂 fw3 include：nat POSTROUTING / PREROUTING 第 1 条 FULLCONENAT（`-p udp`）。
- 本地 Web 开关：`/ax3000e-fullcone/`，无需重启、无外网资源、per-install CSRF token。
- 验证记录、上游 GPL-2.0 源码、STUN 测试工具与界面截图一并入库。
