[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)]
    [ValidateSet('Restart', 'ResetApps')]
    [string]$Action
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Set-Xzitpocket-HarmonyEnv.ps1')
$androidSdk = Join-Path $sdkRoot 'android-sdk'
$adb = Join-Path $androidSdk 'platform-tools/adb.exe'
$androidEmulator = Join-Path $androidSdk 'emulator/emulator.exe'
$hdc = Join-Path $env:DEVECO_SDK_HOME 'default/openharmony/toolchains/hdc.exe'
$harmonyEmulator = Join-Path $env:DEVECO_CLI_HOME 'tools/emulator/Emulator.exe'
$instanceRoot = Join-Path $sdkRoot 'harmony-emulators'
$imageRoot = Join-Path $sdkRoot 'harmony-images'
$startScript = Join-Path $PSScriptRoot 'Start-Xzitpocket-Emulators.ps1'
$package = 'live.xuda.xzitpocket'
$failed = $false

function Invoke-EmulatorCli([string]$Executable, [string[]]$Arguments) {
    $ErrorActionPreference = 'Continue'
    $output = @(& $Executable @Arguments 2>&1 | ForEach-Object { "$($_)".Trim() })
    if ($LASTEXITCODE -ne 0) {
        throw "$([IO.Path]::GetFileName($Executable)) $($Arguments -join ' ') failed. $($output -join ' ')"
    }
    $output
}

function Get-AndroidEmulators {
    Invoke-EmulatorCli $adb @('devices') | ForEach-Object {
        if ($_ -match '^(emulator-(\d+))\s+(\S+)') {
            [pscustomobject]@{ Serial = $Matches[1]; Port = [int]$Matches[2]; State = $Matches[3] }
        }
    }
}

function Get-AvdName([string]$Serial) {
    $name = Invoke-EmulatorCli $adb @('-s', $Serial, 'emu', 'avd', 'name') |
        Where-Object { $_ -and $_ -ne 'OK' } | Select-Object -First 1
    if ($name -notmatch '^[\w.-]+$') {
        throw "Could not identify the AVD at $Serial."
    }
    $name
}

function Get-HarmonyEmulators([string]$Root, [string]$Images) {
    $arguments = @('-list', '-details')
    if ($Root) { $arguments += @('-instancePath', $Root, '-imageRoot', $Images) }
    $output = (Invoke-EmulatorCli $harmonyEmulator $arguments) -join "`n"
    if ($output -and $output -ne '[Empty]') {
        $output | ConvertFrom-Json | Where-Object { "$($_.isRunning)" -eq 'true' }
    }
}

function Get-RunningHarmonyEmulators {
    @(Get-HarmonyEmulators) + @(Get-HarmonyEmulators $instanceRoot $imageRoot) |
        Sort-Object -Property instancePath -Unique
}

function Wait-EmulatorCondition([string]$TimeoutMessage, [scriptblock]$Condition, [int]$TimeoutSeconds = 45) {
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    while (!(& $Condition)) {
        if ([DateTime]::UtcNow -ge $deadline) { throw $TimeoutMessage }
        Start-Sleep -Milliseconds 500
    }
}

function Test-LocalListener([int]$Port) {
    [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port -contains $Port
}

function Get-HarmonyPort($Instance) {
    if ($Instance.'hw.hdc.port' -match '^\d{5}$') { [int]$Instance.'hw.hdc.port' } else { 5555 }
}

function Connect-HarmonyEmulator([int]$Port) {
    $target = "127.0.0.1:$Port"
    if ((Invoke-EmulatorCli $hdc @('list', 'targets')) -contains $target) { return }

    Wait-EmulatorCondition "HarmonyOS emulator $target did not accept HDC within 90 seconds." {
        if (!(Test-LocalListener $Port)) { return $false }
        if ((Invoke-EmulatorCli $hdc @('list', 'targets')) -contains $target) { return $true }
        try {
            $connect = Invoke-EmulatorCli $hdc @('tconn', $target)
            ($connect -join ' ') -match 'Connect OK|already connected'
        } catch {
            $false
        }
    } -TimeoutSeconds 90
    Write-Output "HarmonyOS emulator $target is connected."
}

function Write-OperationFailure($Failure) {
    $script:failed = $true
    Write-Warning $Failure.Exception.Message
}

function Test-AndroidAppInstalled([string]$Serial) {
    $installed = Invoke-EmulatorCli $adb @('-s', $Serial, 'shell', 'pm', 'list', 'packages', '--user', 'current', $package)
    $installed -contains "package:$package"
}

function Get-HarmonyPackages([string]$Target) {
    $arguments = @('-t', $Target, 'shell', 'bm', 'dump', '-a')
    Wait-EmulatorCondition "HarmonyOS bundle manager did not become ready on $Target." {
        [bool]((Invoke-EmulatorCli $hdc $arguments) -match '^ID:\s*\d+:$')
    }
    Invoke-EmulatorCli $hdc $arguments
}

function Start-AndroidApp([string]$Serial) {
    $launch = Invoke-EmulatorCli $adb @('-s', $Serial, 'shell', 'am', 'start', '-W', '--user', 'current', '-n', "$package/com.haooz.chedule.ui.activities.MainActivity")
    if ($launch -notcontains 'Status: ok') { throw "Android app launch failed on $Serial. $launch" }
}

function Start-HarmonyApp([string]$Target) {
    $arguments = @('-t', $Target, 'shell', 'aa', 'start', '-a', 'EntryAbility', '-b', $package, '-m', 'entry')
    $launch = (Invoke-EmulatorCli $hdc $arguments) -join ' '
    if ($launch -match '\b10106102\b') {
        # The emulator can report boot completion before its startup lock screen closes.
        Write-Output "Waiting for the HarmonyOS startup lock screen on $Target."
        Wait-EmulatorCondition "HarmonyOS emulator $Target is still locked. Unlock its screen to open $package." {
            $state = Invoke-EmulatorCli $hdc @('-t', $Target, 'shell', 'hidumper', '-s', 'ScreenlockService', '-a', '-all')
            [bool]($state -match '^\*\s+screenLocked\s+false\b')
        } -TimeoutSeconds 30
        $launch = (Invoke-EmulatorCli $hdc $arguments) -join ' '
    }
    if ($launch -notmatch 'start ability successfully') { throw "HarmonyOS app launch failed on $Target. $launch" }
}

function Open-AndroidAppAfterBoot([string]$Serial) {
    Wait-EmulatorCondition "Android emulator $Serial did not finish booting." {
        $online = Get-AndroidEmulators | Where-Object { $_.Serial -eq $Serial -and $_.State -eq 'device' }
        if (!$online) { return $false }
        (Invoke-EmulatorCli $adb @('-s', $Serial, 'shell', 'getprop', 'sys.boot_completed')) -contains '1'
    } -TimeoutSeconds 120
    if (Test-AndroidAppInstalled $Serial) {
        Start-AndroidApp $Serial
        Write-Output "Opened $package on $Serial."
    } else {
        Write-Output "$package is not installed on $Serial."
    }
}

function Open-HarmonyAppAfterBoot([int]$Port) {
    Connect-HarmonyEmulator $Port
    $target = "127.0.0.1:$Port"
    Wait-EmulatorCondition "HarmonyOS emulator $target did not finish booting." {
        (Invoke-EmulatorCli $hdc @('-t', $target, 'shell', 'param', 'get', 'bootevent.boot.completed')) -contains 'true'
    } -TimeoutSeconds 120
    if ((Get-HarmonyPackages $target) -contains $package) {
        Start-HarmonyApp $target
        Write-Output "Opened $package on $target."
    } else {
        Write-Output "$package is not installed on $target."
    }
}

if ($Action -eq 'Restart') {
    $android = @(Get-AndroidEmulators)
    $harmony = @(Get-RunningHarmonyEmulators)
    $androidToStart = @()
    $harmonyToStart = @()
    $androidToOpen = @()
    $harmonyToOpen = @()

    foreach ($device in $android) {
        try {
            $name = Get-AvdName $device.Serial
            if ($PSCmdlet.ShouldProcess("$name ($($device.Serial))", 'Restart Android emulator')) {
                Invoke-EmulatorCli $adb @('-s', $device.Serial, 'emu', 'kill') | Out-Null
                $androidToStart += [pscustomobject]@{ Name = $name; Serial = $device.Serial; Port = $device.Port }
            }
        } catch { Write-OperationFailure $_ }
    }

    foreach ($instance in $harmony) {
        try {
            if ($PSCmdlet.ShouldProcess($instance.name, 'Restart HarmonyOS emulator')) {
                Invoke-EmulatorCli $harmonyEmulator @('-stop', $instance.name) | Out-Null
                $harmonyToStart += $instance
            }
        } catch { Write-OperationFailure $_ }
    }

    foreach ($device in $androidToStart) {
        try {
            Wait-EmulatorCondition "Android AVD $($device.Name) did not stop within 45 seconds." {
                (Get-AndroidEmulators).Serial -notcontains $device.Serial -and !(Test-LocalListener $device.Port)
            }
            Start-Process -FilePath $androidEmulator -ArgumentList @('-avd', $device.Name, '-port', "$($device.Port)", '-gpu', 'host', '-no-boot-anim')
            Write-Output "Starting Android AVD $($device.Name) on port $($device.Port)."
            $androidToOpen += $device.Serial
        } catch { Write-OperationFailure $_ }
    }

    foreach ($instance in $harmonyToStart) {
        try {
            $root = Split-Path -Parent $instance.instancePath
            Wait-EmulatorCondition "HarmonyOS emulator $($instance.name) did not stop within 45 seconds." {
                (Get-HarmonyEmulators $root $instance.imageRoot).instancePath -notcontains $instance.instancePath
            }
            $port = Get-HarmonyPort $instance
            $arguments = @('-start', ('"{0}"' -f $instance.name), '-instancePath', ('"{0}"' -f $root),
                '-imageRoot', ('"{0}"' -f $instance.imageRoot), '-bootMode', 'coldboot')
            if ($port -ne 5555) { $arguments += @('-hdcPort', "$port") }
            Start-Process -FilePath $harmonyEmulator -ArgumentList $arguments -WorkingDirectory (Split-Path -Parent $harmonyEmulator)
            Write-Output "Starting HarmonyOS emulator $($instance.name)."
            $harmonyToOpen += $port
        } catch { Write-OperationFailure $_ }
    }

    if (!$android -and $PSCmdlet.ShouldProcess('xzitpocket-v3-review', 'Start default Android emulator')) {
        try {
            & $startScript -Platform Android
            $androidToOpen += 'emulator-5556'
        } catch { Write-OperationFailure $_ }
    }
    if (!$harmony -and $PSCmdlet.ShouldProcess('XZITPocket_Review', 'Start default HarmonyOS emulator')) {
        try {
            & $startScript -Platform HarmonyOS -HarmonyColdBoot
            $harmonyToOpen += 5555
        } catch { Write-OperationFailure $_ }
    }

    foreach ($port in $harmonyToOpen) {
        try { Open-HarmonyAppAfterBoot $port } catch { Write-OperationFailure $_ }
    }
    foreach ($serial in $androidToOpen) {
        try { Open-AndroidAppAfterBoot $serial } catch { Write-OperationFailure $_ }
    }
} else {
    $android = @(Get-AndroidEmulators | Where-Object State -eq 'device')
    if (!$android) { Write-Output 'No online Android emulators.' }
    foreach ($device in $android) {
        $serial = $device.Serial
        try {
            $name = Get-AvdName $serial
            if (!(Test-AndroidAppInstalled $serial)) {
                Write-Output "Skipping $name because $package is not installed."
                continue
            }
            if ($PSCmdlet.ShouldProcess("$name ($serial)", "Clear $package data and launch the app")) {
                $clear = Invoke-EmulatorCli $adb @('-s', $serial, 'shell', 'pm', 'clear', '--user', 'current', $package)
                if ($clear -notcontains 'Success') { throw "Android data clear failed on $name. $clear" }
                Start-AndroidApp $serial
                Write-Output "Cleared and restarted $package on $name."
            }
        } catch { Write-OperationFailure $_ }
    }

    $harmony = @(Get-RunningHarmonyEmulators)
    $ports = $harmony | ForEach-Object { Get-HarmonyPort $_ } | Sort-Object -Unique
    foreach ($port in $ports) {
        try { Connect-HarmonyEmulator $port } catch { Write-OperationFailure $_ }
    }

    $onlineHarmony = 0
    foreach ($target in (Invoke-EmulatorCli $hdc @('list', 'targets') | Where-Object { $_ -and $_ -ne '[Empty]' })) {
        try {
            $version = (Invoke-EmulatorCli $hdc @('-t', $target, 'shell', 'param', 'get', 'const.product.software.version')) -join ' '
            if ($version -notmatch '^emulator\s') { continue }
            $onlineHarmony++
            $installed = Get-HarmonyPackages $target
            if ($installed -notcontains $package) {
                Write-Output "Skipping $target because $package is not installed."
                continue
            }
            if ($PSCmdlet.ShouldProcess("HarmonyOS emulator $target", "Clear $package data and launch the app")) {
                Invoke-EmulatorCli $hdc @('-t', $target, 'shell', 'aa', 'force-stop', $package) | Out-Null
                $clear = Invoke-EmulatorCli $hdc @('-t', $target, 'shell', 'bm', 'clean', '-n', $package, '-d')
                if (($clear -join ' ') -notmatch 'clean bundle data files successfully') { throw "HarmonyOS data clear failed on $target. $clear" }
                Start-HarmonyApp $target
                Write-Output "Cleared and restarted $package on $target."
            }
        } catch { Write-OperationFailure $_ }
    }
    if (!$onlineHarmony) { Write-Output 'No online HarmonyOS emulators.' }
}

if ($failed) { exit 1 }
