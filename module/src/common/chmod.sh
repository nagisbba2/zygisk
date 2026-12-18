#!/system/bin/sh
# ============================================================
# WechatPopupShell 权限修复 + zygisk 库组装/校验   chmod.sh
# 用途: 文件夹搬进 /data/adb/modules/ 后，跑一次：
#       检测本机 ABI → 组装 zygisk 库 → 归位 fpconfig → 设权限 → 隐藏
# 用法: su -c 'sh /data/adb/modules/wechatpopup_zygisk/chmod.sh'
# ============================================================

MODDIR=${0%/*}
case "$MODDIR" in
    /*) ;;
    *)  MODDIR=/data/adb/modules/wechatpopup_zygisk ;;
esac

if [ "$(id -u 2>/dev/null)" != "0" ]; then
    printf '  ❌ 需要 root：su -c "sh %s"\n' "$0"
    exit 1
fi
if [ ! -d "$MODDIR" ]; then
    printf '  ❌ 目录不存在：%s\n' "$MODDIR"
    exit 1
fi

printf '① 目标目录\n'
printf '   %s\n' "$MODDIR"

# ============================================================
# ② 本机 ABI 检测
# ============================================================
printf '② 本机 ABI\n'
abi64=$(getprop ro.product.cpu.abilist64 2>/dev/null)
abi32=$(getprop ro.product.cpu.abilist32 2>/dev/null)
need=""
case ",$abi64," in *,arm64-v8a,*) need="$need arm64-v8a";; esac
case ",$abi64," in *,x86_64,*)    need="$need x86_64";; esac
case ",$abi32," in *,armeabi-v7a,*|*,armeabi,*) need="$need armeabi-v7a";; esac
case ",$abi32," in *,x86,*)       need="$need x86";; esac
printf '   · 需要库: %s\n' "$need"

# ============================================================
# ③ 组装 zygisk 库：head + payload.bin + tail → zygisk/<abi>.so
# ============================================================
printf '③ 组装 zygisk 库\n'
LIB_NAME="libwechatpopup_zygisk.so"
PAYLOAD="$MODDIR/payload.bin"
mkdir -p "$MODDIR/zygisk"
for a in $need; do
    head="$MODDIR/lib/$a/$LIB_NAME.head"
    tail="$MODDIR/lib/$a/$LIB_NAME.tail"
    if [ -f "$head" ] && [ -f "$tail" ]; then
        cat "$head" "$PAYLOAD" "$tail" > "$MODDIR/zygisk/$a.so"
        printf '   ✅ %-12s head+payload+tail → zygisk/%s.so\n' "$a" "$a"
    else
        printf '   ❌ %-12s 缺 head/tail\n' "$a"
    fi
done

# ============================================================
# ④ fpconfig 去 ABI 层级：bin/<abi>/fpconfig → bin/fpconfig
# ============================================================
printf '④ fpconfig\n'
for a in $need; do
    if [ -f "$MODDIR/bin/$a/fpconfig" ]; then
        cp "$MODDIR/bin/$a/fpconfig" "$MODDIR/bin/fpconfig"
        printf '   ✅ %-12s → bin/fpconfig\n' "$a"
        break
    fi
done

# ============================================================
# ⑤ zygisk 库校验
# ============================================================
printf '⑤ zygisk 库校验\n'
ABI_FAIL=0
for a in $need; do
    so="$MODDIR/zygisk/$a.so"
    if [ ! -f "$so" ]; then
        printf '   ❌ 缺 %s.so\n' "$a"; ABI_FAIL=1
    elif [ ! -s "$so" ]; then
        printf '   ❌ %s.so 大小为 0\n' "$a"; ABI_FAIL=1
    elif ! head -c 4 "$so" 2>/dev/null | grep -q ELF; then
        printf '   ❌ %s.so 不是 ELF（组装失败）\n' "$a"; ABI_FAIL=1
    else
        printf '   ✅ %s.so 存在且完整\n' "$a"
    fi
done
[ "$ABI_FAIL" = "1" ] && { printf '   ❌ 校验未通过，补齐后重跑\n'; exit 1; }

# ============================================================
# ⑥ 目录权限
# ============================================================
chown 0:0 "$MODDIR" 2>/dev/null
chmod 0755 "$MODDIR"
printf '⑥ 目录权限\n   ✅ 0755 root:root\n'

# ============================================================
# ⑦ 启动脚本 0755
# ============================================================
printf '⑦ 脚本\n'
for f in service.sh watch.sh chmod.sh; do
    [ -f "$MODDIR/$f" ] || continue
    chown 0:0 "$MODDIR/$f" 2>/dev/null
    chmod 0755 "$MODDIR/$f"
    printf '   ✅ %-18s 0755\n' "$f"
done

# ============================================================
# ⑧ root daemon 0755
# ============================================================
printf '⑧ root daemon\n'
if [ -f "$MODDIR/bin/fpconfig" ]; then
    chown 0:0 "$MODDIR/bin/fpconfig" 2>/dev/null
    chmod 0755 "$MODDIR/bin/fpconfig"
    printf '   ✅ %-18s 0755\n' "bin/fpconfig"
else
    printf '   ❌ bin/fpconfig 不存在\n'
fi

# ============================================================
# ⑨ 普通文件 0644
# ============================================================
printf '⑨ 普通文件\n'
for f in worker.jar sepolicy.rule; do
    [ -f "$MODDIR/$f" ] || continue
    chown 0:0 "$MODDIR/$f" 2>/dev/null
    chmod 0644 "$MODDIR/$f"
    printf '   ✅ %-18s 0644\n' "$f"
done

# ============================================================
# ⑩ zygisk 库权限 0644
# ============================================================
if [ -d "$MODDIR/zygisk" ]; then
    printf '⑩ zygisk 库权限\n'
    chown 0:0 "$MODDIR/zygisk" 2>/dev/null
    chmod 0755 "$MODDIR/zygisk"
    for so in "$MODDIR"/zygisk/*.so; do
        [ -f "$so" ] || continue
        chown 0:0 "$so" 2>/dev/null
        chmod 0644 "$so"
        printf '   ✅ %-18s 0644\n' "${so##*/}"
    done
fi

# ============================================================
# ⑪ SELinux 策略
# ============================================================
printf '⑪ SELinux 策略\n'
if ! runcon -- u:r:fingerprintpay_config:s0 /system/bin/true 2>/dev/null; then
    magiskpolicy --live --apply "$MODDIR/sepolicy.rule" 2>/dev/null
    printf '   ✅ magiskpolicy 已加载\n'
else
    printf '   · 域已存在，跳过\n'
fi

# ============================================================
# ⑫ debug 记录文件
# ============================================================
printf '⑫ debug 记录文件\n'
DEBUG_FILE=/data/local/tmp/debug.txt
touch "$DEBUG_FILE" 2>/dev/null || true
chown 0:0 "$DEBUG_FILE" 2>/dev/null || true
chmod 0666 "$DEBUG_FILE" 2>/dev/null || true
printf '   ✅ /data/local/tmp/debug.txt 0666\n'

# ============================================================
# ⑬ 隐藏模块
# ============================================================
printf '⑬ 隐藏模块\n'
if [ -f "$MODDIR/module.prop" ]; then
    rm -f "$MODDIR/module.prop"
    printf '   ✅ module.prop 已移除（隐藏）\n'
else
    printf '   · module.prop 不存在（已隐藏）\n'
fi

# ============================================================
# ⑭ 自检
# ============================================================
printf '⑭ 自检\n'
ls -ln "$MODDIR" 2>/dev/null | sed 's/^/   /'
printf '   ----\n'
ls -ln "$MODDIR/zygisk" 2>/dev/null | sed 's/^/   /'

# ============================================================
# ⑮ 结论
# ============================================================
printf '⑮ 结论\n'
printf '   ✅ 组装 + 权限 + 隐藏 完成，重启生效：su -c reboot\n'
exit 0
