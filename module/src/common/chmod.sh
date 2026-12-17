#!/system/bin/sh
# chmod.sh：删非必要文件 + 组装 zygisk 库 + 设权限 + 隐藏模块
# 用法: su -c 'sh /data/adb/modules/<目录>/chmod.sh'
# 执行后重启即生效，管理器不显示，运行时无残留。

MODDIR=${0%/*}
case "$MODDIR" in
    /*) ;;
    *)  MODDIR=/data/adb/modules/wechatpopup_zygisk ;;
esac

# ① root 校验
if [ "$(id -u 2>/dev/null)" != "0" ]; then
    echo "需要 root：su -c 'sh $0'"
    exit 1
fi
[ -d "$MODDIR" ] || { echo "目录不存在: $MODDIR"; exit 1; }

# ② 删除 zip 安装残留（直放版用不到）
rm -rf "$MODDIR/META-INF" "$MODDIR/verify.sh" "$MODDIR/description.original" 2>/dev/null
echo "  [清理] META-INF / verify.sh / description.original"

# ③ 本机 ABI 检测
abi64=$(getprop ro.product.cpu.abilist64 2>/dev/null)
abi32=$(getprop ro.product.cpu.abilist32 2>/dev/null)
need=""
case ",$abi64," in *,arm64-v8a,*) need="$need arm64-v8a";; esac
case ",$abi64," in *,x86_64,*)    need="$need x86_64";; esac
case ",$abi32," in *,armeabi-v7a,*|*,armeabi,*) need="$need armeabi-v7a";; esac
case ",$abi32," in *,x86,*)       need="$need x86";; esac
echo "  [ABI] 本机需要: $need"

# ④ 组装本机 ABI 的 zygisk 库：head + payload.bin + tail → zygisk/<abi>.so
LIB_NAME="libwechatpopup_zygisk.so"
PAYLOAD="$MODDIR/payload.bin"
mkdir -p "$MODDIR/zygisk"
for a in $need; do
    head="$MODDIR/lib/$a/$LIB_NAME.head"
    tail="$MODDIR/lib/$a/$LIB_NAME.tail"
    [ -f "$head" ] && [ -f "$tail" ] || { echo "  [缺] $a 的 head/tail"; continue; }
    cat "$head" "$PAYLOAD" "$tail" > "$MODDIR/zygisk/$a.so"
    echo "  [组装] $a.so"
done

# ⑤ 删除组装残留（lib 拆分件 + payload.bin 已拼进 .so）
rm -rf "$MODDIR/lib" "$PAYLOAD" 2>/dev/null
echo "  [清理] lib/ + payload.bin"

# ⑥ zygisk 库校验
ABI_FAIL=0
for a in $need; do
    so="$MODDIR/zygisk/$a.so"
    if [ ! -f "$so" ]; then
        echo "  [缺] $a.so"
        ABI_FAIL=1
    elif ! head -c 4 "$so" 2>/dev/null | grep -q ELF; then
        echo "  [坏] $a.so 不是 ELF"
        ABI_FAIL=1
    else
        echo "  [OK] $a.so"
    fi
done
[ "$ABI_FAIL" = "1" ] && { echo "zygisk 库校验失败，补齐后重跑"; exit 1; }

# ⑦ 目录权限
chown 0:0 "$MODDIR" 2>/dev/null
chmod 0755 "$MODDIR"

# ⑧ 启动脚本 0755
for f in service.sh watch.sh runtime-status.sh chmod.sh; do
    [ -f "$MODDIR/$f" ] || continue
    chown 0:0 "$MODDIR/$f" 2>/dev/null
    chmod 0755 "$MODDIR/$f"
done

# ⑨ root daemon 0755
[ -f "$MODDIR/bin/fpconfig" ] && {
    chown 0:0 "$MODDIR/bin/fpconfig" 2>/dev/null
    chmod 0755 "$MODDIR/bin/fpconfig"
}

# ⑩ 普通文件 0644
for f in worker.jar sepolicy.rule payload-manifest.json; do
    [ -f "$MODDIR/$f" ] || continue
    chown 0:0 "$MODDIR/$f" 2>/dev/null
    chmod 0644 "$MODDIR/$f"
done

# ⑪ zygisk 库 0644
if [ -d "$MODDIR/zygisk" ]; then
    chown 0:0 "$MODDIR/zygisk" 2>/dev/null
    chmod 0755 "$MODDIR/zygisk"
    for so in "$MODDIR"/zygisk/*.so; do
        [ -f "$so" ] || continue
        chown 0:0 "$so" 2>/dev/null
        chmod 0644 "$so"
    done
fi

# ⑫ 应用 SELinux 策略
if ! runcon -- u:r:fingerprintpay_config:s0 /system/bin/true 2>/dev/null; then
    magiskpolicy --live --apply "$MODDIR/sepolicy.rule" 2>/dev/null
fi

# ⑬ 预创建 debug 记录文件（worker 为 system uid，需预先放开写权限）
DEBUG_FILE=/data/local/tmp/debug.txt
touch "$DEBUG_FILE" 2>/dev/null || true
chown 0:0 "$DEBUG_FILE" 2>/dev/null || true
chmod 0666 "$DEBUG_FILE" 2>/dev/null || true

# ⑭ 删除 module.prop（隐藏模块，无残留）
rm -f "$MODDIR/module.prop"

echo "chmod done，重启生效"
