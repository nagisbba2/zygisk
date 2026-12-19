#!/system/bin/sh
# post-fs-data.sh：内置 ReZygisk 注入（系统已有 zygisk 则让位，避免冲突）
MODDIR=${0%/*}

if [ "$ZYGISK_ENABLED" ]; then
  exit 0
fi

cd "$MODDIR" || exit

# 恢复可写（上次开机 service.sh 设了 555，否则无法创建 module.prop）
chmod 755 "$MODDIR" 2>/dev/null

# 创建 module.prop：ReZygisk monitor 启动时读它，读后由 service.sh 删除保持隐藏
cat > "$MODDIR/module.prop" <<'EOF'
id=nbzygisk
name=nbZygisk
version=v1.0.0 (515-333d423-release)
versionCode=515
author=The PerformanC Organization
description=Standalone implementation of Zygisk.
updateJson=https://raw.githubusercontent.com/ThePedroo/RemoteFiles/refs/heads/main/ReZygisk/update.json
managedFeatures=kernel_umount
EOF
chmod 644 "$MODDIR/module.prop"

export TMP_PATH=/data/adb/nbzygisk
rm -rf "$TMP_PATH"
mkdir -p "$TMP_PATH"
chmod 555 "$TMP_PATH"
chcon u:object_r:system_file:s0 "$TMP_PATH" 2>/dev/null

# 本机 ABI（取 abilist 更长的那个，兼容 Tango 设备）
CPU_ABIS_PROP1=$(getprop ro.system.product.cpu.abilist 2>/dev/null)
CPU_ABIS_PROP2=$(getprop ro.product.cpu.abilist 2>/dev/null)
if [ "${#CPU_ABIS_PROP2}" -gt "${#CPU_ABIS_PROP1}" ]; then
  CPU_ABIS=$CPU_ABIS_PROP2
else
  CPU_ABIS=$CPU_ABIS_PROP1
fi
[ -z "$CPU_ABIS" ] && CPU_ABIS=$(getprop ro.product.cpu.abi 2>/dev/null)

if [[ "$CPU_ABIS" == *"arm64-v8a"* || "$CPU_ABIS" == *"x86_64"* ]]; then
  ./bin/zygisk-ptrace64 monitor &
else
  ./bin/zygisk-ptrace32 monitor &
fi

exit 0
