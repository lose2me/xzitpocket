param(
    [ValidateSet('Android', 'HarmonyOS', 'Both')]
    [string]$Platform = 'Both',
    [switch]$HarmonyColdBoot
)

$ErrorActionPreference = 'Stop'
$sdkRoot = if ($env:XZITPOCKET_SDK_ROOT) { $env:XZITPOCKET_SDK_ROOT } else { 'D:\sdk' }
$env:ANDROID_HOME = Join-Path $sdkRoot 'android-sdk'

if ($Platform -ne 'HarmonyOS') {
    $adb = Join-Path $env:ANDROID_HOME 'platform-tools/adb.exe'
    $androidPort = 5556
    $avdName = 'xzitpocket-v3-review'
    $androidSerial = "emulator-$androidPort"
    $devices = & $adb devices
    if ($devices -match "^$androidSerial\s") {
        if ((& $adb -s $androidSerial emu avd name) -notcontains $avdName) {
            throw "An AVD other than $avdName is using port $androidPort."
        }
        Write-Output "Android AVD $avdName is already running."
    } else {
        $emulator = Join-Path $env:ANDROID_HOME 'emulator/emulator.exe'
        Start-Process -FilePath $emulator -ArgumentList @('-avd', $avdName, '-port', $androidPort, '-gpu', 'host', '-no-boot-anim')
    }
}

if ($Platform -ne 'Android') {
    . (Join-Path $PSScriptRoot 'Set-Xzitpocket-HarmonyEnv.ps1')
    $hdc = Join-Path $env:DEVECO_SDK_HOME 'default/openharmony/toolchains/hdc.exe'
    $harmonyTarget = '127.0.0.1:5555'
    if ((& $hdc list targets) -contains $harmonyTarget) {
        $osVersion = (& $hdc -t $harmonyTarget shell param get const.product.software.version | Out-String).Trim()
        if (!$osVersion.StartsWith('emulator ')) {
            throw "HDC target $harmonyTarget is not a HarmonyOS emulator."
        }
        Write-Output "HarmonyOS emulator $harmonyTarget is already running."
    } else {
        $emulatorDirectory = Join-Path $env:DEVECO_CLI_HOME 'tools/emulator'
        $instanceRoot = Join-Path $sdkRoot 'harmony-emulators'
        $imageRoot = Join-Path $sdkRoot 'harmony-images'
        $launchArgs = @('-start', 'XZITPocket_Review', '-instancePath', ('"{0}"' -f $instanceRoot),
            '-imageRoot', ('"{0}"' -f $imageRoot))
        if ($HarmonyColdBoot) { $launchArgs += @('-bootMode', 'coldboot') }
        Start-Process -FilePath (Join-Path $emulatorDirectory 'Emulator.exe') -ArgumentList $launchArgs `
            -WorkingDirectory $emulatorDirectory `
            -RedirectStandardOutput (Join-Path $instanceRoot 'xzitpocket-cli-start.log') `
            -RedirectStandardError (Join-Path $instanceRoot 'xzitpocket-cli-start.err.log')
    }
}
