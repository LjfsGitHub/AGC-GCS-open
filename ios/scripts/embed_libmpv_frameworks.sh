#!/bin/bash
# 将 media_kit libmpv xcframework slice 打入 Runner.app/Frameworks。
# media_kit_libs_ios_video 动态链接 @rpath/Mpv.framework 等，CocoaPods 1.8.x 不会自动嵌入这些 vendored xcframework。
set -euo pipefail

APP="${TARGET_BUILD_DIR}/${WRAPPER_NAME}"
DEST="${APP}/Frameworks"

candidates=(
  "${SRCROOT}/.symlinks/plugins/media_kit_libs_ios_video/ios/Frameworks"
  "${SRCROOT}/Flutter/ephemeral/.symlinks/plugins/media_kit_libs_ios_video/ios/Frameworks"
)

SRC_ROOT=""
for c in "${candidates[@]}"; do
  if [ -d "$c" ]; then
    SRC_ROOT="$c"
    break
  fi
done

if [ -z "$SRC_ROOT" ]; then
  echo "warning: [Embed libmpv iOS] 未找到 media_kit Frameworks，跳过"
  exit 0
fi

if [ "${PLATFORM_NAME:-iphoneos}" = "iphonesimulator" ]; then
  SLICE_NAME="ios-arm64_x86_64-simulator"
else
  SLICE_NAME="ios-arm64"
fi

mkdir -p "$DEST"

embedded=0
for xf in "$SRC_ROOT"/*.xcframework; do
  [ -d "$xf" ] || continue
  slice="${xf}/${SLICE_NAME}"
  [ -d "$slice" ] || continue
  for fw in "$slice"/*.framework; do
    [ -d "$fw" ] || continue
    name="$(basename "$fw")"
    target="${DEST}/${name}"
    if [ -d "$target" ]; then
      rm -rf "$target"
    fi
    echo "[Embed libmpv iOS] ${name}"
    cp -R "$fw" "$DEST/"
    embedded=$((embedded + 1))
  done
done

if [ "$embedded" -eq 0 ]; then
  echo "warning: [Embed libmpv iOS] 未嵌入任何 framework（slice=${SLICE_NAME}）"
  exit 0
fi

if [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ] && [ "${EXPANDED_CODE_SIGN_IDENTITY}" != "-" ]; then
  SIGN_ID="${EXPANDED_CODE_SIGN_IDENTITY}"
  for fw in "$DEST"/*.framework; do
    [ -d "$fw" ] || continue
    name="$(basename "$fw" .framework)"
    binary="${fw}/${name}"
    if [ -f "$binary" ]; then
      codesign --force --sign "$SIGN_ID" --timestamp=none "$binary" 2>/dev/null || true
    fi
    codesign --force --sign "$SIGN_ID" --timestamp=none "$fw" 2>/dev/null || true
  done
fi
