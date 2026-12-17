#!/bin/bash
# 一键构建 WechatPopupShell Zygisk 模块 release zip
# 环境要求：Linux x86_64/aarch64 + Android SDK(compileSdk 37, build-tools 37, NDK 30) + cmake + ninja + python3
set -euo pipefail

cd "$(dirname "$0")/module"

# 若未设置 ANDROID SDK 路径，尝试常见位置
if [ -z "${ANDROID_SDK_ROOT:-}" ] && [ -z "${ANDROID_HOME:-}" ]; then
  for sdk in /opt/android-sdk "$HOME/Android/Sdk" "$HOME/android-sdk" /usr/lib/android-sdk; do
    if [ -d "$sdk/platforms" ] || [ -d "$sdk/ndk" ]; then
      export ANDROID_SDK_ROOT="$sdk"
      echo "使用 Android SDK: $sdk"
      break
    fi
  done
fi

if [ -z "${ANDROID_SDK_ROOT:-}" ] && [ -z "${ANDROID_HOME:-}" ]; then
  echo "错误：未找到 Android SDK，请设置 ANDROID_SDK_ROOT 或 ANDROID_HOME"
  echo "需要：compileSdk 37 / build-tools 37.0.0 / NDK 30.0.16248370"
  exit 1
fi

echo "=== 开始构建（约 10-20 分钟，视机器而定）==="
bash build.sh :module:assembleRelease

echo ""
echo "=== 构建完成 ==="
ls -la build/release/*.zip 2>/dev/null || echo "未找到产物，请检查上方错误日志"
