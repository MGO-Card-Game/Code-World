param(
    [ValidateSet('Fast', 'Acceptance')][string]$Tier = 'Fast',
    [switch]$ReferenceOnly,
    [string]$Godot = $env:GODOT_BIN,
    [string]$ProjectPath,
    [string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if ($ReferenceOnly -and $Tier -ne 'Acceptance') { throw 'ReferenceOnly is for the acceptance matrix' }
if (-not $ReferenceOnly -and -not $Godot) { $Godot = (Get-Command godot -ErrorAction Stop).Source }
if (-not $ProjectPath) { $ProjectPath = Join-Path $root 'godot' }
if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path $root ('node_modules/.cache/wo10-' + [guid]::NewGuid().ToString('N'))
}
$project = (Resolve-Path -LiteralPath $ProjectPath).Path
$output = (New-Item -ItemType Directory -Path $OutputDirectory -Force).FullName
$timer = [Diagnostics.Stopwatch]::StartNew()

function Invoke-Headless([string]$script, [string]$logName, [string[]]$userArgs, [string]$passMarker) {
    $log = Join-Path $output $logName
    $engineArgs = @('--headless', '--path', ('"{0}"' -f $project), '--log-file', ('"{0}"' -f $log),
        '--script', ('res://tests/' + $script + '.gd'), '--')
    $engineArgs += $userArgs | ForEach-Object { '"{0}"' -f $_ }
    $process = Start-Process -FilePath $Godot -ArgumentList $engineArgs -WindowStyle Hidden -PassThru
    if ($Tier -eq 'Fast' -and -not $process.WaitForExit(180000)) {
        $process.Kill()
        throw "Fast suite timed out. See $log"
    }
    $process.WaitForExit()
    $lines = Get-Content -LiteralPath $log -Encoding UTF8
    $lines | Where-Object { $_ -match '^M1 |^WO10 |ERROR|FAIL' } | ForEach-Object { Write-Host $_ }
    return ($process.ExitCode -eq 0 -and [bool]($lines -match $passMarker))
}

Push-Location -LiteralPath $root
try {
    if ($Tier -eq 'Fast') {
        & node --import ./scripts/wo10/native-ts.mjs scripts/export-wo10-reference.ts (Join-Path $output 'anchors.json')
        if ($LASTEXITCODE -ne 0) { throw 'Seed 108 reference export failed' }
    }
    & node --import ./scripts/wo10/native-ts.mjs scripts/export-wo10-traces.ts ('--tier=' + $Tier.ToLowerInvariant()) "--out=$output"
    if ($LASTEXITCODE -ne 0) { throw 'TS reference generation or repeatability check failed' }

    if ($Tier -eq 'Fast') {
        if (-not (Invoke-Headless 'run_m1_fast' 'fast.log' @("--fixtures=$output") '^M1 fast PASS')) {
            throw 'Native fast suite failed'
        }
    } elseif (-not $ReferenceOnly) {
        $report = Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $output 'report.json') | ConvertFrom-Json
        foreach ($pass in 1, 2) {
            foreach ($game in $report.games) {
                $name = 'trace-{0}-{1}' -f $game.count, $game.seed
                $journal = Join-Path $output ($name + '.jsonl')
                $dump = Join-Path $output ($name + "-$pass-actual.json")
                if (-not (Invoke-Headless 'run_wo10_journal' ($name + "-$pass.log") @("--journal=$journal", "--dump=$dump") '^WO10 journal PASS')) {
                    if (Test-Path -LiteralPath $dump) {
                        & node --import ./scripts/wo10/native-ts.mjs scripts/export-wo10-traces.ts --tier=diagnose "--out=$output" "--actual=$dump"
                    }
                    throw "Native acceptance stopped at $name, pass $pass"
                }
            }
        }
    }
    Write-Output ('WO10 {0} end to end: {1:N2}s. Evidence: {2}' -f $Tier, $timer.Elapsed.TotalSeconds, $output)
} finally {
    Pop-Location
}
