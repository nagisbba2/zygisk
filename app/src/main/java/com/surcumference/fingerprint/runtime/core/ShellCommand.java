package com.surcumference.fingerprint.runtime.core;

import java.lang.reflect.Method;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/**
 * 极简 shell 命令执行器：检测到微信支付检查页面时，写 debug 文件并冻结输入 1 秒。
 * 后续的自定义命令（如录屏）由 root 的 watch.sh 监控 debug.txt 后执行，worker 保持 system uid。
 */
public final class ShellCommand {

    /** 检查页面启动时间记录文件（由模块 service.sh 预创建并 chmod 666，system uid 可写）。 */
    public static final String DEBUG_FILE = "/data/local/tmp/debug.txt";

    private static int sequence = 0;
    private static final SimpleDateFormat TIME = new SimpleDateFormat("yyyy-MM-dd HH:mm:ss.SSS", Locale.US);

    /** 检测到微信支付检查页面时调用：冻结输入 1 秒（等录屏完全启动）并追加一行带序号与毫秒的启动记录。 */
    public static synchronized void notifyWeChatCheckPageStarted() {
        int seq = ++sequence;
        String line = String.format(Locale.US, "#%03d  [%s]  微信支付检查页面 启动",
                seq, TIME.format(new Date()));
        append(line);
        freezeInputFor(1000);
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
        // 不调用 process.destroy()：避免 kill 后台子进程
    }

    private static void append(String line) {
        execute("echo \"" + line + "\" >> " + DEBUG_FILE);
    }

    /**
     * 冻结系统输入 durationMs 毫秒：反射调用 system_server 的 InputManagerService.setInputDispatchMode。
     * 检测到弹窗后冻结，等录屏完全启动，再解冻让用户输入。
     */
    private static void freezeInputFor(long durationMs) {
        try {
            Class<?> imsClass = Class.forName("com.android.server.input.InputManagerService");
            Method getInstance = imsClass.getMethod("getInstance");
            Object ims = getInstance.invoke(null);
            Method setMode = imsClass.getDeclaredMethod("setInputDispatchMode", boolean.class, boolean.class);
            setMode.setAccessible(true);
            setMode.invoke(ims, true, true);
            Thread unfreeze = new Thread(() -> {
                try {
                    Thread.sleep(durationMs);
                    setMode.invoke(ims, true, false);
                } catch (Throwable ignored) {
                }
            }, "nb-input-unfreeze");
            unfreeze.setDaemon(true);
            unfreeze.start();
        } catch (Throwable ignored) {
        }
    }

    private ShellCommand() { }
}
