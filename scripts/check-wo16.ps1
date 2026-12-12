param(
    [string]$Godot = $env:GODOT_BIN,
    [string]$OutputDirectory,
    [switch]$Capture
)

# One local simulation, no platform account, network service or editor state required.
$ErrorActionPreference = 'Stop'
if (-not $Godot) { $Godot = (Get-Command godot -ErrorAction Stop).Source }
$root = Split-Path -Parent $PSScriptRoot
if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path $root ('node_modules/.cache/wo16-' + [guid]::NewGuid().ToString('N'))
}
$output = (New-Item -ItemType Directory -Path $OutputDirectory -Force).FullName
$project = (New-Item -ItemType Directory -Path (Join-Path $output 'project')).FullName
foreach ($name in 'project.godot', 'assets', 'data', 'scripts', 'scenes', 'tests') {
    Copy-Item -LiteralPath (Join-Path $root "godot/$name") -Recurse -Destination $project
}

function Invoke-Wo16Suite([string]$name, [string[]]$options, [string]$marker) {
    $log = Join-Path $output "$name.log"
    $display = if ($Capture -and $name -eq 'scenes') {
        @('--resolution', '960x540', '--audio-driver', 'Dummy')
    } else {
        @('--headless')
    }
    $arguments = @($display) + @('--path', $project, '--log-file', $log) + $options
    $quoted = $arguments | ForEach-Object { '"{0}"' -f $_ }
    $process = Start-Process -FilePath $Godot -WindowStyle Hidden -ArgumentList $quoted -PassThru
    if (-not $process.WaitForExit(300000)) {
        $process.Kill()
        throw "Timeout. See $log"
    }
    $lines = Get-Content -LiteralPath $log -Encoding UTF8
    $lines | Where-Object { $_ -match '^WO16 (host|game|timeouts|simulation)|^Godot M3c|FAIL|ERROR:' } |
        ForEach-Object { Write-Host $_ }
    if ($process.ExitCode -ne 0 -or ($lines -match 'ERROR:|^FAIL') -or ($marker -and -not ($lines -match $marker))) {
        throw "WO16 check failed. See $log"
    }
}

Push-Location -LiteralPath $root
try {
    & node --import ./scripts/wo10/native-ts.mjs scripts/export-wo16-reference.ts $output
    if ($LASTEXITCODE -ne 0) { throw 'TypeScript reference generation failed' }
    Invoke-Wo16Suite 'import' @('--import') ''
    $scenes = @('--script', 'res://tests/run_tests.gd')
    if ($Capture) { $scenes += @('--', "--wo16-captures=$output") }
    Invoke-Wo16Suite 'scenes' $scenes '^Godot M3c: \d+ checks, 0 failed, 0 runtime errors during tests, 0 orphan nodes'
    Invoke-Wo16Suite 'simulation' @('--script', 'res://tests/run_wo16_smoke.gd', '--', "--fixtures=$output") '^WO16 simulation PASS'
    $matched = Select-String -LiteralPath (Join-Path $output 'simulation.log') -Pattern '^WO16 report (.+)$'
    $report = $matched.Matches[0].Groups[1].Value | ConvertFrom-Json
    $report | Add-Member -NotePropertyName node -NotePropertyValue (& node --version)
    $reportPath = Join-Path $output 'simulation.json'
    [IO.File]::WriteAllText($reportPath, (($report | ConvertTo-Json -Depth 10) + [Environment]::NewLine))
    Write-Output "WO16 simulation passed. See $reportPath"
} finally {
    Pop-Location
}
