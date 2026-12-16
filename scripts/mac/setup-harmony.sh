#!/bin/bash
# 只在首次部署本机镜像时运行，许可由使用者在交互提示中确认。
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
source "$here/env.sh"
emu="$DEVECO_CLI_HOME/tools/emulator/Emulator"
if [[ ! -x "$emu" ]]; then
    echo "请先安装 DevEco Studio，未找到 $emu" >&2
    exit 1
fi
cd "$(dirname "$emu")"
device=XzitPocket_Harmony
version='HarmonyOS 7.0.0(26.0.0)'
if "$emu" -list | grep -Fq "$device"; then
    echo "已存在 ${device}，保留设备及其数据"
    exit 0
fi
if ! "$emu" -imageList -deviceType phone -downloaded true | grep -Fq "$version"; then
    echo "准备下载 $version 手机系统镜像"
    "$emu" -install -deviceType phone -osVersion "$version"
fi
echo "创建 $device"
"$emu" -create "$device" -deviceType phone -osVersion "$version" \
    -screen "720 1560 320 6.5" -storage 6 -memory 3 -hotBoot true
"$emu" -list -details
