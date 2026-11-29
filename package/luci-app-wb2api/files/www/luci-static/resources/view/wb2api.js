'use strict';
'require view';
'require uci';
'require form';
'require ui';

// 与 knock 同款新版 form 框架：标题左、控件右、同一行，零布局 CSS。
// wb2api 本体仍运行在 qwenpaw 容器内（host 网络），本页做状态展示 + UCI 配置 + 原生升级入口。
// 状态/更新端点用 L.Request.get(url)（返回 Promise<Response>，.json() 取数据）。

var STATUS_URL = null;
var CHECK_URL = null;
var INSTALL_URL = null;
var APPLY_AUTO_URL = null;

function statusUrls() {
	if (!STATUS_URL) {
		STATUS_URL = L.url('admin/services/wb2api/status');
		CHECK_URL = L.url('admin/services/wb2api/check_update');
		INSTALL_URL = L.url('admin/services/wb2api/install');
		APPLY_AUTO_URL = L.url('admin/services/wb2api/apply_auto');
	}
}

function fetchJson(url, method) {
	return L.Request.request(url, { method: method || 'GET' }).then(function(res) {
		if (!res.ok) throw new Error('HTTP ' + res.status);
		return res.json();
	});
}

return view.extend({
	load: function() {
		statusUrls();
		return Promise.all([
			L.resolveDefault(uci.load('wb2api'), null),
			L.resolveDefault(fetchJson(STATUS_URL), null)
		]);
	},

	render: function(data) {
		var status = data && data[1] ? data[1] : null;
		var m, s, o;
		var canInstall = !!(status && status.update_available && status.can_install);

		m = new form.Map('wb2api', 'WB2API 网关',
			'WorkBuddy 转 OpenAI 接口网关管理。上方为服务实时状态与升级；下方配置保存在 UCI 中。');

		// ===== 服务状态区（只读，标题左控件右同行） =====
		s = m.section(form.NamedSection, 'main', 'wb2api', '服务状态');

		o = s.option(form.DummyValue, '_health', '运行状态');
		o.cfgvalue = function() { return status && status.health ? '运行中' : '未运行 / 无法连接'; };

		o = s.option(form.DummyValue, '_version', '当前版本');
		o.cfgvalue = function() { return status && status.version ? status.version : '-'; };

		o = s.option(form.DummyValue, '_latest', '最新版本');
		o.cfgvalue = function() { return status && status.latest_version ? status.latest_version : '-'; };

		o = s.option(form.DummyValue, '_update', '更新可用');
		o.cfgvalue = function() { return status && status.update_available ? '有新版本可升级' : '已是最新'; };

		o = s.option(form.DummyValue, '_accounts', '账号数量');
		o.cfgvalue = function() { return status && status.account_count != null ? String(status.account_count) : '0'; };

		o = s.option(form.DummyValue, '_api', '接口状态');
		o.cfgvalue = function() { return status && status.api_ok ? '正常' : '异常'; };

		// 打开管理面板
		o = s.option(form.Button, '_open', '管理面板');
		o.inputtitle = '打开管理面板';
		o.inputstyle = 'action';
		o.onclick = function() {
			var port = (status && status.port) || '7863';
			window.open('http://' + location.hostname + ':' + port + '/panel/', '_blank');
			return false;
		};

		// 检查更新
		o = s.option(form.Button, '_check', '检查更新');
		o.inputtitle = '检查更新';
		o.inputstyle = 'action';
		o.onclick = function(ev) {
			var btn = ev.currentTarget;
			btn.disabled = true;
			return fetchJson(CHECK_URL, 'POST').then(function(r) {
				if (!r || !r.ok) throw new Error('检查失败');
				var same = (r.current === r.latest);
				ui.addNotification(null, E('p', {}, [
					'当前版本: ' + (r.current || '-') + '；最新版本: ' + (r.latest || '-') + '；',
					E('em', same ? '已是最新' : '有更新可用，点“立即升级”安装')
				]), 'info');
			}).catch(function(err) {
				ui.addNotification(null, E('p', {}, [ (err && err.message ? err.message : String(err)) ]), 'danger');
			}).then(function() { btn.disabled = false; });
		};

		// 立即升级（调面板原生 install，自带回滚；升级前 controller 会备份 bin）
		o = s.option(form.Button, '_install', '立即升级');
		o.inputtitle = canInstall ? '立即升级（重启服务）' : '暂无可升级版本';
		o.inputstyle = 'action';
		o.disabled = !canInstall;
		o.onclick = function(ev) {
			if (!canInstall) return false;
			if (!confirm('确定升级 wb2api 吗？\n\n升级会重启服务，中断约数秒。\n升级前会自动备份当前二进制（可回滚）。'))
				return false;
			var btn = ev.currentTarget;
			btn.disabled = true;
			btn.textContent = '升级中…（请勿关闭页面）';
			return fetchJson(INSTALL_URL, 'POST').then(function(r) {
				if (r && r.ok) {
					ui.addNotification(null, E('p', {}, [
						'升级完成。备份: ' + (r.backup || '-') + '。' + (r.message || '服务稍后恢复。')
					]), 'info');
					setTimeout(function() { location.reload(); }, 4000);
				} else {
					throw new Error((r && (r.error || r.message)) || '升级失败');
				}
			}).catch(function(err) {
				ui.addNotification(null, E('p', {}, [ '升级失败: ' + (err && err.message ? err.message : String(err)) ]), 'danger');
				btn.disabled = false;
				btn.textContent = '立即升级（重启服务）';
			});
		};

		// ===== 配置区（与 knock 同款 form 控件，标题左控件右同行） =====
		s = m.section(form.NamedSection, 'main', 'wb2api', '配置');

		o = s.option(form.Flag, 'enabled', '启用（仅记录）');
		o.default = o.enabled;
		o.rmempty = false;
		o.description = '仅记录到 UCI；应用到运行中的容器是独立步骤。';

		o = s.option(form.Value, 'listen_port', '监听端口');
		o.datatype = 'port';
		o.default = '7863';
		o.placeholder = '7863';
		o.rmempty = false;
		o.description = 'wb2api 服务监听的端口（当前 :7863）。';

		o = s.option(form.Value, 'api_key', 'API 密钥 / 密码');
		o.password = true;
		o.rmempty = false;
		o.description = '用于访问接口和管理面板的 Bearer 令牌。';

		o = s.option(form.Value, 'auth_dir', '账号数据目录');
		o.default = '/opt/wb2api/data/auths';
		o.rmempty = true;

		o = s.option(form.Value, 'state_file', '状态文件');
		o.default = '/opt/wb2api/data/state.json';
		o.rmempty = true;

		o = s.option(form.Flag, 'auto_update', '自动更新');
		o.rmempty = false;
		o.default = '0';
		o.description = '保存后同步到面板，每天 04:00 自动检查更新（面板原生定时，默认关）。';

		o = s.option(form.ListValue, 'check_interval', '检查间隔');
		o.value('0', '不自动检查');
		o.value('3600', '每 1 小时');
		o.value('21600', '每 6 小时');
		o.value('43200', '每 12 小时');
		o.value('86400', '每 24 小时');
		o.default = '0';
		o.description = '面板原生按每日 04:00 检查；此间隔仅记录（无“每N小时”粒度）。';

		// 保存后把 auto_update 同步到面板：覆盖 m.save，在原保存链完成后调用同步端点
		var origSave = m.save.bind(m);
		m.save = function(cb, silent) {
			return origSave(cb, silent).then(function() {
				return fetchJson(APPLY_AUTO_URL, 'POST');
			}).then(function(r) {
				if (r && r.ok)
					ui.addNotification(null, E('p', {}, [ '自动更新配置已同步到面板：' + (r.note || '') ]), 'info');
				return r;
			});
		};

		return m.render();
	}
});
