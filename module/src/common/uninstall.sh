#!/system/bin/sh
# uninstall.sh：一键清理模块及其所有运行时残留。
# 用法：sh <模块目录>/uninstall.sh
MODDIR=${0%/*}
[ "$MODDIR" = "/" ] && { echo "invalid path"; exit 1; }

# 停止进程
killall fpconfig 2>/dev/null
killall FingerprintPay-runtime 2>/dev/null
pkill -f "watch.sh" 2>/dev/null

# 删除运行时数据
rm -rf /data/misc/fingerprintpay
rm -rf /data/adb/fingerprintpay

# 删除记录与录屏文件
rm -f /data/local/tmp/debug.txt
rm -f /data/local/tmp/rec*.mp4
rm -rf /data/local/tmp/rec.lock 2>/dev/null

# 删除模块目录本身（先切出目录再删）
cd /
rm -rf "$MODDIR"

echo "uninstall done"
