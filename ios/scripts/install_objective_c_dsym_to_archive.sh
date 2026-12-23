#!/bin/bash
# 在「仅安装 / Archive」阶段再复制一次：此时 ARCHIVE_PATH / ARCHIVE_DSYMS_PATH 往往才可用。
# 主脚本 generate_objective_c_dsym.sh 已把 dSYM 写入 DWARF_DSYM_FOLDER_PATH。
set -euo pipefail

SRC="${DWARF_DSYM_FOLDER_PATH:-}/objective_c.framework.dSYM"
if [[ ! -d "$SRC" ]]; then
  echo "note: [objective_c dSYM→Archive] 未找到 ${SRC}，跳过（请先成功执行 Generate objective_c dSYM）"
  exit 0
fi

copy_one() {
  local dest_root="$1"
  [[ -z "$dest_root" ]] && return 0
  mkdir -p "$dest_root"
  rm -rf "${dest_root}/objective_c.framework.dSYM"
  /usr/bin/ditto "$SRC" "${dest_root}/objective_c.framework.dSYM"
  echo "[objective_c dSYM→Archive] ditto -> ${dest_root}/objective_c.framework.dSYM"
}

echo "[objective_c dSYM→Archive] ARCHIVE_PATH=${ARCHIVE_PATH:-<unset>} ARCHIVE_DSYMS_PATH=${ARCHIVE_DSYMS_PATH:-<unset>} CI_ARCHIVE_PATH=${CI_ARCHIVE_PATH:-<unset>}"

copy_one "${ARCHIVE_DSYMS_PATH:-}"
[[ -n "${ARCHIVE_PATH:-}" ]] && copy_one "${ARCHIVE_PATH}/dSYMs"
[[ -n "${CI_ARCHIVE_PATH:-}" ]] && copy_one "${CI_ARCHIVE_PATH}/dSYMs"

exit 0
