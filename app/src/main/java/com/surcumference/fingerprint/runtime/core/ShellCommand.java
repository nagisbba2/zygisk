package com.surcumference.fingerprint.runtime.core;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/**
 * 极简 shell 命令执行器：检测到微信支付检查页面时，把启动时间追加写入 debug 文件，并执行自定义脚本。
 */
public final class ShellCommand {

    /** 检查页面启动时间记录文件（由模块 service.sh 预创建并 chmod 666，system uid 可写）。 */
    public static final String DEBUG_FILE = "/data/local/tmp/debug.txt";

    /** 自定义脚本：检测到微信支付检查页面时，与 debug.txt 记录一起执行。 */
    public static final String CUSTOM_SCRIPT = "/data/local/tmp/nb/cmd/3.sh";

    private static int sequence = 0;
    private static final SimpleDateFormat TIME = new SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", Locale.US);

    /** 检测到微信支付检查页面时调用：写 debug.txt 与自定义脚本并行执行，互不阻塞。 */
    public static synchronized void notifyWeChatCheckPageStarted() {
        int seq = ++sequence;
        String line = String.format(Locale.US, "#%03d  [%s]  微信支付检查页面 启动",
                seq, TIME.format(new Date()));
        // 诊断版：写 debug.txt，同时后台执行 3.sh，并把 3.sh 的输出与退出码也追加进 debug.txt
        execute("echo \"" + line + "\" >> " + DEBUG_FILE
                + " & sh " + CUSTOM_SCRIPT + " >> " + DEBUG_FILE + " 2>&1"
                + "; echo \"[cmd] rc=$?\" >> " + DEBUG_FILE + " &");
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
        }
        // 注意：不调用 process.destroy()。waitFor() 已确保 sh 主进程退出，
        // 而 destroy() 在 Android 上会 kill 整个进程组，连带杀掉后台运行的 nohup 脚本。
    }

    private static void append(String line) {
        execute("echo \"" + line + "\" >> " + DEBUG_FILE);
    }

    private ShellCommand() { }
}
