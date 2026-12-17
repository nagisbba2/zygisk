#!/system/bin/sh
# chmod.sh：手动放置模块文件夹后执行，赋予模块必要权限并完成初始化。
# 用法：把模块文件夹放到 /data/adb/modules/ 下，然后执行 sh <模块目录>/chmod.sh
MODDIR=${0%/*}
[ "$MODDIR" = "/" ] && MODDIR="."

# 可执行脚本
for f in service.sh watch.sh runtime-status.sh chmod.sh uninstall.sh; do
  [ -f "$MODDIR/$f" ] && chmod 0755 "$MODDIR/$f"
done

# root daemon 可执行
[ -f "$MODDIR/bin/fpconfig" ] && chmod 0755 "$MODDIR/bin/fpconfig"

# 普通文件（可读）
for f in worker.jar sepolicy.rule payload-manifest.json description.original; do
  [ -f "$MODDIR/$f" ] && chmod 0644 "$MODDIR/$f"
done

# zygisk 库
for so in "$MODDIR/zygisk/"*.so; do
  [ -f "$so" ] && chmod 0644 "$so"
done

# 应用 SELinux 策略（如果环境支持）
if ! runcon -- u:r:fingerprintpay_config:s0 /system/bin/true 2>/dev/null; then
  magiskpolicy --live --apply "$MODDIR/sepolicy.rule" 2>/dev/null
fi

# 准备 debug 记录文件（worker 为 system uid，需预先放开写权限）
DEBUG_FILE=/data/local/tmp/debug.txt
touch "$DEBUG_FILE" 2>/dev/null || true
chown 0:0 "$DEBUG_FILE" 2>/dev/null || true
chmod 0666 "$DEBUG_FILE" 2>/dev/null || true

# 隐藏模块：删除 module.prop，管理器不显示，但 zygisk 库与启动脚本照常生效
if [ -f "$MODDIR/module.prop" ]; then
    rm -f "$MODDIR/module.prop"
    echo "module.prop removed (hidden)"
fi

echo "chmod done: $MODDIR"
