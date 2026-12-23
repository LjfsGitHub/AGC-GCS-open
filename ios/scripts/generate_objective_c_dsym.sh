#!/bin/bash
# Dart package objective_c（native assets）会生成 objective_c.framework；默认可能未进入 Archive 的 dSYM，
# App Store Connect（Xcode 16+）会校验嵌入式 framework 的 dSYM UUID。
#
# 注意：须放在「Thin Binary / embed」之后执行，且建议在 Xcode 里为本 Phase 勾选
# "Based on dependency analysis" 时仍声明 outputPaths，或 alwaysOutOfDate=1，否则 Archive 可能被跳过。
set -euo pipefail

APP_NAME="${FULL_PRODUCT_NAME:-${WRAPPER_NAME:-Runner.app}}"
BIN=""

candidates=(
  "${TARGET_BUILD_DIR}/${APP_NAME}/Frameworks/objective_c.framework/objective_c"
  "${BUILT_PRODUCTS_DIR}/${APP_NAME}/Frameworks/objective_c.framework/objective_c"
)

for _c in "${candidates[@]}"; do
  if [[ -f "$_c" ]]; then
    BIN="$_c"
    break
  fi
done

if [[ -z "$BIN" ]]; then
  found="$(find "${TARGET_BUILD_DIR}" "${BUILT_PRODUCTS_DIR}" -path "*/Frameworks/objective_c.framework/objective_c" -type f 2>/dev/null | head -1)"
  [[ -n "$found" ]] && BIN="$found"
fi

if [[ -z "$BIN" || ! -f "$BIN" ]]; then
  echo "note: [objective_c dSYM] 未在 App 的 Frameworks 中找到 objective_c.framework/objective_c，跳过"
  exit 0
fi

if [[ -z "${DWARF_DSYM_FOLDER_PATH:-}" ]]; then
  echo "note: [objective_c dSYM] DWARF_DSYM_FOLDER_PATH 未设置，跳过"
  exit 0
fi

OUT="${DWARF_DSYM_FOLDER_PATH}/objective_c.framework.dSYM"
if [[ -d "$OUT" ]]; then
  rm -rf "$OUT"
fi

echo "[objective_c dSYM] dsymutil: $BIN -> $OUT"
/usr/bin/dsymutil "$BIN" -o "$OUT"

DSYM_BIN="${OUT}/Contents/Resources/DWARF/objective_c"
if [[ ! -f "$DSYM_BIN" ]]; then
  echo "error: [objective_c dSYM] dsymutil 未生成 DWARF 文件: $DSYM_BIN"
  exit 1
fi

APP_UUID="$(xcrun dwarfdump --uuid "$BIN" 2>/dev/null | awk '/UUID:/ {print $2; exit}')"
DSYM_UUID="$(xcrun dwarfdump --uuid "$DSYM_BIN" 2>/dev/null | awk '/UUID:/ {print $2; exit}')"
if [[ -n "$APP_UUID" && -n "$DSYM_UUID" && "$APP_UUID" != "$DSYM_UUID" ]]; then
  echo "error: [objective_c dSYM] UUID 不一致 app=$APP_UUID dSYM=$DSYM_UUID"
  exit 1
fi

echo "[objective_c dSYM] 已生成 (UUID ${DSYM_UUID:-unknown})"

# 仅写入 DWARF_DSYM_FOLDER_PATH 时，部分 Xcode/Flutter Archive 流程不会把「脚本生成的」dSYM 收进 .xcarchive。
# 若在 Archive，显式复制到 xcarchive 的 dSYMs 目录（本地 Xcode 与 Xcode Cloud 变量名不同）。
copy_dsym_to_archive_dest() {
  local dest_parent="$1"
  [[ -z "$dest_parent" || ! -d "$dest_parent" ]] && return 0
  mkdir -p "$dest_parent"
  rm -rf "${dest_parent}/objective_c.framework.dSYM"
  /usr/bin/ditto "$OUT" "${dest_parent}/objective_c.framework.dSYM"
  echo "[objective_c dSYM] 已同步到: ${dest_parent}/objective_c.framework.dSYM"
}

echo "[objective_c dSYM] ACTION=${ACTION:-<unset>} DWARF_DSYM_FOLDER_PATH=${DWARF_DSYM_FOLDER_PATH:-<unset>}"
echo "[objective_c dSYM] ARCHIVE_PATH=${ARCHIVE_PATH:-<unset>} ARCHIVE_DSYMS_PATH=${ARCHIVE_DSYMS_PATH:-<unset>} CI_ARCHIVE_PATH=${CI_ARCHIVE_PATH:-<unset>}"

copy_dsym_to_archive_dest "${ARCHIVE_DSYMS_PATH:-}"
if [[ -n "${ARCHIVE_PATH:-}" ]]; then
  copy_dsym_to_archive_dest "${ARCHIVE_PATH}/dSYMs"
fi
if [[ -n "${CI_ARCHIVE_PATH:-}" ]]; then
  copy_dsym_to_archive_dest "${CI_ARCHIVE_PATH}/dSYMs"
fi

# 若 dSYM 输出目录与产品目录不一致，再在 CONFIGURATION_BUILD_DIR 放一份（与 Runner.app 并列）
if [[ -n "${CONFIGURATION_BUILD_DIR:-}" && "${DWARF_DSYM_FOLDER_PATH}" != "${CONFIGURATION_BUILD_DIR}" ]]; then
  copy_dsym_to_archive_dest "${CONFIGURATION_BUILD_DIR}"
fi
