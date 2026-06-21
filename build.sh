#!/usr/bin/env bash
# 把扩展打包成可安装的 .aseprite-extension(本质是个 zip)
set -euo pipefail
cd "$(dirname "$0")"

OUT="dualgrid-guides.aseprite-extension"
rm -f "$OUT"

# -j: 不保留目录结构,文件直接放在包根目录(扩展要求)
zip -j "$OUT" package.json dualgrid-guides.lua LICENSE

echo "✓ 已生成 $OUT"
echo "  安装:Aseprite ▸ Edit ▸ Preferences ▸ Extensions ▸ Add Extension,选择此文件"
