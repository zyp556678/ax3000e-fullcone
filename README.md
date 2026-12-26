# AX3000E Full Cone NAT 插件（原厂固件）

适配：小米 AX3000E 原厂系统（OpenWrt 18.06-SNAPSHOT，Linux 4.4.60，ARMv7，IPQ5018）。

GitHub 仓库：https://github.com/zyp556678/ax3000e-fullcone

当前版本：**v1.3.0** · [变更日志](CHANGELOG.md) · [文档索引](docs/README.md) · [验证记录](VERIFICATION.md) · [SSH 固化](SSH.md) · [来源](SOURCE.md)

## 目录

- [给 AI 的提示词：从 clone 到 NAT1](#给-ai-的提示词从-clone-到-nat1)
- [内容](#内容)
- [仓库结构](#仓库结构)
- [安装](#安装)
- [前端界面](#前端界面)
- [查看](#查看)
- [卸载](#卸载)
- [原理（为什么不能只开个开关）](#原理为什么不能只开个开关)
- [验证（本次实测，2026-12-25）](#验证本次实测2026-12-25)
- [注意](#注意)
- [许可](#许可)

## 给 AI 的提示词：从 clone 到 NAT1

下面整段可直接发给你的 AI 助手：

> 你是我的小米 AX3000E 路由器配置助手。请从 `git clone https://github.com/zyp556678/ax3000e-fullcone.git` 开始，把小米 AX3000E 原厂固件（OpenWrt 18.06-SNAPSHOT / Linux 4.4.60 / ARMv7）的 IPv4 UDP Full Cone NAT 配到可用状态（NAT1）。开始前先完整阅读仓库的 `README.md`、`VERIFICATION.md` 和 `SSH.md`。确认路由器是 AX3000E 原厂固件，并且已能用 `ssh root@192.168.31.1` 登录；如果没有 SSH 就先停下并告诉我，不要猜密码。用 `scp -r ax3000e-fullcone root@192.168.31.1:/tmp/ax3000e-fullcone-plugin` 上传，再到路由器执行 `sh /tmp/ax3000e-fullcone-plugin/install.sh`。完成后必须验证：`sh /data/ax3000e-fullcone/ax3000e-fullcone.sh status` 显示 nat POSTROUTING 和 nat PREROUTING 的**第 1 条**都是 `FULLCONENAT udp`；`http://192.168.31.1/ax3000e-fullcone/api/status` 返回 `"active":true`；运行 `tools/stun_filter_test.py` 得到 Full Cone 结果（`reply_change_port` 接近 `base`）。只对 IPv4 UDP 生效；不要改 DMZ、端口转发、DHCP 等无关设置，任何重启前先问我。遇到失败先读文档并如实报告，不要编造成功。

![AX3000E 仪表盘](docs/ax3000e-dashboard-desktop.png)

## 内容

- `ax3000e-fullcone.sh` — 防火墙 include 脚本：加载内核模块，并在 nat POSTROUTING 第 1 条（`-p udp -o pppoe-wan`）与 nat PREROUTING 第 1 条（`-p udp -i pppoe-wan`）各插入一条 FULLCONENAT。
- `xt_FULLCONENAT.ko` — Chion82/netfilter-full-cone-nat 的 xt_FULLCONENAT 目标模块（RA81/1.0.68/4.4.60 同平台构建，本机实测可用）。
- `xtables/libipt_FULLCONENAT.so` — 对应的 iptables 用户态扩展。
- `web/` — 本地前端界面：`index.html` + `api.lua` + `nginx.conf`（不依赖外网资源）。
- `install.sh` / `uninstall.sh` — 安装、卸载。
- `third_party/lemoeo-AX6S/auto_ssh.sh` — 之前手动配置的 SSH 固化脚本（来自 lemoeo/AX6S），`install.sh` 会一并安装到 `/data/auto_ssh/auto_ssh.sh` 并设置 `firewall.auto_ssh` include（reload=1）；详见 [SSH.md](SSH.md)。
- `third_party/netfilter-full-cone-nat/` — 上游 GPL-2.0 源码，来源和许可见下文。
- `docs/` — 文档索引、网络拓扑与 IPv6 记录、Web 界面截图（见 [docs/README.md](docs/README.md)）。
- `tools/stun_filter_test.py` — 复现验证记录中的 STUN 过滤测试（Python 3 标准库；服务器列表见 `tools/stun_servers.txt`）。

## 仓库结构

```text
ax3000e-fullcone/
├── README.md                 总览、安装、使用、原理、验证摘要
├── CHANGELOG.md              版本变更记录
├── VERIFICATION.md           2026-12-25 实机验证完整记录
├── SSH.md                    SSH 固化（auto_ssh）说明
├── SOURCE.md                 二进制来源与 SHA-256
├── ax3000e-fullcone.sh       fw3 include 主脚本
├── install.sh / uninstall.sh 安装 / 卸载
├── xt_FULLCONENAT.ko         内核模块
├── xtables/                  iptables 用户态扩展
├── web/                      本地 Web 界面（HTML + Lua + nginx）
├── docs/                     文档索引、截图、网络拓扑与 IPv6 记录
├── tools/                    STUN 过滤测试工具
└── third_party/              上游 GPL-2.0 源码与 auto_ssh
```

文档入口见 [docs/README.md](docs/README.md)。

## 安装

先确认路由器的 SSH 已开启。

从 [Releases](https://github.com/zyp556678/ax3000e-fullcone/releases) 下载 `ax3000e-fullcone-plugin-v1.3.0.tar.gz`，然后：

```sh
scp ax3000e-fullcone-plugin-v1.3.0.tar.gz root@192.168.31.1:/tmp/
ssh root@192.168.31.1
cd /tmp
tar -xzf ax3000e-fullcone-plugin-v1.3.0.tar.gz
sh /tmp/ax3000e-fullcone-plugin/install.sh
```

也可以直接 clone 仓库：

```sh
git clone https://github.com/zyp556678/ax3000e-fullcone.git
scp -r ax3000e-fullcone root@192.168.31.1:/tmp/ax3000e-fullcone-plugin
ssh root@192.168.31.1 'sh /tmp/ax3000e-fullcone-plugin/install.sh'
```

安装会在 `/data/ax3000e-fullcone/` 写入文件（/data 是持久分区），并在
`/etc/config/firewall` 增加 `firewall.ax3000e_fullcone` include（`reload=1`），
所以重启和 firewall reload 后都会自动生效。原 firewall 配置备份在
`/data/ax3000e-fullcone/firewall.config.before`。

`web/.token` 是前端 POST 用的随机 token：`install.sh` 首次安装时从
`/dev/urandom` 生成（已存在则保留，重复安装不会改变）。它不进仓库。

`install.sh` 也会把 `third_party/lemoeo-AX6S/auto_ssh.sh` 装到 `/data/auto_ssh/auto_ssh.sh`，
并设置 `firewall.auto_ssh` include（enabled=1 / reload=1），实现 SSH 固化（重启后自动恢复 SSH）。
详见 [SSH.md](SSH.md)。不需要时执行 `sh /data/auto_ssh/auto_ssh.sh uninstall`。

## 前端界面

安装后浏览器打开：`http://192.168.31.1/ax3000e-fullcone/`

首页是深色控制台风格的 AX3000E 仪表盘：顶部导航、WAN 状态、实时流量曲线（1/5/15 分钟）、
路由器资源、上网信息（WAN IPv4、出口 IPv4、网关、DNS、IPv6 / IPv6 下发前缀）、在线客户端列表，
以及页面下方的「全锥 NAT（UDP）」开关和计数器。客户端列表支持名称 / IP 搜索与连接类型筛选，
旧版精简页面仍保留在 `/ax3000e-fullcone/fullcone.html`。

开关动作：
- 开启：`uci firewall.ax3000e_fullcone.enabled=1`，立即执行 `ax3000e-fullcone.sh start`。
- 关闭：`uci firewall.ax3000e_fullcone.enabled=0`，执行 `ax3000e-fullcone.sh stop`（恢复普通 NAT）。
- 操作走 `/ax3000e-fullcone/api/*`（fcgi-cgi + Lua），POST 必须带页面从 status 读到的
  per-install token；切换立即生效，**不需要重启路由器**。
- `nginx.conf` 会由 `ax3000e-fullcone.sh` 的 `ensure_web` 在 firewall reload 时复制到
  `/etc/nginx/conf.d/ax3000e-fullcone.conf` 并 `nginx -s reload`（/etc 是 ramfs，重启后靠这一步恢复）。

## 查看

```sh
sh /data/ax3000e-fullcone/ax3000e-fullcone.sh status
```

## 卸载

```sh
sh /data/ax3000e-fullcone/uninstall.sh
```

卸载会同时删除 `/etc/nginx/conf.d/ax3000e-fullcone.conf` 并 reload nginx（/data 里的文件保留）。

## 原理（为什么不能只开个开关）

原厂 fw3 的 `zone_wan_postrouting` 最后有一条全量 `MASQUERADE`，普通 NAT 会先匹配；
只在后面追加 FULLCONENAT 永远不会命中。必须把 FULLCONENAT 插到 nat POSTROUTING 的
第 1 条，并且规则必须带 `-p udp`（xt_FULLCONENAT 只支持 UDP，内核会报
`only valid for protocol 17`）。upstream 还要求 nat PREROUTING 第 1 条也有
`-p udp -i pppoe-wan -j FULLCONENAT` 来为入站包恢复全锥映射；只插 POSTROUTING
时，关掉上游 DMZ 后测出来仍是 Port Restricted。本插件由 fw3 include 在每次
firewall 重载后自动重插两条规则。

## 验证（本次实测，2026-12-25）

完整记录见 [VERIFICATION.md](VERIFICATION.md)。摘要：

- 插入规则后 `stun_filter_test.py`: `SUMMARY 136 base; 134 reply_change_ip_port; 134 reply_change_port`
- firewalls reload 后: `SUMMARY 130 base; 120 reply_change_ip_port; 123 reply_change_port`
- 重启路由器后: `SUMMARY 80 base; 80 reply_change_ip_port; 80 reply_change_port`
- FULLCONENAT 规则计数在第一次测试中从 0 涨到 347 packets/23995 bytes。
- 重启后 `xt_FULLCONENAT` 模块自动 loaded，`nat POSTROUTING` 第 1 条仍是 FULLCONENAT。
- 只插 POSTROUTING、关掉小米 DMZ 时: `SUMMARY 107 base; 1 reply_change_ip_port; 0 reply_change_port` → 不是全锥。
- 补上 nat PREROUTING 第 1 条后、关掉小米 DMZ 时: `SUMMARY 109 base; 104 reply_change_ip_port; 107 reply_change_port` → Full Cone NAT1，不再依赖 DMZ。
- 重启后再次关掉 DMZ: `SUMMARY 96 base; 91 reply_change_ip_port; 91 reply_change_port` → 仍然 Full Cone。

## 注意

- 只对经过 AX3000E 的 UDP 生效；TCP 仍走普通 MASQUERADE。
- 这是原厂固件的非官方插件，依赖的 KO 来自公开的 Chion82/netfilter-full-cone-nat 源码
  的同平台构建（猫点饭 Full Cone 工具包 RA81 profile）。
- 多层路由器拓扑里，上游那层 NAT 仍需单独处理；本机测试是在小米 AX3000E 上插 PREROUTING 后、
  关掉先前为绕上游 NAT 设的 DMZ 仍测得 Full Cone，即现在不依赖 DMZ。
- 适配依赖原厂内核 ABI：仅适用于 AX3000E 原厂 OpenWrt 18.06-SNAPSHOT / Linux 4.4.60 / ARMv7，其他固件版本请勿直接套用。

## 许可

- 本项目原创部分以 GPL-2.0 发布，见 [LICENSE](LICENSE)。
- `third_party/netfilter-full-cone-nat/` 为 https://github.com/Chion82/netfilter-full-cone-nat
  （commit `0cf3b48fd7d2fa81d0297d1fff12bbd0580fc435`）的上游源码，GPL-2.0。
- `xt_FULLCONENAT.ko` / `xtables/libipt_FULLCONENAT.so` 的构建来源见 [SOURCE.md](SOURCE.md)。
- `third_party/lemoeo-AX6S/auto_ssh.sh` 来自 https://github.com/lemoeo/AX6S （未附 LICENSE，版权归原作者）。
