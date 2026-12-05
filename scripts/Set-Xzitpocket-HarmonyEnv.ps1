$sdkRoot = if ($env:XZITPOCKET_SDK_ROOT) { $env:XZITPOCKET_SDK_ROOT } else { 'D:\sdk' }
$env:DEVECO_CLI_HOME = Join-Path $sdkRoot 'deveco-cli'
$env:JAVA_HOME = Join-Path $sdkRoot 'jdk-21'
$env:NEXIO_JAVA_HOME = $env:JAVA_HOME
$env:DEVECO_SDK_HOME = Join-Path $env:DEVECO_CLI_HOME 'sdk'
$env:OHOS_NDK_HOME = Join-Path $env:DEVECO_SDK_HOME 'default/openharmony/native'
$env:NODE_HOME = Join-Path $env:DEVECO_CLI_HOME 'tools/node'
$env:CARGO_HOME = Join-Path $sdkRoot 'rust/cargo'
$env:RUSTUP_HOME = Join-Path $sdkRoot 'rust/rustup'
$env:XZITPOCKET_OHOS_DB_SOURCES = Join-Path $sdkRoot 'harmony-kmp-sources'
$cliPaths = @(
    "$env:JAVA_HOME/bin",
    "$env:CARGO_HOME/bin",
    $env:NODE_HOME,
    "$env:DEVECO_CLI_HOME/tools/hvigor/bin",
    "$env:DEVECO_CLI_HOME/tools/ohpm/bin",
    "$env:DEVECO_SDK_HOME/default/openharmony/toolchains"
)
$env:Path = ($cliPaths -join ';') + ';' + $env:Path
