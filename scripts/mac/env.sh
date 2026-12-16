#!/bin/bash
# 可由 bash / zsh 的项目终端显式 source。
export CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}" RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}"
export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
export JAVA_HOME="${XZ_JDK25:-$(/usr/libexec/java_home -F -v 25 2>/dev/null || true)}"
export NEXIO_JAVA_HOME="${NEXIO_JAVA_HOME:-$(/usr/libexec/java_home -F -v 21 2>/dev/null || true)}"
export DEVECO_CLI_HOME="${DEVECO_CLI_HOME:-/Applications/DevEco-Studio.app/Contents}"
if [ ! -d "$DEVECO_CLI_HOME" ] && [ -d "$HOME/Developer/sdk/deveco-cli" ]; then
    export DEVECO_CLI_HOME="$HOME/Developer/sdk/deveco-cli"
fi
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-$DEVECO_CLI_HOME/sdk}"
export OHOS_NDK_HOME="${OHOS_NDK_HOME:-$DEVECO_SDK_HOME/default/openharmony/native}"
export NODE_HOME="${NODE_HOME:-$DEVECO_CLI_HOME/tools/node}"
export XZITPOCKET_OHOS_DB_SOURCES="${XZITPOCKET_OHOS_DB_SOURCES:-$HOME/Developer/dependencies/harmony-kmp-sources}"
export PATH="$CARGO_HOME/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$ANDROID_HOME/cmdline-tools/latest/bin:/opt/homebrew/bin:$PATH"
if [ -n "$JAVA_HOME" ]; then export PATH="$JAVA_HOME/bin:$PATH"; fi
export PATH="$DEVECO_SDK_HOME/default/openharmony/toolchains:$DEVECO_CLI_HOME/tools/ohpm/bin:$DEVECO_CLI_HOME/tools/hvigor/bin:$NODE_HOME/bin:$NODE_HOME:$PATH"
if [ -z "${ANDROID_NDK_HOME:-}" ]; then
    ANDROID_NDK_HOME=$(find "$ANDROID_HOME/ndk" -maxdepth 2 -name source.properties 2>/dev/null | sed 's|/source.properties$||' | sort -V | tail -1)
    if [ -n "$ANDROID_NDK_HOME" ]; then export ANDROID_NDK_HOME; else unset ANDROID_NDK_HOME; fi
fi
export CARGO_BUILD_JOBS="${CARGO_BUILD_JOBS:-3}" CMAKE_BUILD_PARALLEL_LEVEL=3
export XZ_LOG_DIR="${XZ_LOG_DIR:-$HOME/Library/Logs/xzitpocket}"
# 只在项目进程生效，包含 Xcode 调用的 Wrapper。
export GRADLE_OPTS="${GRADLE_OPTS:-} -Dorg.gradle.jvmargs=-Xmx2650m\ -XX:ActiveProcessorCount=4\ -Dfile.encoding=UTF-8 -Dorg.gradle.workers.max=2 -Dorg.gradle.parallel=false -Dorg.gradle.caching=true -Dorg.gradle.daemon.idletimeout=180000"
export GRADLE_OPTS="$GRADLE_OPTS -Dorg.gradle.project.kotlin.daemon.jvmargs=-Xmx1536m\ -XX:ActiveProcessorCount=3 -Dorg.gradle.project.kotlin.native.jvmargs=-Xmx3g"
