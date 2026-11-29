module("luci.controller.wb2api", package.seeall)

-- wb2api 网关管理（主程序与 LuCI 界面同机安装，本机直连 127.0.0.1）
-- 主菜单走 /usr/share/luci/menu.d/luci-app-wb2api.json（新版 JS form 框架）
-- call 子端点：status / check_update / install / apply_auto / open

local WB2_HOST = "127.0.0.1"
local WB2_KEY  = "test_key"
local VERSION_FILE = "/usr/bin/wb2api"
local LATEST_CACHE = "/tmp/wb2api_latest_ver"
local VERSION_CACHE = "/tmp/wb2api_version_ver"

local function uci_port()
	local uci = require "luci.model.uci".cursor()
	return uci:get("wb2api", "main", "listen_port") or "7863"
end

local function uci_key()
	local uci = require "luci.model.uci".cursor()
	return uci:get("wb2api", "main", "api_key") or WB2_KEY
end

local function base_url()
	return "http://" .. WB2_HOST .. ":" .. uci_port()
end

function index()
	for _, name in ipairs({"status", "check_update", "install", "apply_auto"}) do
		local e = entry({"admin", "services", "wb2api", name}, call("action_" .. name))
		e.leaf = true
		e.dependent = false
	end
	local op = entry({"admin", "services", "wb2api", "open"}, call("action_open"))
	op.leaf = true
	op.sysauth = false
end

local function api(path, method, timeout, body)
	local sys = require "luci.sys"
	local data_arg = body and string.format(" -d '%s'", body) or ""
	local cmd = string.format('curl -s -m %d -X %s -H "Authorization: Bearer %s" -H "Content-Type: application/json"%s %s%s 2>/dev/null',
		timeout or 8, method or "GET", uci_key(), data_arg, base_url(), path)
	return sys.exec(cmd)
end

local function sanitize(s)
	if not s then return nil end
	return (s:gsub("%c", function(c)
		if c == "\t" or c == "\n" or c == "\r" then return c end
		return " "
	end))
end

local function read_cache()
	local f = io.open(LATEST_CACHE, "r")
	if f then
		local v = f:read("*l"); f:close()
		if v and v ~= "" then return (v:gsub("%s", "")) end
	end
	return nil
end

local function write_cache(v)
	if not v or v == "" then return end
	local f = io.open(LATEST_CACHE, "w")
	if f then f:write((v:gsub("%s", ""))); f:close() end
end

-- 读版本号：缓存优先；缺失时用 strings 扫本机二进制
local function local_version()
	local f = io.open(VERSION_CACHE, "r")
	if f then
		local v = f:read("*l"); f:close()
		if v and v ~= "" and (v:gsub("%s", "")):match("^20%d%d") then return (v:gsub("%s", "")) end
	end
	local sys = require "luci.sys"
	local out = sys.exec([[strings ]] .. VERSION_FILE .. [[ 2>/dev/null | grep -oE '20[0-9]{2}\.[0-9]{2}\.[0-9]{2}\.[0-9]{4}' | sort -u | tail -1]])
	if not out then return nil end
	local v = (out:gsub("%s", ""))
	if v:match("^20%d%d") then
		local w = io.open(VERSION_CACHE, "w")
		if w then w:write(v); w:close() end
		return v
	end
	return nil
end

local function backup_bin()
	local ts = os.date("%Y%m%d-%H%M%S")
	local dst = VERSION_FILE .. ".bak-" .. ts
	local sys = require "luci.sys"
	local r = sys.exec(string.format('cp %s %s >/dev/null 2>&1 && echo OK || echo FAIL', VERSION_FILE, dst))
	return (r and r:find("OK", 1, true)) and dst or nil
end

-- 统计本机账号数（从 UCI 的 auth_dir 读取）
local function account_count()
	local uci = require "luci.model.uci".cursor()
	local dir = uci:get("wb2api", "main", "auth_dir") or "/opt/wb2api/data/auths"
	local sys = require "luci.sys"
	local cnt = sys.exec(string.format('ls %s/*.json 2>/dev/null | grep -v bak | wc -l', dir))
	local n = cnt and tonumber((cnt:gsub("%s", "")))
	return n or 0
end

function get_status()
	local sys = require "luci.sys"
	local result = {
		api_ok = false, health = false,
		version = local_version() or "-",
		latest_version = read_cache() or "-",
		account_count = account_count(),
		port = uci_port()
	}
	local hz = sys.exec(string.format('curl -s -m 6 -o /dev/null -w "%%{http_code}" -H "Authorization: Bearer %s" %s/healthz 2>/dev/null', uci_key(), base_url()))
	if hz and tonumber((hz:gsub("%s", ""))) == 200 then
		result.health = true
		result.api_ok = true
	end
	local body = sanitize(api("/panel/api/update/check", "POST", 10))
	if body then
		local ok, data = pcall(require("luci.jsonc").parse, body)
		if ok and type(data) == "table" then
			if data.current_version and data.current_version ~= "" then result.version = data.current_version end
			if data.latest_version and data.latest_version ~= "" then
				result.latest_version = data.latest_version
				write_cache(data.latest_version)
			end
			result.update_available = data.update_available and true or false
			result.can_install = data.can_install and true or false
		end
	end
	return result
end

function action_status()
	local h = require "luci.http"
	h.prepare_content("application/json")
	h.write(require("luci.jsonc").stringify(get_status()))
end

function action_check_update()
	local h = require "luci.http"
	h.prepare_content("application/json")
	local body = sanitize(api("/panel/api/update/check", "POST", 20))
	local result = { ok = false, current = local_version() or "-", latest = read_cache() or "-",
		update_available = false, can_install = false, notes = "", url = "" }
	if body then
		local ok, data = pcall(require("luci.jsonc").parse, body)
		if ok and type(data) == "table" then
			result.ok = true
			if data.current_version and data.current_version ~= "" then result.current = data.current_version end
			if data.latest_version and data.latest_version ~= "" then
				result.latest = data.latest_version; write_cache(data.latest_version)
			end
			result.update_available = data.update_available and true or false
			result.can_install = data.can_install and true or false
			result.url = data.release_url or ""
			result.notes = (data.release_notes or ""):sub(1, 600)
		end
	end
	h.write(require("luci.jsonc").stringify(result))
end

function action_install()
	local h = require "luci.http"
	h.prepare_content("application/json")
	local backup = backup_bin()
	if not backup then
		h.write(require("luci.jsonc").stringify({ ok = false, error = "备份当前二进制失败，已取消升级" }))
		return
	end
	local body = sanitize(api("/panel/api/update/install", "POST", 90))
	local result = { ok = false, backup = backup }
	if body then
		local ok, data = pcall(require("luci.jsonc").parse, body)
		if ok and type(data) == "table" then
			result.ok = true
			result.status = data.status or ""
			result.message = data.message or ""
		else
			result.raw = (body):sub(1, 300)
		end
	end
	os.remove(VERSION_CACHE)
	h.write(require("luci.jsonc").stringify(result))
end

function action_apply_auto()
	local h = require "luci.http"
	local sys = require "luci.sys"
	local uci = require "luci.model.uci".cursor()
	local enabled = uci:get("wb2api", "main", "auto_update") or "0"
	local interval = uci:get("wb2api", "main", "check_interval") or "0"
	local bool_s = (enabled == "1") and "true" or "false"
	local tmp_in = "/tmp/wb2api_cfg_in.json"
	local tmp_out = "/tmp/wb2api_cfg_out.json"
	sys.exec(string.format('curl -s -m 10 -H "Authorization: Bearer %s" %s/panel/api/config 2>/dev/null > %s', uci_key(), base_url(), tmp_in))
	sys.exec(string.format('jq -c --argjson en %s \'.config | .update.auto_enabled=$en | .update.auto_time=(.update.auto_time // "04:00")\' %s > %s 2>/dev/null', bool_s, tmp_in, tmp_out))
	local out = sys.exec(string.format('curl -s -m 15 -X POST -H "Authorization: Bearer %s" -H "Content-Type: application/json" -d @%s %s/panel/api/config 2>/dev/null', uci_key(), tmp_out, base_url()))
	os.remove(tmp_in); os.remove(tmp_out)
	local ok2, res = pcall(require("luci.jsonc").parse, sanitize(out) or "")
	h.prepare_content("application/json")
	if ok2 and type(res) == "table" and res.ok then
		h.write(require("luci.jsonc").stringify({ ok = true, auto_enabled = enabled == "1",
			auto_time = "04:00", interval = interval,
			note = "自动更新已同步到面板：" .. (enabled == "1" and "开启（每日 04:00）" or "关闭") }))
	else
		h.write(require("luci.jsonc").stringify({ ok = false, error = "保存面板配置失败", detail = (out or ""):sub(1, 200) }))
	end
end

function action_open()
	require "luci.http".redirect(base_url() .. "/panel/")
end
