#!/usr/bin/env bash
# 一键构建 luci-app-wb2api：把 wb2api 主程序 + LuCI 管理界面打包成单个 OpenWrt/iStoreOS apk。
#
# 支持三架构（TARGET 环境变量）：
#   TARGET=x86_64                  # 默认，iStoreOS x86 真机（N3700 等）
#   TARGET=aarch64_cortex-a53      # arm64，通用 64 位 ARM（armsr/armv8）
#   TARGET=arm_cortex-a7_neon-vfpv4 # armv7，通用 32 位 ARM（armsr/armv7 eabi）
#
# 产物：bin/luci-app-wb2api_<VERSION>_<TARGET>.apk （ADB 格式，apk add 安装）
#
# 前置：curl、tar、python3(带 zstandard) 或系统 zstd。Go 与 OpenWrt SDK 会自动下载到 .build/。
# 用法：./build.sh [版本号]
#       TARGET=aarch64_cortex-a53 ./build.sh 2026.12.07.1
#       TARGET=arm_cortex-a7_neon-vfpv4 ./build.sh 2026.12.07.1
#       BUILD_TOOLCHAIN=system ./build.sh   使用系统已装的 go + apk（跳过下载，仅 x86_64）

set -euo pipefail

VERSION="${1:-2026.12.07.1}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/.build"
OUT="$ROOT/bin"
GO_VER="1.26.10"
GO_URL="https://dl.google.com/go/go${GO_VER}.linux-amd64.tar.gz"
PKG_NAME="luci-app-wb2api"
MIRROR="https://mirrors.sustech.edu.cn/openwrt/releases/25.12.6/targets"

TARGET="${TARGET:-x86_64}"

# ---- 架构映射：SDK 文件名 / SDK 下载子路径 / apk arch / Go GOARCH / GOARM ----
case "$TARGET" in
  x86_64)
    SDK_SUB="x86/64"
    SDK_FILE="openwrt-sdk-25.12.6-x86-64_gcc-14.3.0_musl.Linux-x86_64.tar.zst"
    GOARCH="amd64"; GOARM=""
    ;;
  aarch64_cortex-a53)
    SDK_SUB="armsr/armv8"
    SDK_FILE="openwrt-sdk-25.12.6-armsr-armv8_gcc-14.3.0_musl.Linux-x86_64.tar.zst"
    GOARCH="arm64"; GOARM=""
    ;;
  arm_cortex-a7_neon-vfpv4)
    SDK_SUB="armsr/armv7"
    SDK_FILE="openwrt-sdk-25.12.6-armsr-armv7_gcc-14.3.0_musl_eabi.Linux-x86_64.tar.zst"
    GOARCH="arm"; GOARM="7"
    ;;
  *)
    echo "未知 TARGET=$TARGET（可选 x86_64 / aarch64_cortex-a53 / arm_cortex-a7_neon-vfpv4）" >&2
    exit 1
    ;;
esac
SDK_URL="$MIRROR/$SDK_SUB/$SDK_FILE"

echo "==> 构建 $PKG_NAME v$VERSION  TARGET=$TARGET (GOARCH=$GOARCH${GOARM:+ GOARM=$GOARM})"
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

# ---------- 2. 交叉编译主程序（纯静态，兼容 musl） ----------
BIN="$BUILD/wb2api-$TARGET"
echo "==> 编译 wb2api 主程序（CGO_ENABLED=0 GOARCH=$GOARCH${GOARM:+ GOARM=$GOARM} 静态）..."
(
  cd "$ROOT/src"
  if [ -n "$GOARM" ]; then
    CGO_ENABLED=0 GOOS=linux GOARCH="$GOARCH" GOARM="$GOARM" \
      GOPROXY="${GOPROXY:-https://goproxy.cn,direct}" \
      "$GO_BIN" build -trimpath \
      -ldflags="-s -w -X main.appVersion=${VERSION}" \
      -o "$BIN" ./cmd/server
  else
    CGO_ENABLED=0 GOOS=linux GOARCH="$GOARCH" \
      GOPROXY="${GOPROXY:-https://goproxy.cn,direct}" \
      "$GO_BIN" build -trimpath \
      -ldflags="-s -w -X main.appVersion=${VERSION}" \
      -o "$BIN" ./cmd/server
  fi
)
echo "==> 二进制大小: $(stat -c%s "$BIN") bytes"

# ---------- 3. 获取 apk 打包工具（SDK 自带 apk mkpkg，产出 ADB 格式） ----------
if [ "${BUILD_TOOLCHAIN:-}" = "system" ]; then
  APK_BIN="$(command -v apk)"
else
  SDK_DIR="$BUILD/sdk-$TARGET"
  APK_BIN="$SDK_DIR/staging_dir/host/bin/apk"
  if [ ! -x "$APK_BIN" ]; then
    echo "==> 下载 OpenWrt SDK (~$(echo $SDK_FILE | grep -q armv8 && echo 259 || (echo $SDK_FILE | grep -q armv7 && echo 231 || echo 286))MB) ..."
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
PKGROOT="$BUILD/pkgroot-$TARGET"
rm -rf "$PKGROOT"
mkdir -p "$PKGROOT"
cp -a "$ROOT/package/luci-app-wb2api/files/." "$PKGROOT/"
mkdir -p "$PKGROOT/usr/bin"   # git 不跟踪空目录，clone 后 files/usr/bin 可能不存在
install -m 755 "$BIN" "$PKGROOT/usr/bin/wb2api"

# ---------- 5. 打包为 apk（ADB 格式） ----------
APK_OUT="$OUT/${PKG_NAME}_${VERSION}_${TARGET}.apk"
echo "==> 打包 $APK_OUT ..."
"$APK_BIN" mkpkg --allow-untrusted \
  --info "name:${PKG_NAME}" \
  --info "version:${VERSION}-r1" \
  --info "arch:${TARGET}" \
  --info "description:WorkBuddy 转 OpenAI 接口网关 + LuCI 管理界面" \
  --info "license:MIT" \
  --info "origin:${PKG_NAME}" \
  --info "url:https://github.com/misakano7545/workbuddy2api-panel" \
  --info "maintainer:bluemink" \
  --files "$PKGROOT" \
  --output "$APK_OUT"

echo "==> 完成: $APK_OUT ($(stat -c%s "$APK_OUT") bytes)"
echo "==> 安装: apk add --allow-untrusted $APK_OUT"

# ---------- 6. 打包为 ipk（opkg 格式，老版 OpenWrt 用） ----------
# ipk = gzip( tar( debian-binary + control.tar.gz + data.tar.gz ) )
# 内联实现，不依赖 SDK 的 ipkg-build，三架构通用、可复现（固定 mtime）。
IPK_OUT="$OUT/${PKG_NAME}_${VERSION}-r1_${TARGET}.ipk"
echo "==> 打包 $IPK_OUT ..."
rm -rf "$PKGROOT/CONTROL"   # 清理可能的残留（data 包不应含 CONTROL）
IPK_TMP="$BUILD/ipk-tmp-$TARGET"
rm -rf "$IPK_TMP"; mkdir -p "$IPK_TMP/control"
cat > "$IPK_TMP/control/control" <<EOF
Package: ${PKG_NAME}
Version: ${VERSION}-r1
Architecture: ${TARGET}
Maintainer: bluemink
Source: https://github.com/misakano7545/workbuddy2api-panel
Section: net
Priority: optional
Description: WorkBuddy 转 OpenAI 接口网关 + LuCI 管理界面
EOF
MTIME="@${SOURCE_DATE_EPOCH:-$(date +%s)}"
echo "2.0" > "$IPK_TMP/debian-binary"
( cd "$PKGROOT" && tar --format=gnu --numeric-owner --sort=name --mtime="$MTIME" -czf "$IPK_TMP/data.tar.gz" . )
( cd "$IPK_TMP/control" && tar --format=gnu --numeric-owner --sort=name --mtime="$MTIME" -czf "$IPK_TMP/control.tar.gz" ./control )
( cd "$IPK_TMP" && tar --format=gnu --numeric-owner --sort=name --mtime="$MTIME" -cf - ./debian-binary ./data.tar.gz ./control.tar.gz | gzip -n > "$IPK_OUT" )
echo "==> 完成: $IPK_OUT ($(stat -c%s "$IPK_OUT") bytes)"
echo "==> 安装: opkg install $IPK_OUT"
