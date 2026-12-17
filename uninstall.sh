#!/system/bin/sh
# ============================================================
# WechatPopupShell 直放版 · 无残留删除 + 残留检测   uninstall.sh
# 用法:
#   sh uninstall.sh          # 交互确认后删除
#   sh uninstall.sh -y       # 免确认删除
#   sh uninstall.sh -n       # 只预览将删什么
#   sh uninstall.sh -c       # 只做残留检测（重启后验证用）
# 写入点: 模块目录 /data/adb/modules/zygisk-module-xfingerprint-pay-all
#         运行时 /data/misc/fingerprintpay
#         配置 /data/adb/fingerprintpay
#         /data/local/tmp/debug.txt（微信弹窗检测日志）
#         /data/local/tmp/rec*.mp4 / rec.lock（录屏残留）
# ============================================================

MODDIR=/data/adb/modules/zygisk-module-xfingerprint-pay-all
RUNTIME_DIR=/data/misc/fingerprintpay
CONFIG_DIR=/data/adb/fingerprintpay
PAY_LOG=/data/local/tmp/debug.txt
LOCK=/data/local/tmp/rec.lock
PROCS="fpconfig FingerprintPay-runtime"

DRY=0
ASSUME=0
CHECK=0
for a in "$@"; do
    case "$a" in
        -n|--dry-run) DRY=1 ;;
        -y|--yes)     ASSUME=1 ;;
        -c|--check)   CHECK=1 ;;
        -h|--help)
            printf '用法: sh %s [-y 免确认] [-n 预览] [-c 仅残留检测]\n' "$0"
            exit 0 ;;
        *) printf '未知参数: %s\n' "$a"; exit 1 ;;
    esac
done

if [ -t 1 ]; then
    R='\033[0m'; B='\033[1m'; CY='\033[36m'; GR='\033[32m'; YL='\033[33m'; RD='\033[31m'; DM='\033[90m'
else
    R=''; B=''; CY=''; GR=''; YL=''; RD=''; DM=''
fi
hr()   { printf "${DM}────────────────────────────────────────────${R}\n"; }
tt()   { printf "${CY}${B}%s${R}\n" "$1"; }
ok()   { printf "  ${GR}✅${R} %s\n" "$1"; }
bad()  { printf "  ${RD}❌${R} %s\n" "$1"; }
skip() { printf "  ${DM}·${R} %s（不存在，跳过）\n" "$1"; }
warn() { printf "  ${YL}⚠️${R} %s\n" "$1"; }
er()   { printf "  ${RD}❌${R} %s\n" "$1"; }
act()  {
    if [ "$DRY" = "1" ]; then
        printf "  ${YL}将删除${R} %s\n" "$1"
    else
        printf "  ${GR}✅${R} 已删除 %s\n" "$1"
    fi
}

# ============================================================
# 残留检测：删除后、重启后都能跑（sh 本脚本 -c）
# ============================================================
verify() {
    fail=0

    tt "① 文件层"
    if [ -e "$MODDIR" ]; then
        bad "模块目录仍存在: $MODDIR"; fail=$((fail + 1))
    else
        ok "模块目录已移除"
    fi
    for d in "$RUNTIME_DIR" "$CONFIG_DIR"; do
        if [ -e "$d" ]; then
            bad "数据目录仍存在: $d"; fail=$((fail + 1))
        else
            ok "数据目录已移除 ($d)"
        fi
    done
    if [ -e "$PAY_LOG" ]; then
        bad "弹窗检测日志仍存在: $PAY_LOG"; fail=$((fail + 1))
    else
        ok "弹窗检测日志已移除 ($PAY_LOG)"
    fi
    n=$(ls /data/local/tmp/rec*.mp4 2>/dev/null | grep -c .)
    [ -n "$n" ] || n=0
    if [ "$n" -gt 0 ]; then
        bad "录屏残留 $n 个: /data/local/tmp/rec*.mp4"; fail=$((fail + 1))
    else
        ok "无录屏残留 (/data/local/tmp/rec*.mp4)"
    fi
    if [ -e "$LOCK" ]; then
        bad "锁文件仍存在: $LOCK"; fail=$((fail + 1))
    else
        ok "锁文件已移除 ($LOCK)"
    fi

    tt "② 运行态"
    hit=0
    for p in $PROCS; do
        if pidof "$p" >/dev/null 2>&1; then
            bad "进程仍在: $p"; hit=$((hit + 1))
        fi
    done
    if pgrep -f "watch.sh" >/dev/null 2>&1; then
        bad "watch.sh 仍在运行"; hit=$((hit + 1))
    fi
    [ "$hit" -eq 0 ] && ok "无相关进程残留"
    fail=$((fail + hit))

    hr
    if [ "$fail" -eq 0 ]; then
        printf "  结论: ${GR}${B}PASS${R} 无残留\n"
        return 0
    fi
    printf "  结论: ${RD}${B}FAIL${R} 残留 %s 处\n" "$fail"
    return 1
}

# ---------- 仅检测模式 ----------
if [ "$CHECK" = "1" ]; then
    if [ "$(id -u 2>/dev/null)" != "0" ]; then
        er "需要 root：su -c \"sh $0 -c\""
        exit 1
    fi
    tt "WechatPopupShell 残留检测"
    verify
    exit $?
fi

# ============================================================
# 删除流程
# ============================================================
tt "① 环境检查"
if [ "$(id -u 2>/dev/null)" != "0" ]; then
    er "需要 root：su -c \"sh $0\""
    exit 1
fi
ok "root 权限正常"
if [ "$DRY" = "1" ]; then
    warn "预览模式：只打印将删除的内容，不做任何修改"
fi
if [ "$DRY" = "0" ] && [ "$ASSUME" = "0" ]; then
    printf "  ${YL}即将删除 WechatPopupShell 全部文件与运行状态，确认继续？[y/N] ${R}"
    read -r ans </dev/tty 2>/dev/null || ans=""
    case "$ans" in
        y|Y|yes|YES) ;;
        *) printf "  已取消\n"; exit 0 ;;
    esac
fi

tt "② 停止进程"
for p in $PROCS; do
    if pidof "$p" >/dev/null 2>&1; then
        [ "$DRY" = "0" ] && killall "$p" 2>/dev/null
        act "停止进程 $p"
    else
        skip "进程 $p"
    fi
done
if pgrep -f "watch.sh" >/dev/null 2>&1; then
    [ "$DRY" = "0" ] && pkill -f "watch.sh" 2>/dev/null
    act "停止 watch.sh"
else
    skip "watch.sh"
fi

tt "③ 模块目录"
if [ -d "$MODDIR" ]; then
    [ "$DRY" = "0" ] && rm -rf "$MODDIR"
    act "$MODDIR"
else
    skip "$MODDIR"
fi

tt "④ 运行时与配置"
for d in "$RUNTIME_DIR" "$CONFIG_DIR"; do
    if [ -d "$d" ]; then
        [ "$DRY" = "0" ] && rm -rf "$d"
        act "$d"
    else
        skip "$d"
    fi
done

tt "⑤ 检测日志与录屏"
if [ -e "$PAY_LOG" ]; then
    [ "$DRY" = "0" ] && rm -f "$PAY_LOG"
    act "$PAY_LOG"
else
    skip "$PAY_LOG"
fi
n=0
for f in /data/local/tmp/rec*.mp4; do
    [ -e "$f" ] || continue
    [ "$DRY" = "0" ] && rm -f "$f"
    act "$f"
    n=$((n + 1))
done
[ "$n" -eq 0 ] && skip "/data/local/tmp/rec*.mp4"
if [ -e "$LOCK" ]; then
    [ "$DRY" = "0" ] && rm -rf "$LOCK"
    act "$LOCK"
else
    skip "$LOCK"
fi

if [ "$DRY" = "1" ]; then
    tt "⑥ 结果"
    printf "  ${DM}预览结束，去掉 -n 执行真实删除${R}\n"
    hr
    exit 0
fi

tt "⑥ 残留检测"
verify
rc=$?

tt "⑦ 结果"
if [ "$rc" -eq 0 ]; then
    printf "  · 磁盘层已干净\n"
    printf "  ${YL}建议重启：su -c reboot${R}\n"
    printf "  · 重启后复检：su -c \"sh %s -c\"\n" "$0"
else
    printf "  ${YL}仍有残留，见上方 ❌ 项；处理后重跑本脚本即可\n"
fi
hr
exit $rc
