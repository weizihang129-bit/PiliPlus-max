#!/usr/bin/env bash
# 打通用 APK（arm64-v8a + armeabi-v7a 合并，一个包通吃所有手机）
#
# 前置：Flutter SDK 与 JDK 17+ 可用。可显式指定：
#   FLUTTER_ROOT=/path/to/flutter ANDROID_HOME=/path/to/android-sdk bash tools/build-apk-universal.sh
# 未指定时使用 PATH 里的 flutter / 系统默认 Android SDK。
set -e

ROOT=$(cd "$(dirname "$0")/.." && pwd)

if [ -n "${FLUTTER_ROOT:-}" ] && [ -x "$FLUTTER_ROOT/bin/flutter" ]; then
  FLUTTER_BIN="$FLUTTER_ROOT/bin/flutter"
else
  FLUTTER_BIN=$(command -v flutter || true)
fi
[ -z "$FLUTTER_BIN" ] && { echo "找不到 flutter，请设置 FLUTTER_ROOT 或加入 PATH"; exit 1; }

[ -n "${ANDROID_HOME:-}" ] && export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"
[ -n "${JAVA_HOME:-}" ] && export PATH="$JAVA_HOME/bin:$PATH"

# 国内镜像（可按需去掉）
export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"
export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"

cd "$ROOT"

if [ ! -f pili_release.json ]; then
  echo "缺少 pili_release.json（被 .gitignore 忽略）。先跑一次：bash tools/bump-version.sh"
  exit 1
fi

echo "[1/3] flutter build apk --release (universal: arm + arm64)"
"$FLUTTER_BIN" build apk --release \
  --target-platform android-arm,android-arm64 \
  --dart-define-from-file=pili_release.json \
  --no-pub

# [2/3] 按项目既定命名复制一份带版本号的包到 out/。
# 历史 2.2.1.13 起一直用 PiliPlus_max_<ver>_共存版_装这个.apk 投送，
# 直接发 build/app/outputs/flutter-apk/app-release.apk 无法分辨版本。
VER=$(grep -oE '"pili.name":"[0-9.]+(-pre[0-9]*)?"' pili_release.json | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(-pre[0-9]*)?' || true)
SRC=build/app/outputs/flutter-apk/app-release.apk
if [ -z "$VER" ]; then
  echo "[2/3] ！无法从 pili_release.json 解析版本号，跳过改名"
elif [ ! -f "$SRC" ]; then
  echo "[2/3] ！未找到 $SRC，跳过改名"
else
  mkdir -p out
  DEST="out/PiliPlus_max_${VER}_共存版_装这个.apk"
  cp -f "$SRC" "$DEST"
  echo "[2/3] 投送用这个：$DEST"
fi

echo "[3/3] 产物："
ls -lh build/app/outputs/flutter-apk/*.apk 2>/dev/null || ls -lh build/app/outputs/apk/release/*.apk 2>/dev/null
[ -n "${VER:-}" ] && ls -lh "out/PiliPlus_max_${VER}_共存版_装这个.apk" 2>/dev/null || true
