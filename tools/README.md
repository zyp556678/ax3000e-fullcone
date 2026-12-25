# tools

`stun_filter_test.py` 是 `VERIFICATION.md` 里 STUN 过滤测试的脚本（Python 3 标准库）。
默认读取同目录的 `stun_servers.txt`（147 个公共 STUN 服务器），也可传一个自己的列表：

```sh
python3 stun_filter_test.py [servers.txt]
```

输出 `SUMMARY <base> base; <reply_change_ip_port> reply_change_ip_port; <reply_change_port> reply_change_port`。
`reply_change_port` 接近 base 是 endpoint-independent filtering（Full Cone NAT）的特征。
