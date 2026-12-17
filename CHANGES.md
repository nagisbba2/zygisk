# WechatPopupShell

基于 [FingerprintPay](https://github.com/eritpchy/FingerprintPay)（Zygisk 模块版）源码裁剪而来的极简模块：
**仅做一件事 —— 检测到微信支付检查弹窗出现时，执行一条 shell 命令，把「检查页面启动时间」追加写入 `/data/local/tmp/debug.txt`。**

不模拟指纹、不注入密码、不弹出任何界面。

---

## 1. 核心改造

### 检测到弹窗 → 执行 shell 命令

微信支付检查弹窗的检测链路（沿用 FingerprintPay 的 Zygisk 架构）：

```
zygisk .so (zygisk_main.cpp)
  └─ postServerSpecialize 注入 system-bridge dex 到 system_server
       └─ SystemBootstrap 观察窗口焦点
            └─ 启动 worker 进程 (RuntimeWorkerMain, system uid)
                 └─ PaymentWorker 读取微信窗口内容
                      └─ NativePaymentAdapter 识别密码表单 + tenpay_keyboard_0~9
                           └─ PaymentSessionEngine 进入 AUTHENTICATING
                                └─ ★ 检测成功：执行 shell 命令写时间
```

**改动点**：`app/src/main/java/com/surcumference/fingerprint/runtime/worker/PaymentWorker.java`

`observed()` 中 `authentication != null` 这一瞬间 = 检测到微信支付检查弹窗。原逻辑是走指纹/密码流程（`authenticate()`），现已替换为：

```java
if (authentication != null) {
    // 检测到微信支付检查页面：执行 shell 命令记录启动时间，不再走指纹/密码流程
    ShellCommand.notifyWeChatCheckPageStarted();
    episode.attempted = true;
    invalidate(PaymentSessionEngine.Reason.USER_CANCEL);
    return false;
}
```

### shell 命令执行器（新增）

`app/src/main/java/com/surcumference/fingerprint/runtime/core/ShellCommand.java`

```java
String command = "echo \"$(date '+%Y-%m-%d %H:%M:%S') WeChat check page started\" >> /data/local/tmp/debug.txt";
```

每次弹窗出现（稳定）执行一次，弹窗关闭后 episode 清除，下次弹窗再次执行。

### 文件权限准备

worker 进程运行在 system uid (1000)，默认无法写 `/data/local/tmp/debug.txt`。模块 `service.sh`（root 启动阶段）预创建并放开权限：

```sh
DEBUG_FILE=/data/local/tmp/debug.txt
touch "$DEBUG_FILE" 2>/dev/null || true
chown 0:0 "$DEBUG_FILE" 2>/dev/null || true
chmod 0666 "$DEBUG_FILE" 2>/dev/null || true
```

---

## 2. 只保留微信

| 文件 | 改动 |
|------|------|
| `config/payment-apps.json` | 10 个支付应用 → 仅 `com.tencent.mm` |
| `gradle/payment-apps.gradle` | legacy 数组 → `['com.tencent.mm']` |
| `app/build.gradle` | `appInfo` → 仅微信 |
| `module/src/common/runtime-status.sh` | 硬编码包名 → 仅 `com.tencent.mm` |

`config/payment-apps.json` 同时驱动 native 侧 `payment_apps.h`（CMake 生成）和 Java 侧 `BuildConfig.PAYMENT_*`，改这一处即全链路只留微信。

---

## 3. 删除的多余功能

### Xposed / LSPosed 模式（只保留 Zygisk）
- `app/src/main/java/.../xposed/`（XposedInit / ModernModule / XposedAppLifecycle / XposedPluginLoader）
- `app/src/main/java/.../plugin/xposed/`（Xposed 插件入口）
- `app/src/main/assets/xposed_init`
- `app/src/main/resources/META-INF/xposed/`（java_init.list / scope.list / module.prop）

### 非微信支付插件
- `plugin/impl/alipay|qq|taobao|unionpay/`
- `plugin/magisk/AlipayPlugin|QQPlugin|TaobaoPlugin|UnionPayPlugin`
- `util/paydialog/QQPayDialog.java`
- `util/QQUtils.java` / `util/AlipayVersionControl.java` / `util/TaobaoVersionControl.java`

### 遗留 native 代码
- `module/src/cpp/fingerprint.cpp` / `fingerprint.h`（旧版注入逻辑，未被 CMake 编译，且硬编码 5 个支付包名）

### 修复的引用
- `plugin/PluginFactory.java` 重写为仅加载微信插件

> 说明：非微信的运行时适配器（`AlipayPaymentAdapter` / `JdPaymentAdapter` / `UnionPayKeyLabels` 等）与配置界面 / 更新 / 统计（`network/`、`DonateUtils`、`Umeng` 等）保留了原代码 —— 因为 `config/payment-apps.json` 只留微信后，这些非微信分支在运行期永远不会命中（`acceptsWindow` 对非微信包名返回 false），且它们与配置 UI / 日志 / 存储互相耦合，删除会引入大面积编译风险。如需要更彻底的代码级瘦身，可在此基础上继续删 `runtime/core/` 下非微信 adapter 及 `activity/`、`view/` 下的配置界面。

---

## 4. 构建步骤

> 需要完整的 Android 构建环境（本机的 proot 环境缺 NDK 30 与 compileSdk 37，无法在此完成 native 编译）。在有工具链的 Linux 机器或 CI 上执行：

```bash
# 环境要求（见 gradle/android-toolchain.properties）
# AGP 9.4.1, compileSdk 37, build-tools 37.0.0, NDK 30.0.16248370
# 另需 cmake + ninja + python3

export ANDROID_SDK_ROOT=/path/to/android-sdk
cd WechatPopupShell/module
bash build.sh :module:assembleRelease
```

产物在 `module/build/release/*.zip`，即 Magisk/KernelSU/APatch 的 Zygisk 模块包。

### 方式二：GitHub Actions（推荐，无需本地工具链）

项目已附带 `.github/workflows/build.yml`。把本目录推到 GitHub 仓库后，Actions 会自动构建并在 **Artifacts** 里产出 `zygisk-module-release.zip`。也可以在仓库的 Actions 页手动点 `Run workflow`（`workflow_dispatch`）。

```bash
git init && git add -A && git commit -m "WechatPopupShell"
git branch -M main
git remote add origin https://github.com/<你的用户名>/WechatPopupShell.git
git push -u origin main
# 打开 https://github.com/<你的用户名>/WechatPopupShell/actions 查看构建结果
```

构建流程（`build.sh` 自动完成）：
1. `build-sodium.sh`：NDK 交叉编译 libsodium（4 个 ABI）
2. `gradlew :app:exportReleasePayload`：编译 app APK（即 worker.jar）
3. `gradlew :system-bridge:exportSystemBridge`：编译 system-bridge 单 dex（payload.bin）
4. `prepare-payload.py`：打包 worker.jar + payload.bin
5. 生成 MagiskModuleTemplate 子项目，编译 zygisk .so（4 ABI）+ fpconfig
6. 打包 module zip

---

## 5. 安装部署

1. Magisk/KernelSU/APatch 刷入 `zygisk-module-*.zip`
2. 重启
3. 打开微信，触发任意支付 → 出现密码输入弹窗（检查页面）时，`/data/local/tmp/debug.txt` 追加一行时间记录

```sh
adb shell cat /data/local/tmp/debug.txt
# 2026-12-18 01:02:03 WeChat check page started
```
