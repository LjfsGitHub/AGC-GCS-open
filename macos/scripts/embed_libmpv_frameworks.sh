#!/bin/bash
# 将 media_kit libmpv xcframework slice 打入 .app/Contents/Frameworks，
# 否则运行时 dyld 找不到 @rpath/Mpv.framework。
set -euo pipefail

APP="${BUILT_PRODUCTS_DIR}/${PRODUCT_NAME}.app"
DEST="${APP}/Contents/Frameworks"
SRC_ROOT="${SRCROOT}/Flutter/ephemeral/.symlinks/plugins/media_kit_libs_macos_video/macos/Frameworks"

if [ ! -d "$SRC_ROOT" ]; then
  echo "warning: [Embed libmpv] 未找到 media_kit Frameworks，跳过"
  exit 0
fi

mkdir -p "$DEST"

for slice in "$SRC_ROOT"/*.xcframework/macos-*; do
  [ -d "$slice" ] || continue
  for fw in "$slice"/*.framework; do
    [ -d "$fw" ] || continue
    name="$(basename "$fw")"
    target="${DEST}/${name}"
    if [ -d "$target" ]; then
      rm -rf "$target"
    fi
    echo "[Embed libmpv] ${name}"
    cp -R "$fw" "$DEST/"
  done
done

if [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ]; then
  SIGN_ID="${EXPANDED_CODE_SIGN_IDENTITY}"
else
  SIGN_ID="-"
fi

if [ "$SIGN_ID" != "" ]; then
  for fw in "$DEST"/{Mpv,Ass,Avcodec,Avformat,Avutil,Avfilter,Swscale,Swresample,Uchardet,Dav1d,Freetype,Fribidi,Harfbuzz,Mbedcrypto,Mbedtls,Mbedx509,Png16,Xml2}.framework; do
    [ -d "$fw" ] || continue
    name="$(basename "$fw" .framework)"
    binary="${fw}/Versions/A/${name}"
    [ -f "$binary" ] || binary="${fw}/${name}"
    if [ -f "$binary" ]; then
      codesign --force --sign "$SIGN_ID" --timestamp=none "$binary" 2>/dev/null || true
    fi
    codesign --force --sign "$SIGN_ID" --timestamp=none "$fw" 2>/dev/null || true
  done
fi
