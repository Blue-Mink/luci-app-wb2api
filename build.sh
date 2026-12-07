#!/usr/bin/env bash
# 一键构建 luci-app-wb2api：把 wb2api 主程序 + LuCI 管理界面打包成单个 OpenWrt/iStoreOS apk。
#
# 产物：bin/luci-app-wb2api_<VERSION>_x86_64.apk  （ADB 格式，apk add 安装）
#
# 前置：curl、tar、python3(带 zstandard) 或系统 zstd。Go 与 OpenWrt SDK 会自动下载到 .build/。
# 用法：./build.sh [版本号]        默认版本 2026.12.07.1
#       BUILD_TOOLCHAIN=system ./build.sh   使用系统已装的 go + apk（跳过下载）

set -euo pipefail

VERSION="${1:-2026.12.07.1}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/.build"
OUT="$ROOT/bin"
GO_VER="1.26.10"
SDK_FILE="openwrt-sdk-25.12.6-x86-64_gcc-14.3.0_musl.Linux-x86_64.tar.zst"
SDK_URL="https://mirrors.sustech.edu.cn/openwrt/releases/25.12.6/targets/x86/64/$SDK_FILE"
GO_URL="https://dl.google.com/go/go${GO_VER}.linux-amd64.tar.gz"
PKG_NAME="luci-app-wb2api"

echo "==> 构建 $PKG_NAME v$VERSION"
mkdir -p "$BUILD" "$OUT"

# ---------- 1. Go 工具链 ----------
if [ "${BUILD_TOOLCHAIN:-}" = "system" ]; then
  GO_BIN="$(command -v go)"
  echo "==> 使用系统 Go: $GO_BIN"
else
  GO_DIR="$BUILD/go"
  if [ ! -x "$GO_DIR/bin/go" ]; then
    echo "==> 下载 Go $GO_VER ..."
    curl -fL --retry 3 "$GO_URL" -o "$BUILD/go.tar.gz"
    mkdir -p "$GO_DIR"
    tar xzf "$BUILD/go.tar.gz" -C "$GO_DIR" --strip-components=1
  fi
  GO_BIN="$GO_DIR/bin/go"
  echo "==> Go: $($GO_BIN version)"
fi

# ---------- 2. 编译主程序（纯静态，兼容 musl） ----------
echo "==> 编译 wb2api 主程序（CGO_ENABLED=0 静态）..."
(
  cd "$ROOT/src"
  CGO_ENABLED=0 GOPROXY="${GOPROXY:-https://goproxy.cn,direct}" \
    "$GO_BIN" build -trimpath \
    -ldflags="-s -w -X main.appVersion=${VERSION}" \
    -o "$BUILD/wb2api" ./cmd/server
)
echo "==> 二进制大小: $(stat -c%s "$BUILD/wb2api") bytes"

# ---------- 3. 获取 apk 打包工具（SDK 自带 apk mkpkg，产出 ADB 格式） ----------
if [ "${BUILD_TOOLCHAIN:-}" = "system" ]; then
  APK_BIN="$(command -v apk)"
else
  SDK_DIR="$BUILD/sdk"
  APK_BIN="$SDK_DIR/staging_dir/host/bin/apk"
  if [ ! -x "$APK_BIN" ]; then
    echo "==> 下载 OpenWrt SDK (~286MB) ..."
    curl -fL --retry 3 "$SDK_URL" -o "$BUILD/$SDK_FILE"
    echo "==> 解压 SDK ..."
    mkdir -p "$SDK_DIR"
    if command -v zstd >/dev/null 2>&1; then
      zstd -dc "$BUILD/$SDK_FILE" | tar xf - -C "$SDK_DIR" --strip-components=1
    else
      python3 - "$BUILD/$SDK_FILE" "$SDK_DIR" <<'PY'
import sys, zstandard as zstd, tarfile
src, dst = sys.argv[1], sys.argv[2]
with open(src, 'rb') as f, zstd.ZstdDecompressor().stream_reader(f) as r, \
     tarfile.open(fileobj=r, mode='r|') as t:
    for m in t:
        m.path = m.path.split('/', 1)[-1]
        if not m.path:
            continue
        t.extract(m, dst, filter='data')
PY
    fi
  fi
fi
[ -x "$APK_BIN" ] || { echo "找不到 apk 打包工具"; exit 1; }
echo "==> apk 工具: $($APK_BIN --version 2>/dev/null | head -1)"

# ---------- 4. 组装包根目录 ----------
PKGROOT="$BUILD/pkgroot"
rm -rf "$PKGROOT"
mkdir -p "$PKGROOT"
cp -a "$ROOT/package/luci-app-wb2api/files/." "$PKGROOT/"
mkdir -p "$PKGROOT/usr/bin"   # git 不跟踪空目录，clone 后 files/usr/bin 可能不存在
install -m 755 "$BUILD/wb2api" "$PKGROOT/usr/bin/wb2api"

# ---------- 5. 打包为 apk（ADB 格式） ----------
APK_OUT="$OUT/${PKG_NAME}_${VERSION}_x86_64.apk"
echo "==> 打包 $APK_OUT ..."
"$APK_BIN" mkpkg --allow-untrusted \
  --info "name:${PKG_NAME}" \
  --info "version:${VERSION}-r1" \
  --info "arch:x86_64" \
  --info "description:WorkBuddy 转 OpenAI 接口网关 + LuCI 管理界面" \
  --info "license:MIT" \
  --info "origin:${PKG_NAME}" \
  --info "url:https://github.com/misakano7545/workbuddy2api-panel" \
  --info "maintainer:bluemink" \
  --files "$PKGROOT" \
  --output "$APK_OUT"

echo "==> 完成: $APK_OUT ($(stat -c%s "$APK_OUT") bytes)"
echo "==> 安装: apk add --allow-untrusted $APK_OUT"
