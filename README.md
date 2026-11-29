<p align="center">
  <img src="icon/wb2api.png" width="120" alt="WB2API logo" />
</p>

<h1 align="center">luci-wb2api</h1>

<p align="center">
  <b>主程序 + LuCI 管理界面，单仓库一起构建，产出可安装的 apk 包</b>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/OpenWrt-25.12%2B-blue" />
  <img src="https://img.shields.io/badge/iStoreOS-25.12-green" />
  <img src="https://img.shields.io/badge/apk-ADB%20format-orange" />
  <img src="https://img.shields.io/badge/license-MIT-blue" />
</p>

---

## 这是什么

[wb2api](https://github.com/misakano7545/workbuddy2api-panel) 是一个自托管的 OpenAI 兼容反向代理网关，把腾讯 WorkBuddy/CodeBuddy 账号包装成统一的 `/v1/chat/completions` 服务。

**本仓库把两样东西合在一起，一次构建、一次安装：**

1. **主程序**：wb2api 上游 Go 源码（完整镜像在 [`src/`](src/)，MIT 许可，保留原作者版权链）
2. **管理界面**：LuCI 插件（状态显示、配置、原生升级入口，与 knock 同款新版 form 框架）

产出一个 apk 包，`apk add` 后主程序和 LuCI 界面一起装好，服务自动启动。

## 快速开始

### 安装（用现成 apk）

从 [Releases](releases) 下载 `luci-app-wb2api_*.apk`，传到设备上：

```sh
apk add --allow-untrusted luci-app-wb2api_*.apk
/etc/init.d/wb2api enable
/etc/init.d/wb2api start
```

LuCI 菜单：**服务 → WB2API**。管理面板：`http://<设备IP>:7863/panel/`。

### 从源码构建

一条命令，自动下载 Go 工具链 + OpenWrt SDK，编译并打包：

```sh
git clone <this-repo>
cd luci-wb2api
./build.sh                      # 默认版本 2026.11.29.1052
./build.sh 2026.11.29.1052      # 指定版本
```

产物：`bin/luci-app-wb2api_<VERSION>_x86_64.apk`（ADB 格式）。

也可用系统已装的工具链跳过下载：

```sh
BUILD_TOOLCHAIN=system ./build.sh
```

构建链：`Go 1.26.10 (CGO_ENABLED=0 静态编译) → wb2api 二进制 → OpenWrt SDK 的 apk mkpkg → ADB 格式 apk`。

### 走 OpenWrt 原生构建系统

`package/luci-app-wb2api/Makefile` 是标准 OpenWrt package 定义，可放进 SDK 的 `package/` 目录用 `make package/luci-app-wb2api/compile` 构建（需先把预编译二进制放进 `files/usr/bin/wb2api`）。

## 仓库结构

```
.
├── src/                          # 上游 wb2api Go 源码（完整镜像，MIT）
│   ├── cmd/server/               # 主程序入口
│   ├── internal/                 # 核心模块
│   ├── go.mod / go.sum
│   └── Dockerfile
├── package/luci-app-wb2api/      # OpenWrt 包
│   ├── Makefile                  # 标准 BuildPackage 定义
│   └── files/                    # 落到设备的文件
│       ├── usr/bin/wb2api        # 主程序（build.sh 编译产物）
│       ├── etc/init.d/wb2api     # procd 服务
│       ├── etc/config/wb2api     # UCI 配置
│       ├── etc/wb2api/config.json# 主程序配置
│       ├── usr/lib/lua/luci/controller/wb2api.lua
│       ├── usr/share/luci/menu.d/luci-app-wb2api.json
│       ├── usr/share/rpcd/acl.d/luci-app-wb2api.json
│       └── www/luci-static/resources/view/wb2api.js
├── build.sh                      # 一键构建脚本
├── icon/wb2api.png               # 项目图标（WorkBuddy 官方 logo）
└── LICENSE                       # MIT
```

## 配置

UCI 配置在 `/etc/config/wb2api`：

| 项 | 默认 | 说明 |
|---|---|---|
| `enabled` | 1 | 启用服务 |
| `listen_port` | 7863 | 监听端口 |
| `api_key` | — | API 密钥 / 面板密码（Bearer 令牌） |
| `auth_dir` | /opt/wb2api/data/auths | 账号数据目录 |
| `state_file` | /opt/wb2api/data/state.json | 状态文件 |
| `auto_update` | 0 | 自动更新（面板每日 04:00） |
| `check_interval` | 0 | 检查间隔（仅记录） |

主程序自身配置在 `/etc/wb2api/config.json`（从上游 `config.example.json` 派生）。改完 `api_key` 记得两边同步。

⚠️ 安全提醒：wb2api 官方已限制反代，继续使用有封号风险；默认密码请务必修改。

## 来源与许可

- 主程序源码镜像自 [misakano7545/workbuddy2api-panel](https://github.com/misakano7545/workbuddy2api-panel)（HEAD `b8c466d`），MIT 许可。
  版权链：Sliverkiss → linguo2625469 → misakano7545，完整 LICENSE 见 [`src/LICENSE`](src/LICENSE)。
- LuCI 管理界面为本仓库原创。
- 项目整体遵循 [MIT](LICENSE)。
