#!/usr/bin/env bash
# 版本递增工具：一次功能改动 = 一个小版本，自动同步三处版本号。
#
# 用法（在仓库根执行）：
#   bash tools/bump-version.sh        # 自动 +1
#   bash tools/bump-version.sh 49     # 指定小版本号（2.2.1.49）
#
# 规则：
#   versionName = 2.2.1.NN           展示给用户、关于页读它
#   versionCode = BASE_CODE + NN     必须单调递增，否则 Android 拒绝覆盖安装
#   同步三处：android/app/build.gradle.kts、pubspec.yaml、pili_release.json
#   只允许用本脚本改版本，不要手改任何一处。
set -e

ROOT=$(cd "$(dirname "$0")/.." && pwd)
KTS="$ROOT/android/app/build.gradle.kts"
PUB="$ROOT/pubspec.yaml"
REL="$ROOT/pili_release.json"

# 版本号基数：与 versionName 前缀 2.2.1 对应。改基数须同步改写 AGENTS.md 的版本铁律。
BASE_CODE=2026120700

CUR=$(grep -oE 'versionName = "2\.2\.1\.[0-9]+"' "$KTS" | head -1 | grep -oE '[0-9]+"' | tr -d '"')
if [ -z "$CUR" ]; then
  echo "无法从 build.gradle.kts 解析当前 versionName，请检查该文件"
  exit 1
fi

if [ -n "$1" ]; then
  NEW=$(printf '%02d' "$1")
else
  NEW=$(printf '%02d' $((10#$CUR + 1)))
fi

VERNAME="2.2.1.${NEW}"
VCODE=$((BASE_CODE + 10#$NEW))
STAMP=$(date +%s)

# 工作区有未提交改动时标记 -dirty：否则所有构建内嵌同一个 HEAD，出问题无法回溯
DIRTY=$(cd "$ROOT" && test -n "$(git status --porcelain)" && echo "-dirty" || true)
HASH=$(cd "$ROOT" && git rev-parse --short=9 HEAD 2>/dev/null || echo "unknown")$DIRTY
# 依赖指纹：lock 变了但版本没变时，能看出构建环境不同
LOCKMD5=$( (md5sum "$ROOT/pubspec.lock" 2>/dev/null || md5 -q "$ROOT/pubspec.lock" 2>/dev/null) | cut -d' ' -f1)

if [ "$VCODE" -gt 2147483647 ]; then
  echo "versionCode $VCODE 超出 Android 上限 2147483647"
  exit 1
fi

sed -i "s/versionName = \"2\.2\.1\.[0-9]*\"/versionName = \"$VERNAME\"/" "$KTS"
sed -i "s/^version: .*/version: 2.2.1+$VCODE/" "$PUB"
printf '{"pili.name":"%s","pili.code":%s,"pili.time":%s,"pili.hash":"%s","pili.lock":"%s"}\n' \
  "$VERNAME" "$VCODE" "$STAMP" "$HASH" "$LOCKMD5" > "$REL"

echo "版本已更新"
echo "  versionName : $VERNAME"
echo "  versionCode : $VCODE"
echo "  buildTime   : $STAMP"
echo "  commit      : $HASH"
echo "  lockfile    : $LOCKMD5"
echo
echo "下一步：bash tools/build-apk-universal.sh"
