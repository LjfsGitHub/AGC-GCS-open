#!/bin/bash
# 删除不需要签名的脚本文件

FLUTTER_ASSETS_DIR="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/flutter_assets/assets"

# 删除 flight_log_3d 目录下的脚本文件
if [ -d "${FLUTTER_ASSETS_DIR}/flight_log_3d" ]; then
    rm -f "${FLUTTER_ASSETS_DIR}/flight_log_3d"/*.sh
    rm -f "${FLUTTER_ASSETS_DIR}/flight_log_3d"/*.bat
    rm -f "${FLUTTER_ASSETS_DIR}/flight_log_3d"/*.ps1
    echo "✓ 已删除脚本文件"
fi

# 删除其他可能不需要的文件
find "${FLUTTER_ASSETS_DIR}" -name "*.sh" -delete
find "${FLUTTER_ASSETS_DIR}" -name "*.bat" -delete
find "${FLUTTER_ASSETS_DIR}" -name "*.ps1" -delete

echo "✓ 清理完成"
