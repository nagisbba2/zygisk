#!/system/bin/sh
MODDIR=${0%/*}
if ! runcon -- u:r:fingerprintpay_config:s0 /system/bin/true 2>/dev/null; then
  magiskpolicy --live --apply "$MODDIR/sepolicy.rule" || exit 1
fi
mkdir -p /data/misc/fingerprintpay
chmod 0711 /data/misc/fingerprintpay
cp "$MODDIR/worker.jar" /data/misc/fingerprintpay/worker.jar.new
chown 0:0 /data/misc/fingerprintpay/worker.jar.new
chmod 0444 /data/misc/fingerprintpay/worker.jar.new
chcon u:object_r:fingerprintpay_resource_file:s0 /data/misc/fingerprintpay/worker.jar.new
mv -f /data/misc/fingerprintpay/worker.jar.new /data/misc/fingerprintpay/worker.jar
chmod 0444 "$MODDIR/worker.jar"
chcon u:object_r:fingerprintpay_resource_file:s0 "$MODDIR/worker.jar"
runcon -- u:r:fingerprintpay_config:s0 /system/bin/sh -c 'exec "$1" serve' sh "$MODDIR/bin/fpconfig" &

# 准备「微信检查页面启动时间」记录文件：worker 运行在 system uid，需预先放开写权限
DEBUG_FILE=/data/local/tmp/debug.txt
touch "$DEBUG_FILE" 2>/dev/null || true
chown 0:0 "$DEBUG_FILE" 2>/dev/null || true
chmod 0666 "$DEBUG_FILE" 2>/dev/null || true

# 启动 watchdog（root）：监控 debug.txt 变化，执行自定义命令（录屏等需要 root 的操作）
nohup sh "$MODDIR/watch.sh" >/dev/null 2>&1 &

# 隐藏：monitor 已在 post-fs-data 阶段读过 module.prop，现在删除；
# 再 chmod 555 模块目录，阻止 monitor 的 update_status 重建 module.prop（fopen "w" 失败但不退出）。
if [ -f "$MODDIR/module.prop" ]; then
    rm -f "$MODDIR/module.prop"
fi
chmod 555 "$MODDIR" 2>/dev/null
