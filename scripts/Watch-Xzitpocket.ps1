param(
    [ValidateSet('Android', 'HarmonyOS', 'Both')]
    [string]$Platform = 'Both',
    [string]$HarmonyTarget = '127.0.0.1:5555',
    [switch]$Once
)

$ErrorActionPreference = 'Stop'
$sdkRoot = if ($env:XZITPOCKET_SDK_ROOT) { $env:XZITPOCKET_SDK_ROOT } else { 'D:\sdk' }
$projectPath = Split-Path -Parent $PSScriptRoot
$avdName = 'xzitpocket-v3-review'
$packageName = 'live.xuda.xzitpocket'
$env:JAVA_HOME = Join-Path $sdkRoot 'jdk-25'
$env:ANDROID_HOME = Join-Path $sdkRoot 'android-sdk'
$env:CARGO_HOME = Join-Path $sdkRoot 'rust/cargo'
$env:RUSTUP_HOME = Join-Path $sdkRoot 'rust/rustup'
$env:Path = "$env:JAVA_HOME/bin;$env:CARGO_HOME/bin;$env:Path"
$adb = Join-Path $env:ANDROID_HOME 'platform-tools/adb.exe'

function Update-EmulatorApp {
    $serial = & $adb devices | ForEach-Object {
        if ($_ -match '^(emulator-\d+)\s+device\s*$') {
            $candidate = $Matches[1]
            if ((& $adb -s $candidate emu avd name 2>$null) -contains $avdName) {
                $candidate
            }
        }
    } | Select-Object -First 1
    if (!$serial) { throw "Android emulator $avdName is offline." }

    & (Join-Path $projectPath 'gradlew.bat') ':androidApp:assembleDebug' '-PxzitpocketAndroidEmulator=true' '--console=plain'
    if ($LASTEXITCODE -ne 0) { throw 'The Android debug build failed.' }

    $apk = Join-Path $projectPath 'androidApp/build/outputs/apk/debug/androidApp-debug.apk'
    & $adb -s $serial install -r $apk
    if ($LASTEXITCODE -ne 0) { throw "APK installation failed on $avdName." }
    & $adb -s $serial shell am start -W -n "$packageName/com.haooz.chedule.ui.activities.MainActivity"
    if ($LASTEXITCODE -ne 0) { throw "The application could not be started on $avdName." }
}

function Update-DevelopmentDevices([bool]$androidChanged, [bool]$harmonyChanged) {
    if ($androidChanged -and $Platform -ne 'HarmonyOS') {
        try { Update-EmulatorApp } catch { Write-Warning $_.Exception.Message }
    }
    if ($harmonyChanged -and $Platform -ne 'Android') {
        $shell = (Get-Process -Id $PID).Path
        & $shell -NoProfile -File (Join-Path $PSScriptRoot 'Build-Xzitpocket-Harmony.ps1') -Target $HarmonyTarget
        if ($LASTEXITCODE -ne 0) { Write-Warning 'The HarmonyOS update did not complete.' }
    }
}

$watchers = @()
$eventIds = @()
Push-Location -LiteralPath $projectPath
try {
    if ($Once) {
        Update-DevelopmentDevices $true $true
        return
    }

    $sharedDirectories = @(
        'core/src',
        'ui-shared/src',
        'third_party/nexioui/src',
        'third_party/softglass/src',
        'native/nexio-native/src'
    )
    $androidDirectories = @('androidApp/src')
    $harmonyDirectories = @(
        'harmonyApp/AppScope',
        'harmonyApp/entry/src/main/ets',
        'harmonyApp/entry/src/main/cpp',
        'harmonyApp/entry/src/main/resources',
        'ohos/ohosApp/src'
    )
    foreach ($directory in ($sharedDirectories + $androidDirectories + $harmonyDirectories)) {
        $watcher = [IO.FileSystemWatcher]::new((Join-Path $projectPath $directory))
        $watchers += $watcher
        $watcher.IncludeSubdirectories = $true
        foreach ($eventName in 'Changed', 'Created', 'Deleted', 'Renamed', 'Error') {
            $identifier = "XZITPocket.$directory.$eventName"
            Register-ObjectEvent -InputObject $watcher -EventName $eventName -SourceIdentifier $identifier
            $eventIds += $identifier
        }
        $watcher.EnableRaisingEvents = $true
    }

    Write-Output "Watching $Platform sources for 掌上徐工. Ctrl+C to stop."
    $lastChange = $null
    $androidChanged = $false
    $harmonyChanged = $false
    while ($true) {
        $changes = @(Get-Event | Where-Object { $_.SourceIdentifier -in $eventIds })
        if ($changes.Count -gt 0) {
            foreach ($change in $changes) {
                if ($change.SourceEventArgs.FullPath -match '[\\/]rawfile[\\/]composeResources(?:[\\/]|$)') {
                    continue
                }
                $androidChanged = $androidChanged -or $change.SourceIdentifier -notmatch '^XZITPocket\.(harmonyApp|ohos)/'
                $harmonyChanged = $harmonyChanged -or $change.SourceIdentifier -notmatch '^XZITPocket\.androidApp/'
            }
            $changes | Remove-Event
            if ($androidChanged -or $harmonyChanged) { $lastChange = Get-Date }
        }
        if ($lastChange -and ((Get-Date) - $lastChange).TotalSeconds -ge 1) {
            $lastChange = $null
            Update-DevelopmentDevices $androidChanged $harmonyChanged
            $androidChanged = $false
            $harmonyChanged = $false
        }
        Start-Sleep -Milliseconds 500
    }
} finally {
    foreach ($watcher in $watchers) { $watcher.Dispose() }
    foreach ($identifier in $eventIds) {
        Unregister-Event -SourceIdentifier $identifier
        Remove-Event -SourceIdentifier $identifier -ErrorAction SilentlyContinue
    }
    Pop-Location
}
