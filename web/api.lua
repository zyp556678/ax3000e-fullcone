#!/usr/bin/lua
-- AX3000E Full Cone NAT local UI API (CGI for fcgi-cgi).
-- GET  /ax3000e-fullcone/api/status
-- POST /ax3000e-fullcone/api/enable|disable|apply  (X-Fullcone-Token required)

local BASE = "/data/ax3000e-fullcone"
local SCRIPT = BASE .. "/ax3000e-fullcone.sh"
local TOKEN_FILE = BASE .. "/web/.token"
local IPT = "/usr/sbin/iptables -w 10 -x"
local cjson = require("cjson")

local function readfile(path)
	local f = io.open(path, "rb")
	if not f then return "" end
	local s = f:read("*a") or ""
	f:close()
	return s
end

local function trim(s)
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function json_escape(s)
	return (tostring(s):gsub('[%z\1-\31\\"]', function(c)
		if c == '"' then return '\\"' end
		if c == '\\' then return '\\\\' end
		if c == '\n' then return '\\n' end
		if c == '\r' then return '\\r' end
		if c == '\t' then return '\\t' end
		return string.format('\\u%04x', string.byte(c))
	end))
end

local function is_array(t)
	local n = 0
	for k in pairs(t) do
		if type(k) ~= "number" then return false end
		n = n + 1
	end
	return n == #t
end

local function json_encode(v)
	local tv = type(v)
	if tv == "nil" then return "null" end
	if tv == "boolean" then return v and "true" or "false" end
	if tv == "number" then return tostring(v) end
	if tv == "string" then return '"' .. json_escape(v) .. '"' end
	if tv == "table" then
		local out = {}
		if is_array(v) then
			for i = 1, #v do out[#out + 1] = json_encode(v[i]) end
			return "[" .. table.concat(out, ",") .. "]"
		end
		for k, val in pairs(v) do
			out[#out + 1] = '"' .. json_escape(k) .. '":' .. json_encode(val)
		end
		return "{" .. table.concat(out, ",") .. "}"
	end
	return "null"
end

local function reply(code, reason, obj)
	local body = json_encode(obj)
	io.write("Status: " .. code .. " " .. reason .. "\r\n")
	io.write("Content-Type: application/json; charset=utf-8\r\n")
	io.write("Cache-Control: no-store\r\n")
	io.write("X-Content-Type-Options: nosniff\r\n")
	io.write("\r\n")
	io.write(body)
end

local function sh(cmd)
	local f = io.popen(cmd .. " 2>&1", "r")
	if not f then return "" end
	local s = f:read("*a") or ""
	f:close()
	return s
end

local function run(cmd)
	local f = io.popen(cmd .. " 2>&1; echo __RC__$?", "r")
	if not f then return 1, "cannot run command" end
	local s = f:read("*a") or ""
	f:close()
	local rc = tonumber(s:match("__RC__(%d+)%s*$") or "1")
	s = s:gsub("\n?__RC__%d+%s*$", "")
	s = trim(s)
	if #s > 500 then s = string.sub(s, 1, 500) .. "..." end
	return rc, s
end

local function rule_info(chain)
	local out = sh(IPT .. " -t nat -L " .. chain .. " -v -n --line-numbers")
	local info = { present = false, first = false, packets = 0, bytes = 0 }
	for line in out:gmatch("[^\n]+") do
		local num, pk, by, target = line:match("^%s*(%d+)%s+(%d+)%s+(%d+)%s+(%S+)%s+")
		if target == "FULLCONENAT" then
			if not info.present then
				info.present = true
				info.first = (tonumber(num) == 1)
				info.packets = tonumber(pk) or 0
				info.bytes = tonumber(by) or 0
			end
		end
	end
	return info
end

local function get_counters()
	local out = readfile("/proc/xt_fullconenat")
	local c = {}
	for line in out:gmatch("[^\n]+") do
		local k, v = line:match("^([%w_]+)%s+(%d+)$")
		if k and v and k ~= "map" then c[k] = tonumber(v) end
	end
	return c
end

local function get_status()
	local modules = readfile("/proc/modules")
	local loaded = ("\n" .. modules):find("\nxt_FULLCONENAT%s") ~= nil
	local uci_enabled = trim(sh("uci -q get firewall.ax3000e_fullcone.enabled")) == "1"
	local post = rule_info("POSTROUTING")
	local pre = rule_info("PREROUTING")
	local uptime = tonumber((readfile("/proc/uptime"):match("^(%d+)") or "0")) or 0
	return {
		ok = true,
		time = os.time(),
		csrf = trim(readfile(TOKEN_FILE)),
		active = (loaded and post.first and pre.first) and true or false,
		module_loaded = loaded,
		uci_enabled = uci_enabled,
		wan = trim(readfile(BASE .. "/wan_if")),
		version = trim(readfile(BASE .. "/VERSION")),
		uptime = uptime,
		post = post,
		pre = pre,
		counters = get_counters(),
	}
end

local function ubus_json(cmd)
	local out = sh("ubus call " .. cmd .. " 2>/dev/null")
	local ok, v = pcall(cjson.decode, out)
	if ok and type(v) == "table" then return v end
	return nil
end

-- Read-only data for the dashboard page. Most values come from the local
-- system (ubus, procfs); the public egress IPv4 is queried from 3322.net.
local function get_dashboard()
	local st = get_status()
	local uptime = st.uptime or 0
	local ifn = st.wan or ""
	local route = sh("ip route show default")
	local gw, dev = route:match("via%s+(%S+)%s+dev%s+(%S+)")
	if dev and dev ~= "" then ifn = dev end
	local addr = sh("ip -4 addr show dev " .. ifn)
	local ipv4 = addr:match("inet%s+(%d+%.%d+%.%d+%.%d+)") or ""
	local gwms = 0
	if gw and gw ~= "" then
		local p = sh("ping -c 1 -W 1 " .. gw)
		gwms = tonumber(p:match("time=(%d+%.%d+)")) or tonumber(p:match("time=(%d+)")) or 0
	end
	local pub4 = trim(sh("curl -s --max-time 2 http://ip.3322.net"))
	if not pub4:match("^%d+%.%d+%.%d+%.%d+$") then
		pub4 = trim(sh("curl -s --max-time 2 http://members.3322.org/dyndns/getip"))
	end
	if not pub4:match("^%d+%.%d+%.%d+%.%d+$") then pub4 = "" end
	local dns = {}
	for line in readfile("/tmp/resolv.conf.auto"):gmatch("[^\n]+") do
		local v = line:match("^nameserver%s+(%S+)")
		if v then dns[#dns + 1] = v end
	end
	local w6 = ubus_json("network.interface.wan6 status") or {}
	local a6 = type(w6["ipv6-address"]) == "table" and w6["ipv6-address"][1] or {}
	local p6 = type(w6["ipv6-prefix"]) == "table" and w6["ipv6-prefix"][1] or {}
	local ipv6 = type(a6) == "table" and (a6["address"] or "") or ""
	local pd = ""
	if type(p6) == "table" and p6["address"] then
		pd = p6["address"] .. "/" .. tostring(p6["mask"] or "")
	end
	local l6 = ubus_json("network.interface.lan status") or {}
	local la6 = type(l6["ipv6-prefix-assignment"]) == "table" and l6["ipv6-prefix-assignment"][1] or {}
	local lan6 = ""
	if type(la6) == "table" and type(la6["local-address"]) == "table" then
		lan6 = la6["local-address"]["address"] or ""
	end

	local tr = ubus_json("trafficd wan") or {}
	local rx_rate = tonumber(tr["rx_rate"]) or 0
	local tx_rate = tonumber(tr["tx_rate"]) or 0
	local rx_bytes = tonumber(tr["rx_bytes"]) or 0
	local tx_bytes = tonumber(tr["tx_bytes"]) or 0

	local conn = tonumber(trim(sh("wc -l < /proc/net/nf_conntrack"))) or 0
	local connmax = tonumber(trim(readfile("/proc/sys/net/netfilter/nf_conntrack_max"))) or 0
	local connpct = connmax > 0 and math.floor(conn * 100 / connmax + 0.5) or 0

	local function cpu_totals(s)
		local line = s:match("^cpu%s+([^\n]+)")
		if not line then return 0, 0 end
		local j, total, idle = 0, 0, 0
		for n in line:gmatch("%d+") do
			j = j + 1
			if j <= 8 then total = total + (tonumber(n) or 0) end
			if j == 4 or j == 5 then idle = idle + (tonumber(n) or 0) end
		end
		return total, idle
	end
	local cs = readfile("/proc/stat")
	local t1, i1 = cpu_totals(cs)
	local cpu_pct, cores = 0, 0
	sh("sleep 1")
	cs = readfile("/proc/stat")
	local t2, i2 = cpu_totals(cs)
	if t2 > t1 and i2 >= i1 then
		cpu_pct = math.floor(((t2 - t1) - (i2 - i1)) * 100 / (t2 - t1) + 0.5)
	end
	for line in cs:gmatch("[^\n]+") do
		if line:match("^cpu%d+%s") then cores = cores + 1 end
	end
	local load1 = tonumber((readfile("/proc/loadavg"):match("^(%d+%.%d+)"))) or 0

	local mi = readfile("/proc/meminfo")
	local mtotal = tonumber(mi:match("MemTotal:%s+(%d+)")) or 0
	local mavail = tonumber(mi:match("MemAvailable:%s+(%d+)")) or tonumber(mi:match("MemFree:%s+(%d+)")) or 0
	local mused = math.max(0, mtotal - mavail)
	local mpct = mtotal > 0 and math.floor(mused * 100 / mtotal + 0.5) or 0

	local hw = ubus_json([[trafficd hw '{"wlan":true}']]) or {}
	local items, online, total = {}, 0, 0
	for mac, v in pairs(hw) do
		if type(v) == "table" then
			total = total + 1
			if tonumber(v["assoc"]) == 1 then
				online = online + 1
				local ipl = type(v["ip_list"]) == "table" and v["ip_list"][1] or {}
				local ip = type(ipl) == "table" and (ipl["ip"] or "") or ""
				local nm = v["hostname"]
				if not nm or nm == "" or nm == "*" then nm = (ip ~= "" and ip) or mac end
				local band = ""
				local iff = v["ifname"] or ""
				if iff == "wl0" then band = "5 GHz"
				elseif iff == "wl1" then band = "2.4 GHz"
				elseif iff:sub(1, 3) == "eth" then band = "有线" end
				items[#items + 1] = {
					name = nm,
					ip = ip,
					mac = mac,
					ifname = iff,
					band = band,
					signal = tonumber(v["signal"]) or 0,
					rx_rate = type(ipl) == "table" and (tonumber(ipl["rx_rate"]) or 0) or 0,
					tx_rate = type(ipl) == "table" and (tonumber(ipl["tx_rate"]) or 0) or 0,
					online_time = tonumber(v["online_timer"]) or 0,
				}
			end
		end
	end
	table.sort(items, function(a, b)
		return (a.rx_rate + a.tx_rate) > (b.rx_rate + b.tx_rate)
	end)

	local rel = readfile("/etc/openwrt_release")
	return {
		ok = true,
		time = os.time(),
		uptime = uptime,
		hostname = trim(readfile("/proc/sys/kernel/hostname")),
		kernel = trim(readfile("/proc/sys/kernel/osrelease")),
		firmware = (rel:match("DISTRIB_DESCRIPTION='([^']+)'") or "OpenWrt 18.06-SNAPSHOT"),
		wan = {
			ifname = ifn, ipv4 = ipv4, public4 = pub4, gateway = gw or "",
			gateway_ms = gwms, dns = dns, ipv6 = ipv6, pd = pd, lan6 = lan6,
		},
		traffic = { rx_rate = rx_rate, tx_rate = tx_rate, rx_bytes = rx_bytes, tx_bytes = tx_bytes },
		connections = { count = conn, max = connmax, percent = connpct },
		cpu = { percent = cpu_pct, cores = cores, load1 = load1 },
		memory = { total_kb = mtotal, used_kb = mused, percent = mpct },
		clients = { online = online, total = total, items = items },
		fullcone = st,
	}
end

local action = os.getenv("FCGI_ACTION") or "status"
local method = os.getenv("REQUEST_METHOD") or "GET"

if action == "dashboard" then
	if method ~= "GET" and method ~= "HEAD" then
		reply(405, "Method Not Allowed", { ok = false, error = "method not allowed" })
	else
		reply(200, "OK", get_dashboard())
	end
	return
end

if action == "status" then
	if method ~= "GET" and method ~= "HEAD" then
		reply(405, "Method Not Allowed", { ok = false, error = "method not allowed" })
	else
		reply(200, "OK", get_status())
	end
	return
end

if method ~= "POST" then
	reply(405, "Method Not Allowed", { ok = false, error = "POST required" })
	return
end

local expected = trim(readfile(TOKEN_FILE))
local got = os.getenv("HTTP_X_FULLCONE_TOKEN") or ""
if expected == "" or got ~= expected then
	reply(403, "Forbidden", { ok = false, error = "invalid token" })
	return
end

if action == "enable" or action == "apply" then
	local cmd
	if action == "enable" then
		cmd = "uci -q set firewall.ax3000e_fullcone.enabled='1' && uci -q commit firewall && " ..
			SCRIPT .. " start"
	else
		cmd = SCRIPT .. " start"
	end
	local rc, out = run(cmd)
	if rc ~= 0 then
		reply(500, "Internal Server Error", { ok = false, error = "操作失败", detail = out })
		return
	end
	reply(200, "OK", { ok = true, message = "已应用，UDP 全锥 NAT 已开启", detail = out, state = get_status() })
	return
end

if action == "disable" then
	run("uci -q set firewall.ax3000e_fullcone.enabled='0' && uci -q commit firewall")
	local rc, out = run(SCRIPT .. " stop")
	if rc ~= 0 then
		reply(500, "Internal Server Error", { ok = false, error = "操作失败", detail = out })
		return
	end
	reply(200, "OK", { ok = true, message = "已关闭 UDP 全锥 NAT，已恢复普通 NAT", detail = out, state = get_status() })
	return
end

reply(404, "Not Found", { ok = false, error = "unknown action" })
