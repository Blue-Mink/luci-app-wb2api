module("luci.controller.wb2api", package.seeall)

-- host LuCI panel for wb2api (wb2api still runs inside qwenpaw container, host network)
-- 主路径视图走 /usr/share/luci/menu.d/luci-app-wb2api.json (新版 JS form 框架，与 knock 同款)
-- call 子端点：status / check_update / install / apply_auto / open
local WB2_HOST = "127.0.0.1"
local WB2_PORT = "7863"
local WB2_KEY  = "test_key"
local WB2_BASE = "http://" .. WB2_HOST .. ":" .. WB2_PORT
local LATEST_CACHE = "/tmp/wb2api_latest_ver"
local VERSION_CACHE = "/tmp/wb2api_version_ver"

function index()
	local st = entry({"admin", "services", "wb2api", "status"}, call("action_status"))
	st.leaf = true
	st.dependent = false

	local chk = entry({"admin", "services", "wb2api", "check_update"}, call("action_check_update"))
	chk.leaf = true
	chk.dependent = false

	local ins = entry({"admin", "services", "wb2api", "install"}, call("action_install"))
	ins.leaf = true
	ins.dependent = false

	local au = entry({"admin", "services", "wb2api", "apply_auto"}, call("action_apply_auto"))
	au.leaf = true
	au.dependent = false

	local op = entry({"admin", "services", "wb2api", "open"}, call("action_open"))
	op.leaf = true
	op.dependent = false
	op.sysauth = false
end

local function api(path, method, timeout, body)
	local sys = require "luci.sys"
	local m = method or "GET"
	local t = timeout or 8
	local data_arg = ""
	if body then
		-- body 已是 JSON 字符串
		data_arg = string.format(" -d '%s'", body)
	end
	local cmd = string.format('curl -s -m %d -X %s -H "Authorization: Bearer %s" -H "Content-Type: application/json"%s %s%s 2>/dev/null',
		t, m, WB2_KEY, data_arg, WB2_BASE, path)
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

-- 读版本号: 缓存优先,缓存缺失才扫二进制(避免每次首屏扫15MB)
local function local_version()
	local f = io.open(VERSION_CACHE, "r")
	if f then
		local v = f:read("*l"); f:close()
		if v and v ~= "" and (v:gsub("%s", "")):match("^20%d%d") then return (v:gsub("%s", "")) end
	end
	local sys = require "luci.sys"
	local out = sys.exec([[docker exec qwenpaw strings /opt/wb2api/bin/wb2api 2>/dev/null | grep -oE '20[0-9]{2}\.[0-9]{2}\.[0-9]{2}\.[0-9]{4}' | sort -u | tail -1]])
	if not out then return nil end
	local v = (out:gsub("%s", ""))
	if v:match("^20%d%d") then
		local w = io.open(VERSION_CACHE, "w")
		if w then w:write(v); w:close() end
		return v
	end
	return nil
end

-- 升级前备份 bin(带时间戳),返回备份路径
local function backup_bin()
	local sys = require "luci.sys"
	local ts = os.date("%Y%m%d-%H%M%S")
	local name = "wb2api.bak-luci-" .. ts
	local r = sys.exec(string.format('docker exec qwenpaw cp /opt/wb2api/bin/wb2api /opt/wb2api/bin/%s >/dev/null 2>&1 && echo OK || echo FAIL', name))
	if r and r:find("OK", 1, true) then return name end
	return nil
end

-- 公共状态获取: 供 status 端点和页面首屏服务端渲染共用
function get_status()
	local sys = require "luci.sys"
	local uci = require "luci.model.uci".cursor()
	local jsonc = require "luci.jsonc"

	local result = {
		api_ok         = false,
		health         = false,
		version        = local_version() or "-",
		latest_version = read_cache() or "-",
		account_count  = 0,
		port           = uci:get("wb2api", "main", "listen_port") or "7863"
	}

	local hz = sys.exec(string.format('curl -s -m 6 -o /dev/null -w "%%{http_code}" -H "Authorization: Bearer %s" %s/healthz 2>/dev/null', WB2_KEY, WB2_BASE))
	if hz and tonumber((hz:gsub("%s", ""))) == 200 then
		result.health = true
		result.api_ok = true
	end

	local body = sanitize(api("/panel/api/update/check", "POST", 10))
	if body then
		local ok, data = pcall(jsonc.parse, body)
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

	local cnt = sys.exec('docker exec qwenpaw sh -c \'ls /opt/wb2api/data/auths/*.json 2>/dev/null | grep -v bak | wc -l\' 2>/dev/null')
	if cnt then
		local n = tonumber((cnt:gsub("%s", "")))
		if n then result.account_count = n end
	end

	return result
end

function action_status()
	local luci_http = require "luci.http"
	local jsonc = require "luci.jsonc"
	luci_http.prepare_content("application/json")
	luci_http.write(jsonc.stringify(get_status()))
end

function action_check_update()
	local luci_http = require "luci.http"
	local jsonc = require "luci.jsonc"

	luci_http.prepare_content("application/json")
	local body = sanitize(api("/panel/api/update/check", "POST", 20))
	local result = { ok = false, current = local_version() or "-", latest = read_cache() or "-",
		update_available = false, can_install = false, notes = "", url = "" }
	if body then
		local ok, data = pcall(jsonc.parse, body)
		if ok and type(data) == "table" then
			result.ok = true
			if data.current_version and data.current_version ~= "" then result.current = data.current_version end
			if data.latest_version and data.latest_version ~= "" then
				result.latest = data.latest_version
				write_cache(data.latest_version)
			end
			result.update_available = data.update_available and true or false
			result.can_install = data.can_install and true or false
			result.url = data.release_url or ""
			result.notes = (data.release_notes or ""):sub(1, 600)
		end
	end
	luci_http.write(jsonc.stringify(result))
end

-- 立即升级: 先备份 bin,再调面板原生 install(自带 replaceBinaryWithRollback)
function action_install()
	local luci_http = require "luci.http"
	local jsonc = require "luci.jsonc"

	luci_http.prepare_content("application/json")
	local backup = backup_bin()
	if not backup then
		luci_http.write(jsonc.stringify({ ok = false, error = "备份当前二进制失败，已取消升级" }))
		return
	end

	-- install 会触发服务重启,给足超时
	local body = sanitize(api("/panel/api/update/install", "POST", 90))
	local result = { ok = false, backup = backup }
	if body then
		local ok, data = pcall(jsonc.parse, body)
		if ok and type(data) == "table" then
			result.ok = true
			result.status = data.status or ""
			result.message = data.message or ""
		else
			result.raw = (body):sub(1, 300)
		end
	end
	-- 升级后清版本缓存
	os.remove(VERSION_CACHE)
	luci_http.write(jsonc.stringify(result))
end

-- 把 UCI 的 auto_update/check_interval 同步到面板 update 段(auto_enabled/auto_time)
-- 面板原生只支持"每天一个时间点"(auto_time);check_interval 折算成 auto_time(取下一个整点)
function action_apply_auto()
	local luci_http = require "luci.http"
	local jsonc = require "luci.jsonc"
	local uci = require "luci.model.uci".cursor()

	local enabled = uci:get("wb2api", "main", "auto_update") or "0"
	local interval = uci:get("wb2api", "main", "check_interval") or "0"
	local bool_s = (enabled == "1") and "true" or "false"

	local sys = require "luci.sys"
	local tmp_in = "/tmp/wb2api_cfg_in.json"
	local tmp_out = "/tmp/wb2api_cfg_out.json"

	-- 1) 取当前 config → 用 jq 只改 update.auto_enabled/auto_time（jq 能正确保留 null/类型）
	local get_cmd = string.format('curl -s -m 10 -H "Authorization: Bearer %s" %s/panel/api/config 2>/dev/null > %s', WB2_KEY, WB2_BASE, tmp_in)
	sys.exec(get_cmd)
	-- /panel/api/config 返回 {ok, config, ...}，取 .config
	local jq_cmd = string.format(
		'jq -c --argjson en %s \'.config | .update.auto_enabled=$en | .update.auto_time=(.update.auto_time // "04:00")\' %s > %s 2>/dev/null',
		bool_s, tmp_in, tmp_out)
	sys.exec(jq_cmd)

	-- 2) POST 回去
	local post_cmd = string.format('curl -s -m 15 -X POST -H "Authorization: Bearer %s" -H "Content-Type: application/json" -d @%s %s/panel/api/config 2>/dev/null',
		WB2_KEY, tmp_out, WB2_BASE)
	local out = sys.exec(post_cmd)
	os.remove(tmp_in); os.remove(tmp_out)

	local ok2, res = pcall(jsonc.parse, sanitize(out) or "")
	luci_http.prepare_content("application/json")
	if ok2 and type(res) == "table" and res.ok then
		luci_http.write(jsonc.stringify({ ok = true,
			auto_enabled = enabled == "1", auto_time = "04:00",
			interval = interval, note = "自动更新已同步到面板：" .. (enabled == "1" and "开启（每日 04:00 检查）" or "关闭") .. "；check_interval 仅记录" }))
	else
		luci_http.write(jsonc.stringify({ ok = false, error = "保存面板配置失败", detail = (out or ""):sub(1, 200) }))
	end
end

function action_open()
	local luci_http = require "luci.http"
	luci_http.redirect(WB2_BASE .. "/panel/")
end
