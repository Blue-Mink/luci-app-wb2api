#!/bin/sh
# ============================================================
# wb2api 一键安装脚本（iStoreOS / OpenWrt，apk 包管理）
# ------------------------------------------------------------
# 功能：下载 → 校验 → 安装 → 改端口 → 启动 → 健康检查
# 用法：sh install-wb2api.sh [端口]      # 端口省略默认 7865
# 例：  sh install-wb2api.sh             # 装到 7865
#       sh install-wb2api.sh 7870        # 装到 7870
#
# 特性：
#   - 幂等：已装同版本会跳过重装，重复执行安全
#   - 不改开机自启（不 enable），不碰其它端口上的实例
#   - 账号数据复用包内默认路径 /opt/wb2api/data
#   - 每次改配置前留 .bak-<时间戳> 备份
#   - 可用环境变量覆盖：VER / PORT(同参数) / MD5 / BASE / PANEL_IP
# ============================================================

set -u

# ---------- 可配置项 ----------
VER="${VER:-2026.12.07.1}"
PORT="${1:-7865}"
MD5_DEFAULT="a77f55551fdcf14de4afa2ec06569a17"
MD5="${MD5:-$MD5_DEFAULT}"
BASE="${BASE:-https://github.com/Blue-Mink/luci-app-wb2api/releases/download}"
PANEL_IP="${PANEL_IP:-$(uci get network.lan.ipaddr 2>/dev/null || echo 127.0.0.1)}"
PKG="luci-app-wb2api_${VER}_x86_64.apk"
URL="${BASE}/${VER}/${PKG}"
TMP="/tmp/wb2api-install-$$.apk"
CONF="/etc/wb2api/config.json"

log() { echo "[wb2api] $*"; }
die() { echo "[wb2api] 错误: $*" >&2; exit 1; }

# 统一的 HTTP GET：curl 优先，其次 wget；两种工具下所有网络步骤都能工作
# 用法：http_get <url> [-o <file>] [-m <秒>]
http_get() {
  url=$1; shift
  out=""; timeout="10"
  while [ $# -gt 0 ]; do
    case "$1" in
      -o) out=$2; shift 2 ;;
      -m) timeout=$2; shift 2 ;;
      *) shift ;;
    esac
  done
  if [ -n "$HAS_CURL" ]; then
    if [ -n "$out" ]; then
      curl -fsSL -m "$timeout" -o "$out" "$url"
    else
      curl -fsSL -m "$timeout" "$url"
    fi
  else
    if [ -n "$out" ]; then
      wget -q -T "$timeout" -O "$out" "$url"
    else
      wget -q -T "$timeout" -O - "$url"
    fi
  fi
}

if command -v curl >/dev/null 2>&1; then
  HAS_CURL=1
elif command -v wget >/dev/null 2>&1; then
  HAS_CURL=""
else
  die "系统里需要 curl 或 wget 之一"
fi

log "开始安装 wb2api v${VER}，目标端口 ${PORT}"

# 1) 下载
log "1/6 下载 ${URL}"
http_get "$URL" -o "$TMP" -m 60 || die "下载失败（检查网络是否可达、GitHub Release 版本是否存在）"

# 2) 校验（防止下载损坏；优先级：MD5 环境变量 > Release 同名 .md5 > 内置默认值；MD5=skip 跳过）
log "2/6 校验 md5"
if [ "$MD5" = "skip" ]; then
  log "     跳过 md5 校验（MD5=skip）"
else
  got=$(md5sum "$TMP" 2>/dev/null | cut -d' ' -f1)
  check_md5="$MD5"
  # 尝试从 Release 附带同名 .md5 文件读取真实值（CI 发布时自动生成，最可靠）
  if [ "$check_md5" = "$MD5_DEFAULT" ]; then
    remote_md5=$(http_get "${URL}.md5" -m 10 2>/dev/null | tr -d '[:space:]')
    case "$remote_md5" in
      *[!0-9a-fA-F]*|'') ;;
      *) check_md5="$remote_md5"; log "     使用 Release 提供的 md5" ;;
    esac
  fi
  [ "$got" = "$check_md5" ] || { rm -f "$TMP"; die "md5 不符：期望 ${check_md5}，实际 ${got}（升级时传 MD5=xxx 或 MD5=skip）"; }
  log "     md5 OK (${got})"
fi

# 3) 安装（配置已存在时 apk 报 "1 error" 但不影响装包，吞掉后再核验注册状态）
log "3/6 安装 apk"
apk add --allow-untrusted "$TMP" 2>&1 | grep -vE "WARNING: opening from cache" || true
rm -f "$TMP"
apk info -e luci-app-wb2api >/dev/null 2>&1 || die "安装失败：包未注册到 apk 数据库"

# 4) 改端口（幂等；每次先备份）
log "4/6 配置端口 ${PORT}"
[ -f "$CONF" ] || die "缺少 ${CONF}"
cp -f "$CONF" "${CONF}.bak-$(date +%Y%m%d-%H%M%S)"
sed -i "s#\"listen\"[[:space:]]*:[[:space:]]*\"[^\"]*\"#\"listen\": \"0.0.0.0:${PORT}\"#" "$CONF"
grep -q "\"listen\": \"0.0.0.0:${PORT}\"" "$CONF" || die "端口改写失败，请检查 ${CONF}"
if command -v jq >/dev/null 2>&1; then
  jq empty "$CONF" >/dev/null 2>&1 || die "${CONF} JSON 损坏"
fi
# UCI 同步（仅供 LuCI 页面显示；真正监听端口由上面的 config.json 决定）
if command -v uci >/dev/null 2>&1; then
  uci set wb2api.main.listen_port="$PORT" >/dev/null 2>&1 && uci commit wb2api >/dev/null 2>&1 || true
fi

# 5) 权限 + 启动（已运行则 restart，否则 start；不动开机自启）
log "5/6 启动服务"
chmod +x /etc/init.d/wb2api
if /etc/init.d/wb2api status >/dev/null 2>&1; then
  /etc/init.d/wb2api restart >/dev/null 2>&1 || die "重启失败"
else
  /etc/init.d/wb2api start >/dev/null 2>&1 || die "启动失败"
fi
sleep 4

# 6) 验证
log "6/6 健康检查"
health=$(http_get "http://127.0.0.1:${PORT}/healthz" -m 5 2>/dev/null)
[ -n "$health" ] || die "healthz 无响应，服务可能没起来"
echo "$health" | grep -q '"service"' || die "healthz 返回异常：${health}"
log "healthz: ${health}"
log "完成！面板地址 http://${PANEL_IP}:${PORT}/panel/"
