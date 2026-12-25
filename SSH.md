# SSH 固化（开机自启，auto_ssh）

小米原厂固件是 Snapshot 系统，重启会重置 `/etc`（ramfs）里的 SSH 解锁状态。
`install.sh` 现在会同时安装原先手动配置过的 `auto_ssh.sh`，通过 fw3 include 在每次
firewall reload / 开机时重新开启 SSH：

- 把脚本装到 `/data/auto_ssh/auto_ssh.sh`
- 写 UCI：`firewall.auto_ssh` = include / type script / path `/data/auto_ssh/auto_ssh.sh` /
  enabled 1 / reload 1

脚本 `auto_ssh.sh` 的原逻辑：

- 把 `/data/auto_ssh/dropbear_rsa_host_key` 软链回 `/etc/dropbear/dropbear_rsa_host_key`（host key 备份在 /data，重启不丢）
- `nvram set telnet_en=1 ssh_en=1 uart_en=1 boot_wait=on`
- 修正 xiaoqiang CHANNEL，并在需要时 `sed` dropbear 的 channel
- 没有 dropbear / 22 端口时，`/etc/init.d/dropbear restart` + `enable`

要求：执行 `install.sh` 前已经能通过 SSH 登录路由器（这是安装全锥插件的前提）。
本次集成未把任何 host key 放进仓库；host key 只留在路由器 `/data/auto_ssh/`。

单独取消 SSH 固化（不影响全锥插件）：

```sh
sh /data/auto_ssh/auto_ssh.sh uninstall
```

说明：`uninstall.sh` 只卸载全锥插件，不会删除 `firewall.auto_ssh`。

## 来源

- 上游：https://github.com/lemoeo/AX6S/blob/main/auto_ssh.sh
- 原仓库：https://github.com/lemoeo/AX6S （Redmi AX6S 教程）
- 本次收录文件：`third_party/lemoeo-AX6S/auto_ssh.sh`，未修改；SHA-256
  `7de52b119233ea771415d0cb37cad7380672d0556bec405454959eb337d97a8e`
- 上游仓库未声明许可证（未附 LICENSE），版权归原作者。
- 该脚本最初为 Redmi AX6S 编写；本机 AX3000E 原厂固件上已用同一脚本验证过重启后 SSH 自动恢复。
