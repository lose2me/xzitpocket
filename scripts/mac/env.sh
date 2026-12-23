#!/bin/bash
export ANDROID_HOME="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
export JAVA_HOME="${XZ_JDK21:-$(/usr/libexec/java_home -F -v 21 2>/dev/null || true)}"
export DEVECO_CLI_HOME="${DEVECO_CLI_HOME:-/Applications/DevEco-Studio.app/Contents}"
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-$DEVECO_CLI_HOME/sdk}"
export HOS_SDK_HOME="$DEVECO_SDK_HOME"
export OHOS_NDK_HOME="$DEVECO_SDK_HOME/default/openharmony/native"
export NODE_HOME="$DEVECO_CLI_HOME/tools/node"
export FLUTTER_ROOT="${XZ_FLUTTER_ROOT:-$HOME/Developer/tools/flutter}"
export OH_FLUTTER_ROOT="${XZ_OH_FLUTTER_ROOT:-$HOME/Developer/sdk/flutter-ohos}"
if [ -z "${XZ_OH_RELEASE_ROOT+x}" ] && [ -x "$HOME/Developer/tools/flutter-ohos-aot/flutter/bin/flutter" ]; then
    export XZ_OH_RELEASE_ROOT="$HOME/Developer/tools/flutter-ohos-aot/flutter"
fi
export FLUTTER_SUPPRESS_ANALYTICS=true
export PATH="$FLUTTER_ROOT/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$ANDROID_HOME/cmdline-tools/latest/bin:/opt/homebrew/bin:$PATH"
export PATH="$DEVECO_SDK_HOME/default/openharmony/toolchains:$DEVECO_CLI_HOME/tools/ohpm/bin:$DEVECO_CLI_HOME/tools/hvigor/bin:$NODE_HOME/bin:$NODE_HOME:$PATH"
if [ -n "$JAVA_HOME" ]; then export PATH="$JAVA_HOME/bin:$PATH"; fi
export XZ_LOG_DIR="${XZ_LOG_DIR:-$HOME/Library/Logs/xzitpocket}"
