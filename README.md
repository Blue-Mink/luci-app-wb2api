<p align="center">
  <img alt="WB2API logo" src="https://img.shields.io/badge/WB2API-LuCI-5b5fc9?style=for-the-badge"><br/>
</p>

<h1 align="center">luci-wb2api</h1>

<p align="center">
  在 iStoreOS / OpenWrt 的 LuCI 里管理 <a href="https://github.com/misakano7545/workbuddy2api-panel">wb2api-panel</a>：<br/>
  看状态、查更新、一键升级、配置网关——服务 → WB2API
</p>

<p align="center">
  <img alt="Platform" src="https://img.shields.io/badge/Platform-iStoreOS%20%7C%20OpenWrt-7c3aed?style=flat-square">
  <img alt="LuCI" src="https://img.shields.io/badge/LuCI-JS%20view-00add8?style=flat-square">
  <img alt="License" src="https://img.shields.io/badge/License-MIT-111827?style=flat-square">
</p>

<p align="center">
  <a href="#预览">预览</a> ·
  <a href="#功能">功能</a> ·
  <a href="#istores-系统配置要求">系统要求</a> ·
  <a href="#安装">安装</a> ·
  <a href="#配置">配置</a>
</p>

## 预览

<p align="center">
  <img src="docs/screenshot-desktop.png" width="92%" alt="桌面端：服务状态 / 配置"/><br/>
  <b>桌面端 · 服务状态 / 配置</b><br/>
  标题左控件右同行 · 状态卡片 · 升级与配置入口
</p>

<p align="center">
  <img src="docs/screenshot-mobile.png" width="46%" alt="移动端：状态 / 配置"/><br/>
  <b>移动端 · 状态 / 配置</b><br/>
  窄屏自适应 · 控件不溢出
</p>

## 功能

| 能力 | 说明 |
| --- | --- |
| 服务状态 | 运行状态、当前/最新版本、更新是否可用、账号数、接口状态 |
| 检查更新 | 调用面板 `/panel/api/update/check`，展示版本差异 |
| 立即升级 | 调用面板原生 `/panel/api/update/install`（自带失败回滚），升级前自动备份二进制 |
| 打开管理面板 | 新窗口打开 wb2api 自带面板 |
| 配置管理 | 监听端口、API Key（password 类型）、账号目录、状态文件、自动更新、检查间隔（UCI） |
| 自动更新同步 | 保存后把 `auto_update` 同步到面板 `update.auto_enabled`（面板原生每日 04:00 检查） |

## iStoreOS 系统配置要求

| 项 | 要求 |
| --- | --- |
| 系统 | iStoreOS / OpenWrt，LuCI 支持新版 JS 视图（`menu.d` 注册 + `htdocs/luci-static/resources/view` 加载） |
| LuCI 模块 | `luci-base`（含 `luci.jsonc`、`luci.model.uci`、`luci.http`、`luci.sys`），默认已具备 |
| 命令行 | `curl`（调用面板 API）、`jq`（同步自动更新时处理 JSON） |
| Docker CLI | wb2api 跑在容器内时需装 `docker` 命令（读版本、统计账号、升级前备份）；宿主机直跑则不需要，但部分状态项不可用 |
| 网络 | 面板与 LuCI 同机（插件走 `127.0.0.1:<port>`），`WB2_PORT` 默认 `7863` 需与 wb2api 实际端口一致 |
| 权限 | 安装与缓存清理需 root |

## 安装

把三个文件按对应路径拷贝到 iStoreOS / OpenWrt：

```sh
mkdir -p /usr/lib/lua/luci/controller \
         /usr/share/luci/menu.d \
         /www/luci-static/resources/view

cp controller/wb2api.lua             /usr/lib/lua/luci/controller/wb2api.lua
cp menu.d/luci-app-wb2api.json       /usr/share/luci/menu.d/luci-app-wb2api.json
cp htdocs/luci-static/resources/view/wb2api.js \
                                     /www/luci-static/resources/view/wb2api.js

rm -rf /tmp/luci-indexcache /tmp/luci-modulecache/   # 清 LuCI 缓存后刷新
```

菜单入口：**服务 → WB2API**。

## 配置

> [!IMPORTANT]
> 打开 `controller/wb2api.lua`，把顶部 `WB2_KEY` 从占位符 `test_key` 改成你面板里实际的 API Key，否则状态/更新接口会鉴权失败。`test_key` 沿用上游 `config.example.json` 的默认值，不是真实密钥。

```lua
local WB2_KEY  = "test_key"   -- ← 改成你的真实 api_key
```

插件通过 `127.0.0.1:<port>` 访问面板；若 wb2api 在容器里用 host 网络（如本项目），同样可直接访问，无需改动。

## 文件结构

```
luci-wb2api/
├── controller/wb2api.lua                          # 状态/更新/安装/配置同步端点
├── menu.d/luci-app-wb2api.json                    # 菜单注册 + 页面入口
├── htdocs/luci-static/resources/view/wb2api.js    # 页面视图（新版 JS 框架）
└── docs/screenshot-*.png                          # 预览截图
```

## 许可

MIT
