<p align="center">
  <img src="icon/wb2api.png" width="96" alt="WB2API" /><br/>
</p>

<h1 align="center">luci-app-wb2api</h1>

<p align="center">
  主程序 + LuCI 管理界面，单仓库一起构建 — 把 WorkBuddy 账号包装成 OpenAI 兼容网关，一条命令装好
</p>

<p align="center">
  <img alt="Version" src="https://img.shields.io/badge/version-2026.12.13.1-2563eb?style=flat-square">
  <img alt="OpenWrt" src="https://img.shields.io/badge/OpenWrt-25.12%2B-blue?style=flat-square">
  <img alt="iStoreOS" src="https://img.shields.io/badge/iStoreOS-25.12-green?style=flat-square">
  <img alt="apk" src="https://img.shields.io/badge/apk-ADB-0f766e?style=flat-square">
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/badge/License-MIT-111827?style=flat-square"></a>
</p>

<p align="center">
  <a href="#安装">安装</a> ·
  <a href="#一键安装脚本">一键脚本</a> ·
  <a href="#能力一览">能力一览</a> ·
  <a href="#配置">配置</a> ·
  <a href="#从源码构建">从源码构建</a> ·
  <a href="#许可与致谢">许可与致谢</a>
</p>

## 这是什么

[wb2api](https://github.com/misakano7545/workbuddy2api-panel) 是一个自托管的 OpenAI 兼容反向代理网关，把腾讯 WorkBuddy / CodeBuddy 账号包装成统一的 `/v1/chat/completions` 服务。

**本仓库把两样东西合在一起，一次构建、一次安装：**

1. **主程序**：wb2api 上游 Go 源码（完整镜像在 [`src/`](src/)，已同步至上游 2026-12-13 main，MIT 许可，保留原作者版权链）
2. **管理界面**：LuCI 插件（状态显示、配置、原生升级入口）

产出 apk + ipk 两种包（每架构各一份），apk 用 `apk add`、ipk 用 `opkg install`，主程序和 LuCI 界面一起装好。

## 安装

| # | 做什么 | 说明 |
| --- | --- | --- |
| 1 | 下载包 | 从 [Releases](releases) 取 `luci-app-wb2api_*.apk`（新版 apk 体系）或 `luci-app-wb2api_*.ipk`（老版 opkg 体系），三种架构按设备选；也可用下方一键脚本自动下载 apk |
| 2 | 安装 | apk：`apk add --allow-untrusted luci-app-wb2api_*.apk`；ipk：`opkg install luci-app-wb2api_*.ipk`；已存在配置不会被覆盖 |
| 3 | 改端口 | 监听端口由 `/etc/wb2api/config.json` 的 `listen` 字段决定（默认 `0.0.0.0:7863`），UCI 的 `listen_port` 仅供页面显示 |
| 4 | 启动 | `chmod +x /etc/init.d/wb2api && /etc/init.d/wb2api start`，不 enable 则不做开机自启 |
| 5 | 打开面板 | LuCI 菜单 **服务 → WB2API**；管理面板 `http://<设备IP>:7863/panel/` |

运行要求：OpenWrt 25.12+ / iStoreOS 25.12，x86-64（`apk ADB` 格式）。需 root 权限，设备上要有 `curl` / `jq`。

> [!IMPORTANT]
> wb2api 官方已限制反代，继续使用有封号风险；面板默认密码 `test_key` 请务必修改。

## 一键安装脚本

仓库自带 [`install-wb2api.sh`](install-wb2api.sh)，把「下载 → md5 校验 → 安装 → 改端口 → 启动 → 健康检查」串成一条命令，幂等可重复执行，改配置前自动备份，且不会 enable 开机自启、不碰其它端口上的实例。

直接从仓库拉取并执行：

```bash
curl -fsSL -o /root/install-wb2api.sh \
  https://raw.githubusercontent.com/Blue-Mink/luci-app-wb2api/main/install-wb2api.sh
chmod +x /root/install-wb2api.sh

sh /root/install-wb2api.sh            # 默认端口 7865
sh /root/install-wb2api.sh 7870       # 指定端口
```

也可用环境变量覆盖版本与校验值：

```bash
VER=<新版本> MD5=<新md5> sh /root/install-wb2api.sh 7865
```

脚本做 6 件事：① 从 GitHub Release 下载 apk → ② md5 校验（不符立即中止）→ ③ `apk add --allow-untrusted` 安装 → ④ 改 `/etc/wb2api/config.json` 的 `listen` 到目标端口并同步 UCI → ⑤ `chmod +x` + 启动/重启 → ⑥ `/healthz` 健康检查并打印面板地址。

> [!TIP]
> `apk add` 不支持直接传 URL（会报 `no such package`），所以一键脚本是「curl 下载 + apk add 本地文件」的组合。重复执行只是重启服务几秒，不会重装或冲掉账号配置。

## 能力一览

| 能力 | 说明 |
| --- | --- |
| OpenAI 兼容网关 | 统一的 `/v1/chat/completions` 接口，把 WorkBuddy / CodeBuddy 账号包装成标准模型服务 |
| 账号管理 | 多账号聚合、健康检查与状态展示，账号数据落在 `/opt/wb2api/data` |
| LuCI 管理界面 | 状态卡片（版本 / 最新 / 账号数 / 接口状态）、配置、打开面板与检查更新入口 |
| 单仓库构建 | 主程序 + LuCI 一起编译打包，产出 apk，无需额外拼装 |
| 幂等一键安装 | md5 校验、改配置留备份、端口参数化、健康检查，重复执行安全 |

## 工作原理

```mermaid
flowchart LR
  A[客户端<br/>OpenAI SDK / 应用] --> B[wb2api 网关<br/>:7863 /panel/]
  B --> C{鉴权 / 路由}
  C --> D[WorkBuddy 账号池<br/>/opt/wb2api/data]
  C --> E[OpenAI 兼容接口<br/>/v1/chat/completions]
  B --> F[LuCI 管理界面<br/>服务 → WB2API]
```

## 配置

UCI 配置在 `/etc/config/wb2api`（可用 `uci show wb2api` 查看）：

| 项 | 默认 | 说明 |
| --- | --- | --- |
| `enabled` | 1 | 启用服务（页面展示用） |
| `listen_port` | 7863 | 页面显示端口；**真正监听端口见下方 config.json** |
| `api_key` | — | API 密钥 / 面板密码（Bearer 令牌） |
| `auth_dir` | /opt/wb2api/data/auths | 账号数据目录 |
| `state_file` | /opt/wb2api/data/state.json | 状态文件 |
| `auto_update` | 0 | 自动更新（面板每日 04:00） |
| `check_interval` | 0 | 检查间隔（仅记录） |

主程序自身配置在 `/etc/wb2api/config.json`（从上游 `config.example.json` 派生），其中 `listen` 字段才是真正监听端口，`auth_dir` / `state_file` 指向账号数据。改完 `api_key` 记得两边同步。

> [!NOTE]
> apk 安装时若 `/etc/config/wb2api` 已存在会拒绝覆盖（配置保护），因此重复安装不会冲掉你的端口和密码；输出里出现的 `1 error` 即指此，属正常现象。

## 从源码构建

一条命令，自动下载 Go 工具链 + OpenWrt SDK，编译并打包。默认 x86_64，另可交叉编译两个 ARM 架构：

```bash
git clone https://github.com/Blue-Mink/luci-app-wb2api.git
cd luci-app-wb2api
./build.sh                                          # 默认 x86_64，版本 2026.12.13.1
TARGET=aarch64_cortex-a53 ./build.sh 2026.12.13.1  # arm64（armsr/armv8）
TARGET=arm_cortex-a7_neon-vfpv4 ./build.sh 2026.12.13.1  # armv7（armsr/armv7 eabi）
```

产物：`bin/luci-app-wb2api_<VERSION>_<TARGET>.apk`（ADB 格式）和 `bin/luci-app-wb2api_<VERSION>-r1_<TARGET>.ipk`（opkg 格式）——**每个架构同时产出 apk + ipk 两种包**，按需选用：

- **apk**：新版 iStoreOS / OpenWrt 25.12+（`apk add --allow-untrusted xxx.apk`）
- **ipk**：老版 OpenWrt / opkg 体系（`opkg install xxx.ipk`）

支持三种 `TARGET`：

| TARGET | 架构 | 适用设备 |
| --- | --- | --- |
| `x86_64`（默认） | x86_64 | x86-64 设备（OpenWrt / iStoreOS） |
| `aarch64_cortex-a53` | arm64 | 通用 64 位 ARM |
| `arm_cortex-a7_neon-vfpv4` | armv7 | 通用 32 位 ARM |

各架构 SDK 独立下载到 `.build/sdk-<TARGET>/`，Go 交叉编译（`CGO_ENABLED=0` 纯静态，无需 C 工具链）。也可用系统已装的工具链跳过下载（仅 x86_64）：

```bash
BUILD_TOOLCHAIN=system ./build.sh
```

构建链：`Go 1.26.10 (CGO_ENABLED=0 静态编译) → wb2api 二进制 → OpenWrt SDK 的 apk mkpkg → ADB 格式 apk`。

`package/luci-app-wb2api/Makefile` 是标准 OpenWrt package 定义，也可放进 SDK 的 `package/` 目录用 `make package/luci-app-wb2api/compile` 构建（需先把预编译二进制放进 `files/usr/bin/wb2api`）。

## 仓库结构

```
.
├── src/                          # 上游 wb2api Go 源码（完整镜像，MIT）
│   ├── cmd/server/               # 主程序入口
│   ├── internal/                 # 核心模块
│   └── go.mod / go.sum
├── package/luci-app-wb2api/      # OpenWrt 包
│   ├── Makefile                  # 标准 BuildPackage 定义
│   └── files/                    # 落到设备的文件
│       ├── usr/bin/wb2api        # 主程序（build.sh 编译产物）
│       ├── etc/init.d/wb2api     # procd 服务
│       ├── etc/config/wb2api     # UCI 配置
│       ├── etc/wb2api/config.json# 主程序配置
│       └── ...                   # LuCI controller / menu.d / acl.d / view
├── install-wb2api.sh             # 一键安装脚本（下载+校验+安装+改端口+启动+体检）
├── build.sh                      # 一键构建脚本
├── icon/wb2api.png               # 项目图标（WorkBuddy 官方 logo）
└── LICENSE                       # MIT
```

## 许可与致谢

主程序源码镜像自 [misakano7545/workbuddy2api-panel](https://github.com/misakano7545/workbuddy2api-panel)（HEAD `6cc1616`），MIT 许可；版权链 Sliverkiss → linguo2625469 → misakano7545，完整 LICENSE 见 [`src/LICENSE`](src/LICENSE)。LuCI 管理界面与一键安装脚本为本仓库原创。项目整体遵循 [MIT License](LICENSE)。

---

<p align="center">如果觉得好用，顺手点个 ⭐ Star 支持一下！<br/>Made with ❤️ by <a href="https://github.com/Blue-Mink">Blue-Mink</a></p>
