#!/bin/bash
# 将 Homebrew ffmpeg 及全部 transitive dylib 打入 .app，供沙盒内 RTSP→HLS 中继使用。
set -euo pipefail

APP="${BUILT_PRODUCTS_DIR}/${PRODUCT_NAME}.app"
DEST="${APP}/Contents/Resources/agc-ffmpeg"
BIN_DIR="${DEST}/bin"
LIB_DIR="${DEST}/lib"

FFMPEG_BIN=""
for c in \
  "/opt/homebrew/opt/ffmpeg/bin/ffmpeg" \
  "/usr/local/opt/ffmpeg/bin/ffmpeg" \
  "/opt/homebrew/bin/ffmpeg" \
  "/usr/local/bin/ffmpeg"; do
  if [ -x "$c" ]; then
    FFMPEG_BIN="$(readlink -f "$c" 2>/dev/null || echo "$c")"
    break
  fi
done

if [ -z "$FFMPEG_BIN" ] || [ ! -x "$FFMPEG_BIN" ]; then
  echo "warning: [Embed ffmpeg] 未找到 Homebrew ffmpeg（brew install ffmpeg）"
  exit 0
fi

mkdir -p "$BIN_DIR" "$LIB_DIR"
cp -f "$FFMPEG_BIN" "$BIN_DIR/ffmpeg"
chmod +x "$BIN_DIR/ffmpeg"

copy_homebrew_deps() {
  local target="$1"
  [ -f "$target" ] || return 0
  otool -L "$target" | awk '/homebrew|Cellar/ {print $1}' | while read -r dep; do
    [ -n "$dep" ] || continue
    [ -f "$dep" ] || continue
    local base
    base="$(basename "$dep")"
    local dest="${LIB_DIR}/${base}"
    if [ -f "$dest" ]; then
      continue
    fi
    cp -f "$dep" "$dest"
    copy_homebrew_deps "$dest"
  done
}

copy_homebrew_deps "$BIN_DIR/ffmpeg"
for dylib in "$LIB_DIR"/*.dylib; do
  [ -f "$dylib" ] || continue
  copy_homebrew_deps "$dylib"
done

install_name_tool -delete_rpath "@executable_path/../lib" "$BIN_DIR/ffmpeg" 2>/dev/null || true
install_name_tool -add_rpath "@executable_path/../lib" "$BIN_DIR/ffmpeg" 2>/dev/null || true

for dylib in "$LIB_DIR"/*.dylib; do
  [ -f "$dylib" ] || continue
  base="$(basename "$dylib")"
  install_name_tool -id "@rpath/${base}" "$dylib" 2>/dev/null || true
done

fix_refs() {
  local target="$1"
  otool -L "$target" | awk '/homebrew|Cellar/ {print $1}' | while read -r old; do
    [ -n "$old" ] || continue
    base="$(basename "$old")"
    install_name_tool -change "$old" "@rpath/${base}" "$target" 2>/dev/null || true
  done
}

fix_refs "$BIN_DIR/ffmpeg"
for dylib in "$LIB_DIR"/*.dylib; do
  [ -f "$dylib" ] || continue
  fix_refs "$dylib"
done

if command -v codesign >/dev/null 2>&1; then
  for f in "$LIB_DIR"/*.dylib "$BIN_DIR/ffmpeg"; do
    [ -f "$f" ] || continue
    codesign -f -s - "$f" 2>/dev/null || true
  done
fi

echo "✅ [Embed ffmpeg] ${BIN_DIR}/ffmpeg ($(du -sh "$DEST" | awk '{print $1}'), $(ls "$LIB_DIR" | wc -l | tr -d ' ') dylibs)"
