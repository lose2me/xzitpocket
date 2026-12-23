#!/bin/bash
# 仅采集主机资源及模拟器工具的状态，不读取应用数据。
set -eu
here=$(cd "$(dirname "$0")" && pwd)
source "$here/env.sh"
date '+%Y-%m-%d %H:%M:%S'
sysctl vm.swapusage kern.memorystatus_vm_pressure_level
top -l 2 -n 0 -s 1 | grep -E 'CPU usage|PhysMem' | tail -2
echo '构建和模拟器进程（CPU 百分比、RSS MiB、进程名，共享页不可相加）'
ps -axo pcpu,rss,comm | awk '{
  n=$0;sub(/^.*\//,"",n)
  if(n~/^(java|Emulator|qemu-system-.*|xcodebuild|swift-frontend|dart|flutter|Simulator|DeviceHub|SimulatorTrampoline|clang|DevEco-Studio|devecostudio|ninja|konanc)$/)
    printf "%7.1f %7.0f  %s\n",$1,$2/1024,n
}'
if command -v adb >/dev/null; then adb devices | grep -E '^emulator-' || true; fi
if command -v xcrun >/dev/null; then xcrun simctl list devices booted || true; fi
if command -v hdc >/dev/null; then hdc list targets || true; fi
