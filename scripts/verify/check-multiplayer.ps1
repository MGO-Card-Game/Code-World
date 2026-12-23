param(
    [string]$Godot = $env:GODOT_BIN,
    [string]$OutputDirectory,
    [switch]$Capture
)

# One local simulation, no platform account, network service or editor state required.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../build/project-files.ps1')
if (-not $Godot) { $Godot = (Get-Command godot -ErrorAction Stop).Source }
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path $root ('builds/checks/multiplayer-' + [guid]::NewGuid().ToString('N'))
}
$output = (New-Item -ItemType Directory -Path $OutputDirectory -Force).FullName
$project = (New-Item -ItemType Directory -Path (Join-Path $output 'project')).FullName
$null = Copy-DiceboundProject (Join-Path $root 'godot') $project Multiplayer (Join-Path $output 'copy.json')

function Invoke-MultiplayerSuite([string]$name, [string[]]$options, [string]$marker) {
    $log = Join-Path $output "$name.log"
    $display = if ($Capture -and $name -eq 'scenes') {
        @('--resolution', '960x540', '--audio-driver', 'Dummy')
    } else {
        @('--headless')
    }
    $arguments = @($display) + @('--path', $project, '--log-file', $log) + $options
    $quoted = $arguments | ForEach-Object { '"{0}"' -f $_ }
    $process = Start-Process -FilePath $Godot -WindowStyle Hidden -ArgumentList $quoted -PassThru
    if (-not $process.WaitForExit(720000)) {
        $process.Kill()
        throw "Timeout. See $log"
    }
    $lines = Get-Content -LiteralPath $log -Encoding UTF8
    $lines | Where-Object { $_ -match '^Multiplayer (host|game|timeouts|simulation)|^Godot tests|FAIL|ERROR:' } |
        ForEach-Object { Write-Host $_ }
    Assert-DiceboundLog $log $process.ExitCode $marker
}

Push-Location -LiteralPath $root
try {
    Invoke-MultiplayerSuite 'import' @('--import') '\[ DONE \] loading_editor_layout'
    $scenes = @('--script', 'res://tests/run_tests.gd')
    if ($Capture) { $scenes += @('--', "--room-captures=$output") }
    Invoke-MultiplayerSuite 'scenes' $scenes '^Godot tests: \d+ checks, 0 failed, 0 runtime errors during tests, 0 orphan nodes'
    if ($Capture) {
        foreach ($name in 'trade-participant.png','trade-observer.png') {
            if ((Get-Item -LiteralPath (Join-Path $output $name)).Length -eq 0) { throw "Empty capture: $name" }
        }
    }
    Invoke-MultiplayerSuite 'simulation' @('--script', 'res://tests/integration/run_multiplayer_sim.gd', '--', "--output=$output") '^Multiplayer simulation PASS'
    $matched = Select-String -LiteralPath (Join-Path $output 'simulation.log') -Pattern '^Multiplayer report (.+)$'
    if (@($matched).Count -ne 1) { throw 'Expected one Multiplayer simulation report' }
    $report = $matched.Matches[0].Groups[1].Value | ConvertFrom-Json
    if ($report.games.Count -ne 6 -or $report.timeouts.phases -ne 27 -or
        $report.runtimeErrors -ne 0 -or $report.orphanNodes -ne 0) { throw 'Incomplete Multiplayer report' }
    foreach ($game in $report.games) {
        $trace = Join-Path $output ("game-{0}-{1}.jsonl" -f $game.seats, $game.seed)
        if (-not $game.replayMatches -or -not $game.roomClosed -or $game.finishOrder.Count -ne $game.seats -or $game.finishOrder[0] -ne $game.winner -or (Get-Item -LiteralPath $trace).Length -eq 0) {
            throw "Missing or incomplete replay: $trace"
        }
    }
    $reportPath = Join-Path $output 'simulation.json'
    [IO.File]::WriteAllText($reportPath, (($report | ConvertTo-Json -Depth 10) + [Environment]::NewLine))
    Write-Output "Multiplayer simulation passed. See $reportPath"
} finally {
    Pop-Location
}
