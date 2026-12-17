package com.surcumference.fingerprint.plugin;

import android.content.Context;

import com.surcumference.fingerprint.Constant;
import com.surcumference.fingerprint.plugin.impl.wechat.WeChatBasePlugin;
import com.surcumference.fingerprint.plugin.inf.IAppPlugin;
import com.surcumference.fingerprint.util.ApplicationUtils;

public class PluginFactory {
    public static void register(android.app.Application application, IAppPlugin plugin) {
        application.registerActivityLifecycleCallbacks(plugin);
        android.app.Activity current = ApplicationUtils.getCurrentActivity();
        if (current != null) plugin.onActivityResumed(current);
        android.util.Log.i("WechatPopupShell", "Host callbacks registered: " + application.getPackageName()
                + " user " + android.os.Process.myUid() / 100000);
    }

    public static IAppPlugin loadPlugin(Context context, String packageName) {
        switch (packageName) {
            case Constant.PACKAGE_NAME_WECHAT:
                return new WeChatBasePlugin();
        }
        throw new RuntimeException("Unsupported package: " + packageName);
    }
}
