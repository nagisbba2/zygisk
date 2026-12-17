#!/system/bin/sh
# uninstall.sh：模块卸载时由 KernelSU / Magisk 自动执行，清理所有运行时残留。
# 模块目录本身由管理器自动删除，这里不重复删。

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

echo "uninstall done"
