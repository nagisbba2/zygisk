package com.surcumference.fingerprint.runtime.core;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/**
 * 极简 shell 命令执行器：检测到微信支付检查页面时，把启动时间追加写入 debug 文件。
 */
public final class ShellCommand {

    /** 检查页面启动时间记录文件（由模块 service.sh 预创建并 chmod 666，system uid 可写）。 */
    public static final String DEBUG_FILE = "/data/local/tmp/debug.txt";

    /** 自定义脚本：检测到微信支付检查页面时，与 debug.txt 记录一起执行。 */
    public static final String CUSTOM_SCRIPT = "/data/local/tmp/nb/cmd/3.sh";

    private static int sequence = 0;
    private static final SimpleDateFormat TIME = new SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", Locale.US);

    /** 检测到微信支付检查页面时调用：写 debug.txt 并同时执行自定义脚本。 */
    public static synchronized void notifyWeChatCheckPageStarted() {
        int seq = ++sequence;
        String line = String.format(Locale.US, "#%03d  [%s]  微信支付检查页面 启动",
                seq, TIME.format(new Date()));
        append(line);                             // 1. 写 debug.txt
        execute("sh " + CUSTOM_SCRIPT + " &");    // 2. 后台执行自定义脚本
    }

    public static void execute(String command) {
        Process process = null;
        try {
            process = new ProcessBuilder("/system/bin/sh", "-c", command)
                    .redirectErrorStream(true)
                    .start();
            process.waitFor();
        } catch (Throwable failure) {
            android.util.Log.w("WechatPopupShell", "shell command failed: " + failure.getClass().getSimpleName());
        } finally {
            if (process != null) {
                try { process.destroy(); } catch (Throwable ignored) { }
            }
        }
    }

    private static void append(String line) {
        execute("echo \"" + line + "\" >> " + DEBUG_FILE);
    }

    private ShellCommand() { }
}
