# luci-wb2api

iStoreOS / OpenWrt 上的 [wb2api-panel](https://github.com/misakano7545/workbuddy2api-panel) LuCI 管理插件。

在 LuCI「服务 → WB2API」里查看网关实时状态、检查/安装更新、并管理基础配置（监听端口、API Key、账号目录、状态文件、自动更新等）。

## iStoreOS 系统配置要求

- **系统**：iStoreOS / OpenWrt，LuCI 需支持新版 JS 视图框架（`menu.d` 注册 + `htdocs/luci-static/resources/view` 加载）。
- **LuCI 模块**：`luci-base`（含 `luci.jsonc`、`luci.model.uci`、`luci.http`、`luci.sys`），iStoreOS 默认已具备。
- **命令行依赖**：`curl`（调用面板 API）、`jq`（同步自动更新配置时处理 JSON）。
- **Docker CLI**：若 wb2api 运行在 Docker 容器内，需安装 `docker` 命令行工具——插件用它读取版本、统计账号数、升级前备份二进制；若 wb2api 直接跑在宿主机上，则无需 Docker，但状态区的部分统计项会不可用。
- **网络**：面板与 LuCI 需在同一台机器（插件通过 `127.0.0.1:<port>` 访问面板 API）；确认 `WB2_PORT`（默认 `7863`）与 wb2api 实际监听端口一致。
- **权限**：需 root 权限执行安装与缓存清理。

## 功能

- **服务状态**：运行状态、当前版本、最新版本、更新是否可用、账号数、接口状态
- **检查更新**：调用面板 `/panel/api/update/check`，展示当前/最新版本
- **立即升级**：调用面板原生 `/panel/api/update/install`（自带失败回滚），升级前自动备份二进制
- **打开管理面板**：新窗口打开 wb2api 自带面板
- **配置**：启用标记、监听端口、API Key（password 类型）、账号目录、状态文件、自动更新、检查间隔
- **自动更新同步**：保存后把 `auto_update` 同步到面板 `update.auto_enabled`（面板原生按每日 04:00 检查）

## 文件结构

```
luci-wb2api/
├── controller/wb2api.lua                              # LuCI controller：状态/更新/安装/配置同步端点
├── menu.d/luci-app-wb2api.json                        # 菜单注册 + 页面入口
└── htdocs/luci-static/resources/view/wb2api.js        # 页面视图（新版 JS 框架）
```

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
```

然后清理 LuCI 缓存并刷新页面：

```sh
rm -rf /tmp/luci-indexcache /tmp/luci-modulecache/
```

菜单入口：**服务 → WB2API**。

## 配置（重要）

打开 `controller/wb2api.lua`，把顶部的 `WB2_KEY` 改成你 wb2api 面板里实际的 API Key：

```lua
local WB2_KEY  = "test_key"   -- ← 改成你的真实 api_key
```

> 仓库里的 `test_key` 是占位符（沿用上游 `config.example.json` 的默认值），不是真实密钥。
> 本插件通过 `127.0.0.1` 调用本机面板 API，请确认 `WB2_PORT`（默认 `7863`）与 wb2api 的监听端口一致。

如果你的 wb2api 跑在容器里并用 host 网络（如本项目），插件同样通过 `127.0.0.1:<port>` 访问，无需额外改动。

## 实现说明

- 状态/更新/安装等端点由 `controller/wb2api.lua` 提供，走 `127.0.0.1:<port>/panel/api/*`。
- 版本检测优先读本地二进制版本，在线查询失败（如 GitHub 限流）时自动兜底。
- 升级前会备份二进制到容器内 `bin/wb2api.bak-luci-<时间戳>`。
- `check_interval` 目前仅记录到 UCI；面板原生只支持「每天一个时间点」的自动检查（默认 04:00），没有「每 N 小时」粒度。

## 许可

MIT
