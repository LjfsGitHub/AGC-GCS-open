#!/bin/bash
# media_kit libmpv 为预编译 xcframework，Archive 默认不含 dSYM。
# App Store Connect（Xcode 16+）会校验嵌入式 framework 的 dSYM UUID。
# 须在「Embed libmpv frameworks」之后执行。
set -euo pipefail

APP_NAME="${FULL_PRODUCT_NAME:-${WRAPPER_NAME:-Runner.app}}"
FRAMEWORKS_DIR=""

candidates=(
  "${TARGET_BUILD_DIR}/${APP_NAME}/Frameworks"
)
if [[ -n "${BUILT_PRODUCTS_DIR:-}" ]]; then
  candidates+=("${BUILT_PRODUCTS_DIR}/${APP_NAME}/Frameworks")
fi

for _c in "${candidates[@]}"; do
  if [[ -d "$_c" ]]; then
    FRAMEWORKS_DIR="$_c"
    break
  fi
done

if [[ -z "$FRAMEWORKS_DIR" ]]; then
  find_dirs=("${TARGET_BUILD_DIR}")
  [[ -n "${BUILT_PRODUCTS_DIR:-}" ]] && find_dirs+=("${BUILT_PRODUCTS_DIR}")
  found="$(find "${find_dirs[@]}" -path "*/${APP_NAME}/Frameworks" -type d 2>/dev/null | head -1)"
  [[ -n "$found" ]] && FRAMEWORKS_DIR="$found"
fi

if [[ -z "$FRAMEWORKS_DIR" || ! -d "$FRAMEWORKS_DIR" ]]; then
  echo "note: [libmpv dSYM] 未找到 App Frameworks 目录，跳过"
  exit 0
fi

if [[ -z "${DWARF_DSYM_FOLDER_PATH:-}" ]]; then
  echo "note: [libmpv dSYM] DWARF_DSYM_FOLDER_PATH 未设置，跳过"
  exit 0
fi

# 与 embed_libmpv_frameworks.sh 嵌入的 xcframework 名称一致
libmpv_names=(
  Ass Avcodec Avfilter Avformat Avutil Dav1d Freetype Fribidi Harfbuzz
  Mbedcrypto Mbedtls Mbedx509 Mpv Png16 Swresample Swscale Uchardet Xml2
)

copy_dsym_to_archive_dest() {
  local dsym_path="$1"
  local dest_parent="$2"
  [[ -z "$dest_parent" ]] && return 0
  mkdir -p "$dest_parent"
  local name
  name="$(basename "$dsym_path")"
  rm -rf "${dest_parent}/${name}"
  /usr/bin/ditto "$dsym_path" "${dest_parent}/${name}"
  echo "[libmpv dSYM] 已同步到: ${dest_parent}/${name}"
}

generated=0
for fw_name in "${libmpv_names[@]}"; do
  fw_dir="${FRAMEWORKS_DIR}/${fw_name}.framework"
  binary="${fw_dir}/${fw_name}"
  if [[ ! -f "$binary" ]]; then
    continue
  fi

  out="${DWARF_DSYM_FOLDER_PATH}/${fw_name}.framework.dSYM"
  if [[ -d "$out" ]]; then
    rm -rf "$out"
  fi

  echo "[libmpv dSYM] dsymutil: $binary -> $out"
  /usr/bin/dsymutil "$binary" -o "$out" 2>/dev/null || /usr/bin/dsymutil "$binary" -o "$out"

  dwarf="${out}/Contents/Resources/DWARF/${fw_name}"
  if [[ ! -f "$dwarf" ]]; then
    echo "error: [libmpv dSYM] dsymutil 未生成 DWARF: $dwarf"
    exit 1
  fi

  app_uuid="$(xcrun dwarfdump --uuid "$binary" 2>/dev/null | awk '/UUID:/ {print $2; exit}')"
  dsym_uuid="$(xcrun dwarfdump --uuid "$dwarf" 2>/dev/null | awk '/UUID:/ {print $2; exit}')"
  if [[ -n "$app_uuid" && -n "$dsym_uuid" && "$app_uuid" != "$dsym_uuid" ]]; then
    echo "error: [libmpv dSYM] ${fw_name} UUID 不一致 app=$app_uuid dSYM=$dsym_uuid"
    exit 1
  fi

  echo "[libmpv dSYM] ${fw_name}.framework (UUID ${dsym_uuid:-unknown})"
  generated=$((generated + 1))

  copy_dsym_to_archive_dest "$out" "${ARCHIVE_DSYMS_PATH:-}"
  [[ -n "${ARCHIVE_PATH:-}" ]] && copy_dsym_to_archive_dest "$out" "${ARCHIVE_PATH}/dSYMs"
  [[ -n "${CI_ARCHIVE_PATH:-}" ]] && copy_dsym_to_archive_dest "$out" "${CI_ARCHIVE_PATH}/dSYMs"
  if [[ -n "${CONFIGURATION_BUILD_DIR:-}" && "${DWARF_DSYM_FOLDER_PATH}" != "${CONFIGURATION_BUILD_DIR}" ]]; then
    copy_dsym_to_archive_dest "$out" "${CONFIGURATION_BUILD_DIR}"
  fi
done

if [[ "$generated" -eq 0 ]]; then
  echo "note: [libmpv dSYM] App 中未找到 libmpv framework，跳过"
else
  echo "[libmpv dSYM] 已生成 ${generated} 个 dSYM"
fi

exit 0
