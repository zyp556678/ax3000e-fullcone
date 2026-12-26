# Changelog

## v1.3.0 — 2026-12-26

- 重构仪表盘首页：改为深色控制台布局，重新组织导航、实时流量、路由器资源、客户端、上网信息和全锥 NAT 区域。
- 增加响应式桌面、平板和手机布局；客户端列表支持名称 / IP 搜索与连接类型筛选，图表支持时间范围切换和悬停提示。
- 保留原有 `/api/status`、`/api/dashboard`、`/api/enable`、`/api/disable`、`/api/apply` 数据与操作接口，强化请求超时、刷新状态和 NAT 操作后的状态同步。
- 全部图标和路由器插画改为本地内联 SVG，不依赖外网资源；客户端名称和地址通过 DOM 文本节点渲染。

## v1.2.2 — 2026-12-25

- 修正实时流量图纵轴：数据源单位为 bytes/s，而 `fmtSpeed()` 已乘 8 换算为比特速率；此前画刻度时又除以 8，导致刻度只有实际值的 1/8，与顶部下载/上传速率卡片不一致。
- 图表横轴改为按样本真实时间定位；刚打开页面时只采集到几秒数据，不会再被拉伸铺满整个 1 / 5 / 15 分钟图宽，而是从右侧按时间累积。
- 纵轴左侧留白按刻度文字宽度动态计算，避免较高的 Mbps 数字被裁切。
- 图表单位说明改为「比特/秒（自动换算 Kbps / Mbps）」。

## v1.2.1 — 2026-12-25

- 修正上网信息文案：WAN IPv4 为 CGNAT 内网地址，出口 IPv4 为运营商共享出口，不再显示成「公网 IPv4」；「IPv6 前缀」改为「IPv6 下发前缀」。
- CPU 占用改为 `/proc/stat` 1 秒实时差分，不再把开机累计占用当作当前值。
- 同步更正页脚与 API 注释中的数据来源说明。

## v1.2.0 — 2026-12-25

- 新增仿 GL.iNet 管理页的 AX3000E 仪表盘首页：实时流量曲线、上网信息、客户端列表、CPU/内存与全锥 NAT 状态。
- 新增只读 `GET /ax3000e-fullcone/api/dashboard` 接口（ubus trafficd/system + procfs）。
- 旧版全锥 NAT 精简页保留在 `/ax3000e-fullcone/fullcone.html`。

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
