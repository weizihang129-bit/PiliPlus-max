#!/usr/bin/env bash
# 版本递增工具：一次功能改动 = 一个小版本，自动同步三处版本号。
#
# 用法（在仓库根执行）：
#   bash tools/bump-version.sh        # 自动 +1
#   bash tools/bump-version.sh 49     # 指定小版本号（2.2.1.49）
#
# 规则：
#   versionName = <上游版本前缀>.NN[-pre序号]           展示给用户、关于页读它
#   versionCode = 2026120700 + NN     必须单调递增，否则 Android 拒绝覆盖安装
#   同步三处：android/app/build.gradle.kts、pubspec.yaml、pili_release.json
#   只允许用本脚本改版本，不要手改任何一处。
set -e
# 可选第二参数指定已核实的上游数字前缀，例如 98 2.2.2；可带 -pre 序号，默认沿用当前标记。

ROOT=$(cd "$(dirname "$0")/.." && pwd)
KTS="$ROOT/android/app/build.gradle.kts"
PUB="$ROOT/pubspec.yaml"
REL="$ROOT/pili_release.json"

# 全局版本号基数：上游前缀变化时不重置。

CURRENT=$(grep -oE 'versionName = "[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(-pre[0-9]*)?"' "$KTS" | head -1 | cut -d '"' -f2)
if [ -z "$CURRENT" ]; then
  echo "无法从 build.gradle.kts 解析当前版本号"
  exit 1
fi
STEM=${CURRENT%%-*}
CUR=${STEM##*.}
# Display suffix is independent from the numerical platform version.
UP=${2:-${STEM%.*}${CURRENT#"$STEM"}}

if [[ ! "$UP" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-pre[0-9]*)?$ ]]; then
  echo "请使用已核实的上游版本，如 2.2.2-pre3 或 2.2.2" >&2; exit 1
fi
PREFIX=${UP%%-*}
SUFFIX=${UP#"$PREFIX"}
if [ -n "$1" ]; then
  if [[ ! "$1" =~ ^[0-9]{1,9}$ ]]; then
    echo "序号必须是非负整数"; exit 1
  fi
  NEW=$(printf '%02d' "$((10#$1))")
else
  NEW=$(printf '%02d' "$((10#$CUR + 1))")
fi
if (( 10#$NEW <= 10#$CUR )); then
  echo "小版本序号必须递增，不得重置或复用"; exit 1
fi
VERNAME="$PREFIX.$NEW$SUFFIX"
VCODE=$((2026120700 + 10#$NEW))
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

sed -i -E "s/versionName = \"[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(-pre[0-9]*)?\"/versionName = \"$VERNAME\"/" "$KTS"
sed -i "s/^version: .*/version: $PREFIX+$VCODE/" "$PUB"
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
