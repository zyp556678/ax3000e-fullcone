# AX3000E Full Cone 插件验证记录

日期：2026-12-25
设备：小米 AX3000E 原厂固件（OpenWrt 18.06-SNAPSHOT，Linux 4.4.60，ARMv7，IPQ5018）

## 关键状态

- `xt_FULLCONENAT` 模块已加载（`lsmod` 可见）。
- `nat POSTROUTING` 第 1 条：`FULLCONENAT udp -- * pppoe-wan 0.0.0.0/0 0.0.0.0/0`
- `nat PREROUTING` 第 1 条：`FULLCONENAT udp -- pppoe-wan * 0.0.0.0/0 0.0.0.0/0`
- 原厂 fw3 的 `zone_wan_postrouting` 最后一条 `MASQUERADE` 仍在，但排在 FULLCONENAT 之后。
- `uci show firewall.ax3000e_fullcone`: include / script / path `/data/ax3000e-fullcone/ax3000e-fullcone.sh` / enabled=1 / reload=1

## STUN 过滤测试（stun_filter_test.py）

| 时刻 | 输出 |
|---|---|
| 插入 FULLCONENAT 规则后首次跑 | SUMMARY 136 base; 134 reply_change_ip_port; 134 reply_change_port |
| firewall reload 后 | SUMMARY 130 base; 120 reply_change_ip_port; 123 reply_change_port |
| 路由器重启后 | SUMMARY 80 base; 80 reply_change_ip_port; 80 reply_change_port |
| 最终重装并 reload 后 | SUMMARY 136 base; 134 reply_change_ip_port; 133 reply_change_port |
| 只插 POSTROUTING，关掉小米 DMZ | SUMMARY 107 base; 1 reply_change_ip_port; 0 reply_change_port（不是全锥） |
| 补上 nat PREROUTING 第 1 条，关掉小米 DMZ | SUMMARY 109 base; 104 reply_change_ip_port; 107 reply_change_port（Full Cone） |
| 重启路由器后、关掉小米 DMZ | SUMMARY 96 base; 91 reply_change_ip_port; 91 reply_change_port（Full Cone） |

`reply_change_port` 接近于 base 全部回报，是 endpoint-independent filtering 的特征，
即 Full Cone NAT。

## 计数证据

- 规则刚插入时：0 packets / 0 bytes
- 跑一轮 STUN 后：347 packets / 23995 bytes
- 重启后自动加载时：174 packets / 14015 bytes（uptime ~95s）
- 最终状态：493 packets / 46480 bytes，active_mappings 263，active_flows 405

## 持久化

已执行 `reboot`，约 66 秒后 SSH 回到 192.168.31.1：
`cat /proc/uptime` = 95.25 50.28；`xt_FULLCONENAT` 已 loaded；
`nat POSTROUTING` 第 1 条 FULLCONENAT 已自动重新插入。

## DMZ 关闭复测（2026-12-25 10:07）

对照：小米 AX3000E 的 DMZ 原本指向 GL-MT3000 的 WAN 192.168.31.144，用来绕过上游 NAT。

- 只插 POSTROUTING、临时 `dmz_off`：`107 base; 1 reply_change_ip_port; 0 reply_change_port`
  → 仍是地址/端口受限，不行。
- 发现 upstream README 的基本用法要求同时有 `iptables -t nat -I PREROUTING 1 -p udp -i pppoe-wan -j FULLCONENAT`。
  手动补上后仍 `dmz_off`：`109 base; 104 reply_change_ip_port; 107 reply_change_port`
  → endpoint-independent filtering，Full Cone，**不需要 DMZ**。
- 随后已把 PREROUTING 规则加入插件的 start/remove 流程（重新打包并重装），DMZ 已恢复为
  status=1/ip=192.168.31.144。
- 更新后的插件 `reboot` 后约 54 秒 SSH 回来（`/proc/uptime` 88.40 47.86）：nat POSTROUTING 与
  nat PREROUTING 的 FULLCONENAT 都是第 1 条（由 fw3 include 自动重建）。再次 `dmz_off` 测：
  `96 base; 91 reply_change_ip_port; 91 reply_change_port` → Full Cone，**不需要 DMZ**；
  测试后 DMZ 已恢复 status=1/ip=192.168.31.144。

## 前端界面验证（2026-12-25 10:27–10:28，插件 v1.1.0）

- 新包：`ax3000e-fullcone-plugin.tar.gz`（插件 v1.1.0）；以下为部署后的实测。
- `http://192.168.31.1/ax3000e-fullcone/` → 200 text/html（17025 字节页面，无外网资源）；
  `/ax3000e-fullcone/api/status` → 200 JSON：active true、module_loaded true、post/pre first true、wan pppoe-wan。
- 无 token POST `/api/disable` → 403 `{"ok":false,"error":"invalid token"}`。
- 带 token `POST /api/disable` → 200：active false、module_loaded false、post/pre 无规则、uci_enabled false；
  随后 `POST /api/enable` → 200：active true、module_loaded true、post/pre first true、uci_enabled true。
- 切换后 `stun_filter_test.py`: `SUMMARY 134 base; 132 reply_change_ip_port; 132 reply_change_port` → Full Cone。
- 模拟 /etc（ramfs）重启清空：删除 `/etc/nginx/conf.d/ax3000e-fullcone.conf` 后 `/etc/init.d/firewall reload`
  → 文件自动重建（1162 字节）、`nginx -t` OK、页面仍 200。未真正 reboot（按用户要求先问）。
- 原小米管理页 `http://192.168.31.1/` 仍 200；`/etc/nginx/conf.d/80.conf` 的 localhost server 未被改动。
- 10:30 修正：流量大了以后 `iptables -v` 会把字节数显示成 `269K`，`api.lua` 的 `%d+` 解析不到，误报 PREROUTING 未生效。`api.lua` 的 IPT 命令已加 `-x`（数字原样输出），重装后 `active:true`、`pre.first:true`、`post.first:true`。
- 390px 设备模拟（CDP `Emulation.setDeviceMetricsOverride`）下 `innerWidth=390, scrollWidth=390, 溢出元素=0`；桌面 1280px 与手机截图均复拍通过。

## SSH 固化集成（2026-12-25 10:54，插件 v1.1.1）

- 新包：`ax3000e-fullcone-plugin-v1.1.1.tar.gz`；以下为部署后的实测。
- `install.sh` 从 `third_party/lemoeo-AX6S/auto_ssh.sh` 复制到 `/data/auto_ssh/auto_ssh.sh`（2455 字节，md5 `8854048d6931ce7ad268662a6439beea`，与包内一致），执行 `auto_ssh.sh install` 并设
  `firewall.auto_ssh` include：type=script、path=/data/auto_ssh/auto_ssh.sh、enabled=1、reload=1。
- 重装后：`/data/ax3000e-fullcone/VERSION`=1.1.1，`/data/ax3000e-fullcone/SSH.md`=1745 字节；
  `/ax3000e-fullcone/api/status` 返回 200：active true、module_loaded true、pre.first true、post.first true、version 1.1.1。
- `ps w` 仍可见 dropbear 和 nginx。**本轮未 reboot**（按用户要求先问）；auto_ssh 的 reboot 恢复此前已实测。


## 仪表盘前端验证（2026-12-25 18:30–18:33，插件 v1.2.0）

- 新首页 `http://192.168.31.1/ax3000e-fullcone/` → 200；旧精简页 `/ax3000e-fullcone/fullcone.html` → 200（18369 字节）。
- 新只读接口 `GET /ax3000e-fullcone/api/dashboard` → 200 JSON：wan.ipv4 100.84.44.104、wan.public4 111.40.132.3、wan.ipv6 / wan.pd、traffic.rx_rate/tx_rate、connections.count/max/percent、cpu、memory、clients.online 13 / total 16 / items 13、fullcone.active true。
- `node --check` 等价的 `new Function(script)` 语法检查通过；1440px 桌面截图和 CDP 390px 设备模拟（innerWidth=390, scrollWidth=390，无横向溢出）通过。
- 截图：`docs/ax3000e-dashboard-desktop.png`、`docs/ax3000e-dashboard-mobile.png`。

## 上网信息文案与 CPU 修正（2026-12-25 18:55–19:05，插件 v1.2.1）

- 原首页把 WAN `100.84.44.104` 标为「公网 IPv4」。修正为 WAN 行「CGNAT 内网地址，不是公网 IP」、出口行「运营商出口 IPv4 / NAT 出口，通常多人共享」；「IPv6 前缀」改为「IPv6 下发前缀」。
- CPU 原来读取 `/proc/stat` 开机累计值，显示 11% 与 `load 4.9` 不符。改为相隔 1 秒的两次 `/proc/stat` 差分；连续请求 API 实测 3–10%（load 约 3.5）及 61–68%（load 约 4.9）两类采样，随实时负载变化；API 响应约 1.6–1.7 秒。
- 1440px 桌面和 390px 设备模拟检查：`iOut4Label=运营商出口 IPv4`，两条说明显示正常，`IPv6 下发前缀` 正确，`scrollWidth=innerWidth` 无横向溢出；截图已重拍为 `docs/ax3000e-dashboard-desktop.png`、`docs/ax3000e-dashboard-mobile.png`。
- 同步更正 `docs/network-topology-20261225.md` / `.svg` 与 README 的 IPv4 措辞，并把拓扑图中的插件版本更新为 v1.2.1。

## 实时流量图修正（2026-12-25 19:20–19:35，插件 v1.2.2）

- 用户反馈「实时流量部分显示的不正确」。修前（v1.2.1）截图中顶部下载/上传速率为 7.82 / 4.44 Mbps，而实时流量图纵轴最高刻度只有 1.12 Mbps。根因：`trafficd` 的 `rx_rate` / `tx_rate` 单位是 bytes/s，`fmtSpeed()` 已乘 8 换算为比特速率，而 `drawChart()` 画刻度前又手工除以 8，刻度只有实际值的 1/8；折线高度本身使用的是正确 bytes/s 值。
- 改为直接 `fmtSpeed(max * i / 3)`。另将折线横坐标改为按样本真实时间 `(s.t - start) / (now - start)` 定位、横轴起点显示当前时间窗口起点，刚打开页面时几秒的样本不会被拉伸铺满整个 1 / 5 / 15 分钟图。纵轴左侧留白按 `measureText()` 动态计算，避免高位数 Mbps 标签被裁切。
- v1.2.2 安装后，Chrome CDP 等满 66 秒（1 分钟窗口）实测：卡片 `mDl=2.93 Mbps`、`mUl=1.48 Mbps`；纵轴刻度 `0 Kbps`、`3.08 Mbps`、`6.16 Mbps`、`9.24 Mbps`；横轴时间标签 `19:33` 与「现在」，`version=1.2.2`、`clippedLabels=[]`、`scrollWidth=innerWidth=1440`。390px 设备模拟下 `innerWidth=scrollWidth=390`，无横向溢出。
- 已重拍 `docs/ax3000e-dashboard-desktop.png`、`docs/ax3000e-dashboard-mobile.png`，并同步更新 README、CHANGELOG、拓扑图中的插件版本 v1.2.2。

## 仪表盘前端重构（2026-12-26，插件 v1.3.0）

- 首页改为深色控制台布局，包含实时流量、路由器资源、上网信息、在线客户端和全锥 NAT 状态；原有 API 数据与开关操作保持不变。
- 桌面、平板和手机宽度检查：1440、1101、920、901、768、601、600、390、320 px 均无水平溢出；图表画布在窄屏仍保持可读宽度。
- 交互检查：1 / 5 / 15 分钟范围切换、图表悬停提示、客户端名称 / IP 搜索、连接类型筛选、系统信息展开、模拟接口上的 NAT 开关取消与确认流程均通过。
- 实机页面检查：`http://192.168.31.1/ax3000e-fullcone/` 返回新版页面；实时读取 12 个在线客户端，`/api/dashboard` 数据正常，NAT 状态为 active。
- 为避免把家庭设备名称和地址写入仓库，文档截图使用脱敏示例数据；实机截图留在本地验证目录。
