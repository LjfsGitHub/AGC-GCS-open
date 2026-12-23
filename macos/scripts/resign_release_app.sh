#!/bin/bash
# 对 Release .app 内所有 Mach-O 逐层重签（ffmpeg dylib、libusb、libmpv、插件 framework 等）。
# 供 scripts/build_macos_release.sh 在 Developer ID 签名 + 公证前调用。
set -euo pipefail

APP="${1:?用法: resign_release_app.sh /path/to/agc_flutter.app [SIGN_IDENTITY]}"
SIGN_ID="${2:-${MACOS_SIGN_IDENTITY:-}}"

if [[ -z "$SIGN_ID" ]]; then
  SIGN_ID="$(security find-identity -v -p codesigning | awk -F'"' '/Developer ID Application/ {print $2; exit}')"
fi

if [[ -z "$SIGN_ID" ]]; then
  echo "ERROR: 未找到 Developer ID Application 证书。请在钥匙串安装分发证书，或设置 MACOS_SIGN_IDENTITY。" >&2
  exit 1
fi

ENTITLEMENTS="${SRCROOT:-}/Runner/Release.entitlements"
if [[ ! -f "$ENTITLEMENTS" ]]; then
  ENTITLEMENTS="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/Runner/Release.entitlements"
fi

sign_file() {
  local target="$1"
  local entitlements="${2:-}"
  if [[ -n "$entitlements" && -f "$entitlements" ]]; then
    codesign --force --options runtime --timestamp \
      --entitlements "$entitlements" \
      --sign "$SIGN_ID" "$target"
  else
    codesign --force --options runtime --timestamp \
      --sign "$SIGN_ID" "$target"
  fi
}

echo "=== 重签: $APP ==="
echo "=== 证书: $SIGN_ID ==="

# 1) agc-ffmpeg 内嵌库与 ffmpeg 可执行文件
FFMPEG_DIR="${APP}/Contents/Resources/agc-ffmpeg"
if [[ -d "$FFMPEG_DIR/lib" ]]; then
  for dylib in "$FFMPEG_DIR/lib"/*.dylib; do
    [[ -f "$dylib" ]] || continue
    sign_file "$dylib"
  done
fi
if [[ -x "$FFMPEG_DIR/bin/ffmpeg" ]]; then
  sign_file "$FFMPEG_DIR/bin/ffmpeg"
fi

# 2) libusb
LIBUSB="${APP}/Contents/Frameworks/libusb-1.0.0.dylib"
if [[ -f "$LIBUSB" ]]; then
  sign_file "$LIBUSB"
fi

# 3) 各 plugin / libmpv framework（先签内部 Mach-O，再签 .framework 目录）
FRAMEWORKS_DIR="${APP}/Contents/Frameworks"
if [[ -d "$FRAMEWORKS_DIR" ]]; then
  while IFS= read -r fw; do
    name="$(basename "$fw" .framework)"
    binary=""
    for candidate in \
      "${fw}/Versions/A/${name}" \
      "${fw}/${name}"; do
      if [[ -f "$candidate" ]]; then
        binary="$candidate"
        break
      fi
    done
    if [[ -n "$binary" ]]; then
      sign_file "$binary"
    fi
    sign_file "$fw"
  done < <(find "$FRAMEWORKS_DIR" -maxdepth 1 -name '*.framework' -type d | sort)
fi

# 4) 主程序与 App 包（entitlements 仅用于最外层）
EXEC="${APP}/Contents/MacOS/agc_flutter"
if [[ -f "$EXEC" ]]; then
  sign_file "$EXEC" "$ENTITLEMENTS"
fi
sign_file "$APP" "$ENTITLEMENTS"

codesign --verify --deep --strict --verbose=2 "$APP"
echo "=== 重签完成 ==="
