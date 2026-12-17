package com.surcumference.fingerprint.runtime.core;

/**
 * 极简 shell 命令执行器：检测到微信支付检查页面时，把启动时间追加写入 debug 文件。
 */
public final class ShellCommand {

    /** 检查页面启动时间记录文件（由模块 service.sh 预创建并 chmod 666，system uid 可写）。 */
    public static final String DEBUG_FILE = "/data/local/tmp/debug.txt";

    /** 检测到微信支付检查页面时调用：追加一行启动时间。 */
    public static void notifyWeChatCheckPageStarted() {
        // shell 命令：把「检查页面启动时间」写入 debug.txt
        String command = "echo \"$(date '+%Y-%m-%d %H:%M:%S') WeChat check page started\" >> " + DEBUG_FILE;
        execute(command);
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

    private ShellCommand() { }
}
