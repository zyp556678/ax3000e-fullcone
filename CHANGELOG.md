# Changelog

## v1.1.1 — 2026-12-25

- 集成 SSH 固化：`install.sh` 同时安装 `third_party/lemoeo-AX6S/auto_ssh.sh` 到
  `/data/auto_ssh/auto_ssh.sh`，并设置 `firewall.auto_ssh` include（reload=1）。
- 新增 `SSH.md` 说明；不包含任何 host key。

## v1.1.0 — 2026-12-25

首次公开发布。

- 原厂 fw3 include：nat POSTROUTING / PREROUTING 第 1 条 FULLCONENAT（`-p udp`）。
- 本地 Web 开关：`/ax3000e-fullcone/`，无需重启、无外网资源、per-install CSRF token。
- 验证记录、上游 GPL-2.0 源码、STUN 测试工具与界面截图一并入库。
