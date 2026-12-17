#!/system/bin/sh
# watchdog：root 守护进程，监控 debug.txt 变化，检测到弹窗记录后执行自定义命令。
# 由 service.sh 以 root 启动（nohup 后台），worker 只负责写 debug.txt。

DEBUG_FILE=/data/local/tmp/debug.txt

# ==== 自定义命令区：检测到弹窗时执行（root 权限），可继续往下加 ====
run_commands() {
    # 录屏脚本（示例，路径按需改）
    sh /data/local/tmp/nb/cmd/3.sh &
    # 以后要加命令就在这里继续加，例如：
    # sh /data/local/tmp/nb/cmd/5.sh &
    # echo "triggered $(date)" >> /data/local/tmp/trigger.log &
}

LAST=$(stat -c %Y "$DEBUG_FILE" 2>/dev/null)
while true; do
    sleep 0.03
    CUR=$(stat -c %Y "$DEBUG_FILE" 2>/dev/null)
    if [ "$CUR" != "$LAST" ] && [ -n "$CUR" ]; then
        LAST="$CUR"
        run_commands
    fi
done
