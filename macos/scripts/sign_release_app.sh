#!/usr/bin/bash
# 对 Release .app 内所有 Mach-O 逐层重签（Developer ID + Hardened Runtime）。
# 由 scripts/build_macos_release.sh 调用；也可在已有 .app 上单独执行。
set -euo pipefail

APP="${1:?用法: sign_release_app.sh /path/to/agc_flutter.app [签名身份]}"
IDENTITY="${2:-${MACOS_SIGN_IDENTITY:-Developer ID Application}}"

if ! security find-identity -v -p codesigning | grep -Fq "$IDENTITY"; then
  echo "ERROR: 钥匙串中未找到签名身份: $IDENTITY" >&2
  echo "请在 Apple Developer 创建 Developer ID Application 证书并导入本机。" >&2
  security find-identity -v -p codesigning >&2 || true
  exit 1
fi

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
ENTITLEMENTS="${ROOT}/macos/Runner/Release.entitlements"

sign_file() {
  local target="$1"
  local ent="${2:-}"
  if [[ -n "$ent" ]]; then
    codesign --force --sign "$IDENTITY" --options runtime --timestamp \
      --entitlements "$ent" "$target"
  else
    codesign --force --sign "$IDENTITY" --options runtime --timestamp "$target"
  fi
}

echo "=== 重签 ${APP} ==="
echo "身份: ${IDENTITY}"

# 1) agc-ffmpeg 内 dylib 与 ffmpeg
FFMPEG_DIR="${APP}/Contents/Resources/agc-ffmpeg"
if [[ -d "$FFMPEG_DIR/lib" ]]; then
  for dylib in "$FFMPEG_DIR"/lib/*.dylib; do
    [[ -f "$dylib" ]] || continue
    sign_file "$dylib"
  done
fi
if [[ -x "${FFMPEG_DIR}/bin/ffmpeg" ]]; then
  sign_file "${FFMPEG_DIR}/bin/ffmpeg"
fi

# 2) 独立 dylib（libusb 等）
for dylib in "$APP"/Contents/Frameworks/*.dylib; do
  [[ -f "$dylib" ]] || continue
  sign_file "$dylib"
done

# 3) 插件 framework（先签二进制，再签 bundle）
for fw in "$APP"/Contents/Frameworks/*.framework; do
  [[ -d "$fw" ]] || continue
  name="$(basename "$fw" .framework)"
  binary="${fw}/Versions/A/${name}"
  [[ -f "$binary" ]] || binary="${fw}/${name}"
  if [[ -f "$binary" ]]; then
    sign_file "$binary"
  fi
  sign_file "$fw"
done

# 4) Flutter / App framework
for fw in "$APP"/Contents/Frameworks/{FlutterMacOS,App}.framework; do
  [[ -d "$fw" ]] || continue
  name="$(basename "$fw" .framework)"
  binary="${fw}/Versions/A/${name}"
  [[ -f "$binary" ]] || binary="${fw}/${name}"
  if [[ -f "$binary" ]]; then
    sign_file "$binary"
  fi
  sign_file "$fw"
done

# 5) libmpv 等嵌套 framework
for fw in "$APP"/Contents/Frameworks/{Mpv,Ass,Avcodec,Avformat,Avutil,Avfilter,Swscale,Swresample,Uchardet,Dav1d,Freetype,Fribidi,Harfbuzz,Mbedcrypto,Mbedtls,Mbedx509,Png16,Xml2}.framework; do
  [[ -d "$fw" ]] || continue
  name="$(basename "$fw" .framework)"
  binary="${fw}/Versions/A/${name}"
  [[ -f "$binary" ]] || binary="${fw}/${name}"
  if [[ -f "$binary" ]]; then
    sign_file "$binary"
  fi
  sign_file "$fw"
done

# 6) 主程序与 .app
EXEC="${APP}/Contents/MacOS/agc_flutter"
sign_file "$EXEC" "$ENTITLEMENTS"
sign_file "$APP" "$ENTITLEMENTS"

codesign --verify --deep --strict --verbose=2 "$APP"
echo "=== 签名验证通过 ==="
