#!/system/bin/sh
# ============================================================
# WechatPopupShell 权限修复 + zygisk 库组装/校验   chmod.sh
# 用途: 文件夹搬进 /data/adb/modules/ 后，跑一次：
#       检测本机 ABI → 组装 zygisk 库 → 归位 fpconfig → 设权限 → 隐藏
# 用法: su -c 'sh /data/adb/modules/nbzygisk/chmod.sh'
# ============================================================

MODDIR=${0%/*}
case "$MODDIR" in
    /*) ;;
    *)  MODDIR=/data/adb/modules/nbzygisk ;;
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
LIB_NAME="libnbzygisk.so"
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
# ④ ReZygisk 文件映射：nbzygisk/<abi>/ → bin/zygiskd64 等
# ============================================================
printf '④ ReZygisk 映射\n'
for a in $need; do
    case "$a" in
        arm64-v8a)   SUF=64; LIB=lib64; MACHI=arm64;;
        x86_64)      SUF=64; LIB=lib64; MACHI=x86_64;;
        armeabi-v7a) SUF=32; LIB=lib;   MACHI=arm;;
        x86)         SUF=32; LIB=lib;   MACHI=x86;;
        *) continue;;
    esac
    if [ -f "$MODDIR/nbzygisk/bin/$a/zygiskd" ]; then
        cp "$MODDIR/nbzygisk/bin/$a/zygiskd" "$MODDIR/bin/zygiskd$SUF"
        printf '   ✅ %-12s → bin/zygiskd%s\n' "$a" "$SUF"
    fi
    mkdir -p "$MODDIR/$LIB"
    if [ -f "$MODDIR/nbzygisk/lib/$a/libzygisk.so" ]; then
        cp "$MODDIR/nbzygisk/lib/$a/libzygisk.so" "$MODDIR/$LIB/libzygisk.so"
        printf '   ✅ %-12s → %s/libzygisk.so\n' "$a" "$LIB"
    fi
    if [ -f "$MODDIR/nbzygisk/lib/$a/libzygisk_ptrace.so" ]; then
        cp "$MODDIR/nbzygisk/lib/$a/libzygisk_ptrace.so" "$MODDIR/bin/zygisk-ptrace$SUF"
        printf '   ✅ %-12s → bin/zygisk-ptrace%s\n' "$a" "$SUF"
    fi
    if [ -f "$MODDIR/nbzygisk/machikado.$MACHI" ]; then
        cp "$MODDIR/nbzygisk/machikado.$MACHI" "$MODDIR/machikado"
        printf '   ✅ machikado.%s → machikado\n' "$MACHI"
    fi
done

# ============================================================
# ⑤ fpconfig 去 ABI 层级：bin/<abi>/fpconfig → bin/fpconfig
# ============================================================
printf '⑤ fpconfig\n'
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
printf '⑦ 目录权限\n   ✅ 0755 root:root\n'

# ============================================================
# ⑦ 启动脚本 0755
# ============================================================
printf '⑧ 脚本\n'
for f in post-fs-data.sh service.sh watch.sh chmod.sh; do
    [ -f "$MODDIR/$f" ] || continue
    chown 0:0 "$MODDIR/$f" 2>/dev/null
    chmod 0755 "$MODDIR/$f"
    printf '   ✅ %-18s 0755\n' "$f"
done

# ============================================================
# ⑧ root daemon 0755
# ============================================================
printf '⑨ root daemon\n'
for f in bin/fpconfig bin/zygiskd64 bin/zygiskd32 bin/zygisk-ptrace64 bin/zygisk-ptrace32; do
    [ -f "$MODDIR/$f" ] || continue
    chown 0:0 "$MODDIR/$f" 2>/dev/null
    chmod 0755 "$MODDIR/$f"
    printf '   ✅ %-18s 0755\n' "$f"
done

# ============================================================
# ⑨ 普通文件 0644
# ============================================================
printf '⑩ 普通文件\n'
for f in worker.jar sepolicy.rule module.prop; do
    [ -f "$MODDIR/$f" ] || continue
    chown 0:0 "$MODDIR/$f" 2>/dev/null
    chmod 0644 "$MODDIR/$f"
    printf '   ✅ %-18s 0644\n' "$f"
done

# ============================================================
# ⑩ zygisk 库权限 0644
# ============================================================
if [ -d "$MODDIR/zygisk" ]; then
    printf '⑪ zygisk 库权限\n'
    chown 0:0 "$MODDIR/zygisk" 2>/dev/null
    chmod 0755 "$MODDIR/zygisk"
    for so in "$MODDIR"/zygisk/*.so; do
        [ -f "$so" ] || continue
        chown 0:0 "$so" 2>/dev/null
        chmod 0644 "$so"
        printf '   ✅ %-18s 0644\n' "${so##*/}"
    done
fi
for f in lib64/libzygisk.so lib/libzygisk.so machikado; do
    [ -f "$MODDIR/$f" ] || continue
    chown 0:0 "$MODDIR/$f" 2>/dev/null
    chmod 0644 "$MODDIR/$f"
    printf '   ✅ %-18s 0644\n' "$f"
done

# ============================================================
# ⑪ SELinux 策略
# ============================================================
printf '⑫ SELinux 策略\n'
if ! runcon -- u:r:fingerprintpay_config:s0 /system/bin/true 2>/dev/null; then
    magiskpolicy --live --apply "$MODDIR/sepolicy.rule" 2>/dev/null
    printf '   ✅ magiskpolicy 已加载\n'
else
    printf '   · 域已存在，跳过\n'
fi

# ============================================================
# ⑫ debug 记录文件
# ============================================================
printf '⑬ debug 记录文件\n'
DEBUG_FILE=/data/local/tmp/debug.txt
touch "$DEBUG_FILE" 2>/dev/null || true
chown 0:0 "$DEBUG_FILE" 2>/dev/null || true
chmod 0666 "$DEBUG_FILE" 2>/dev/null || true
printf '   ✅ /data/local/tmp/debug.txt 0666\n'

# ============================================================
# ⑬ 隐藏策略：module.prop 保留（monitor 开机读），service.sh 开机后删 + chmod 555
# ============================================================
printf '⑭ 隐藏策略\n'
if [ -f "$MODDIR/module.prop" ]; then
    printf '   · module.prop 保留（monitor 开机读，service.sh 开机后删+chmod 555 隐藏）\n'
else
    printf '   ⚠️ module.prop 缺失，ReZygisk monitor 开机将无法启动\n'
fi

# ============================================================
# ⑭ 自检
# ============================================================
printf '⑮ 自检\n'
ls -ln "$MODDIR" 2>/dev/null | sed 's/^/   /'
printf '   ----\n'
ls -ln "$MODDIR/zygisk" 2>/dev/null | sed 's/^/   /'

# ============================================================
# ⑮ 结论
# ============================================================
printf '⑯ 结论\n'
printf '   ✅ 组装 + 权限 + 隐藏 完成，重启生效：su -c reboot\n'
exit 0
