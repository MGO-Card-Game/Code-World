# Run the project's real tests and smoke-test the exported client before signing.
param([string]$Godot = $env:GODOT_BIN)
$ErrorActionPreference = 'Stop'
$root = Split-Path (Split-Path $PSScriptRoot)
. "$root/scripts/build/project-files.ps1"
$out = (New-Item -ItemType Directory "$root/builds/launcher-ci" -Force).FullName
function Invoke-DiceboundTest([string]$Name, [string]$Marker, [string[]]$Options) {
    $log = Join-Path $out "$Name.log"
    $flags = @('--headless', '--path', "$root/godot", '--log-file', $log) + $Options
    $proc = Start-Process -FilePath $Godot -WindowStyle Hidden -PassThru -ArgumentList ($flags | ForEach-Object { '"{0}"' -f $_ })
    if (!$proc.WaitForExit(360000)) { $proc.Kill(); throw "$Name timed out" }
    Get-Content -LiteralPath $log -Tail 20
    Assert-DiceboundLog $log $proc.ExitCode $Marker
}
Invoke-DiceboundTest 'import' '\[ DONE \] loading_editor_layout' @('--import')
Invoke-DiceboundTest 'tests' 'Godot tests: \d+ checks, 0 failed, 0 runtime errors during tests, 0 orphan nodes' @('--script','res://tests/run_tests.gd')
& "$root/scripts/build/build-room.ps1" -Godot $Godot -Target WindowsClient -OutputDirectory $out
Expand-Archive "$out/Dicebound-WindowsClient-x64.zip" "$out/client" -Force
& "$root/scripts/verify/check-room.ps1" -Godot $Godot -ClientPack "$out/client/Dicebound.pck"
