param(
    [string]$Target,
    [switch]$BuildOnly
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Set-Xzitpocket-HarmonyEnv.ps1')
$projectPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'harmonyApp'
$hvigor = Join-Path $env:DEVECO_CLI_HOME 'tools/hvigor/bin/hvigorw.bat'
$hdc = Join-Path $env:DEVECO_SDK_HOME 'default/openharmony/toolchains/hdc.exe'
$bundleName = 'live.xuda.xzitpocket'

if (!$BuildOnly) {
    if (!$Target) { throw 'Specify the HDC connection key of the HarmonyOS emulator with -Target.' }
    $architecture = (& $hdc -t $Target shell uname -m | Out-String).Trim()
    if ($architecture -ne 'x86_64') { throw "The HarmonyOS x86_64 emulator at $Target is offline." }
}

Push-Location -LiteralPath $projectPath
try {
    & $hvigor --mode module -p module=entry@default -p product=emulator -p buildMode=debug assembleHap --parallel --incremental --daemon
    if ($LASTEXITCODE -ne 0) { throw 'The HarmonyOS debug build failed.' }

    if (!$BuildOnly) {
        $output = Join-Path $projectPath 'entry/build/emulator/outputs/default'
        $hap = Get-ChildItem -LiteralPath $output -File -Filter '*.hap' |
            Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if (!$hap) { throw "No debug HAP was generated in $output." }

        $installation = & $hdc -t $Target install -r $hap.FullName
        $installation | Write-Output
        if ($LASTEXITCODE -ne 0 -or ($installation -join ' ') -notmatch 'install bundle successfully|install success') {
            throw "HAP installation failed on $Target."
        }
        & $hdc -t $Target shell aa force-stop $bundleName
        $launch = & $hdc -t $Target shell aa start -a EntryAbility -b $bundleName -m entry
        $launch | Write-Output
        if ($LASTEXITCODE -ne 0 -or ($launch -join ' ') -notmatch 'start ability successfully') {
            throw "The application could not be started on $Target."
        }
    }
} finally {
    Pop-Location
}
