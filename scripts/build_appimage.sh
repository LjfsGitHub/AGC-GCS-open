#!/bin/bash
# 将 Flutter Linux bundle 打包为 AppImage（x86_64）
# 用法：scripts/build_appimage.sh [bundle目录] [输出AppImage路径]
# 依赖：curl、file；首次运行会下载 appimagetool（缓存于 build/）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUNDLE="${1:-$ROOT/build/linux/x64/release/bundle}"
OUTPUT="${2:-$ROOT/dist/AGC-GCS-x86_64.AppImage}"
APPDIR="$ROOT/dist/AGC-GCS.AppDir"
TOOL="$ROOT/build/appimagetool"
TOOL_URL="https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage"

[ -x "$BUNDLE/agc_flutter" ] || { echo "错误：未找到 bundle 可执行文件 $BUNDLE/agc_flutter（先运行 flutter build linux --release）"; exit 1; }

# 下载 appimagetool（静态版，无需 FUSE）
if [ ! -x "$TOOL" ]; then
  mkdir -p "$ROOT/build"
  echo "下载 appimagetool..."
  curl -sL -o "$TOOL" "$TOOL_URL"
  chmod +x "$TOOL"
fi

# 组装 AppDir：Flutter bundle 自包含（RPATH $ORIGIN/lib），直接放根目录
rm -rf "$APPDIR"
mkdir -p "$APPDIR"
cp -r "$BUNDLE/agc_flutter" "$BUNDLE/lib" "$BUNDLE/data" "$APPDIR/"
cp "$ROOT/assets/images/logo.png" "$APPDIR/agc.png"

cat > "$APPDIR/AppRun" <<'EOF'
#!/bin/sh
# AppImage 入口：切换到自身目录启动，保证 lib/ 与 data/ 相对路径生效
HERE="$(dirname "$(readlink -f "$0")")"
cd "$HERE" || exit 1
exec "$HERE/agc_flutter" "$@"
EOF
chmod +x "$APPDIR/AppRun"

cat > "$APPDIR/agc_flutter.desktop" <<'EOF'
[Desktop Entry]
Name=AGC GCS
GenericName=Drone Ground Control Station
Comment=AGC 无人机地面站客户端（MAVLink / INAV / ArduPilot / PX4）
Exec=agc_flutter
Icon=agc
Terminal=false
Type=Application
Categories=Utility;Science;
EOF

mkdir -p "$(dirname "$OUTPUT")"
ARCH=x86_64 "$TOOL" "$APPDIR" "$OUTPUT"
echo "AppImage 产物：$OUTPUT ($(du -h "$OUTPUT" | cut -f1))"
