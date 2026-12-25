#!/usr/bin/lua
-- AX3000E Full Cone NAT local UI API (CGI for fcgi-cgi).
-- GET  /ax3000e-fullcone/api/status
-- POST /ax3000e-fullcone/api/enable|disable|apply  (X-Fullcone-Token required)

local BASE = "/data/ax3000e-fullcone"
local SCRIPT = BASE .. "/ax3000e-fullcone.sh"
local TOKEN_FILE = BASE .. "/web/.token"
local IPT = "/usr/sbin/iptables -w 10 -x"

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

local action = os.getenv("FCGI_ACTION") or "status"
local method = os.getenv("REQUEST_METHOD") or "GET"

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
