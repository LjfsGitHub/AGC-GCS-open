#!/bin/bash
# Archive 安装阶段再复制 libmpv dSYM（与 objective_c 脚本同理）。
set -euo pipefail

libmpv_names=(
  Ass Avcodec Avfilter Avformat Avutil Dav1d Freetype Fribidi Harfbuzz
  Mbedcrypto Mbedtls Mbedx509 Mpv Png16 Swresample Swscale Uchardet Xml2
)

SRC_DIR="${DWARF_DSYM_FOLDER_PATH:-}"
if [[ -z "$SRC_DIR" || ! -d "$SRC_DIR" ]]; then
  echo "note: [libmpv dSYM→Archive] DWARF_DSYM_FOLDER_PATH 未设置，跳过"
  exit 0
fi

copy_one() {
  local src="$1"
  local dest_root="$2"
  [[ -z "$dest_root" ]] && return 0
  mkdir -p "$dest_root"
  local name
  name="$(basename "$src")"
  rm -rf "${dest_root}/${name}"
  /usr/bin/ditto "$src" "${dest_root}/${name}"
  echo "[libmpv dSYM→Archive] ditto -> ${dest_root}/${name}"
}

echo "[libmpv dSYM→Archive] ARCHIVE_PATH=${ARCHIVE_PATH:-<unset>} ARCHIVE_DSYMS_PATH=${ARCHIVE_DSYMS_PATH:-<unset>} CI_ARCHIVE_PATH=${CI_ARCHIVE_PATH:-<unset>}"

copied=0
for fw_name in "${libmpv_names[@]}"; do
  src="${SRC_DIR}/${fw_name}.framework.dSYM"
  if [[ ! -d "$src" ]]; then
    continue
  fi
  copy_one "$src" "${ARCHIVE_DSYMS_PATH:-}"
  [[ -n "${ARCHIVE_PATH:-}" ]] && copy_one "$src" "${ARCHIVE_PATH}/dSYMs"
  [[ -n "${CI_ARCHIVE_PATH:-}" ]] && copy_one "$src" "${CI_ARCHIVE_PATH}/dSYMs"
  copied=$((copied + 1))
done

if [[ "$copied" -eq 0 ]]; then
  echo "note: [libmpv dSYM→Archive] 未找到 libmpv dSYM，跳过（请先成功执行 Generate libmpv dSYMs）"
fi

exit 0
