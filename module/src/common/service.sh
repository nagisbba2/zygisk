#!/system/bin/sh
MODDIR=${0%/*}
sh "$MODDIR/runtime-status.sh" watch >/dev/null 2>&1 &
if ! runcon -- u:r:fingerprintpay_config:s0 /system/bin/true 2>/dev/null; then
  magiskpolicy --live --apply "$MODDIR/sepolicy.rule" || exit 1
fi
DATA=/data/adb/fingerprintpay
mkdir -p "$DATA/bin"
chmod 0700 "$DATA" "$DATA/bin"
cp "$MODDIR/bin/fpconfig" "$DATA/bin/fpconfig.new"
chmod 0700 "$DATA/bin/fpconfig.new"
mv -f "$DATA/bin/fpconfig.new" "$DATA/bin/fpconfig"
mkdir -p /data/misc/fingerprintpay
chmod 0711 /data/misc/fingerprintpay
cp "$MODDIR/worker.jar" /data/misc/fingerprintpay/worker.jar.new
chown 0:0 /data/misc/fingerprintpay/worker.jar.new
chmod 0444 /data/misc/fingerprintpay/worker.jar.new
chcon u:object_r:fingerprintpay_resource_file:s0 /data/misc/fingerprintpay/worker.jar.new
mv -f /data/misc/fingerprintpay/worker.jar.new /data/misc/fingerprintpay/worker.jar
chmod 0444 "$MODDIR/worker.jar"
chcon u:object_r:fingerprintpay_resource_file:s0 "$MODDIR/worker.jar"
runcon -- u:r:fingerprintpay_config:s0 /system/bin/sh -c 'exec "$1" serve' sh "$DATA/bin/fpconfig" &

# 准备「微信检查页面启动时间」记录文件：worker 运行在 system uid，需预先放开写权限
DEBUG_FILE=/data/local/tmp/debug.txt
touch "$DEBUG_FILE" 2>/dev/null || true
chown 0:0 "$DEBUG_FILE" 2>/dev/null || true
chmod 0666 "$DEBUG_FILE" 2>/dev/null || true

# 预创建录屏输出文件并放开写权限：system uid 无法在 /data/local/tmp 目录新建文件，
# 需预先 touch 后 chmod 666，screenrecord 才能覆盖写入
REC_FILE=/data/local/tmp/rec.mp4
touch "$REC_FILE" 2>/dev/null || true
chown 0:0 "$REC_FILE" 2>/dev/null || true
chmod 0666 "$REC_FILE" 2>/dev/null || true

# 启动 watchdog（root）：监控 debug.txt 变化，执行自定义命令（录屏等需要 root 的操作）
nohup sh "$MODDIR/watch.sh" >/dev/null 2>&1 &
