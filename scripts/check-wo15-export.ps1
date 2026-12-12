param(
    [string]$Godot = $env:GODOT_BIN,
    [string]$OutputDirectory
)

# Probe real Windows builds in a disposable copy. No project presets or binaries are installed.
$ErrorActionPreference = 'Stop'
if (-not $Godot) { $Godot = (Get-Command godot -ErrorAction Stop).Source }
$root = Split-Path -Parent $PSScriptRoot
if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path $root ('node_modules/.cache/wo15-' + [guid]::NewGuid().ToString('N'))
}
$work = (New-Item -Path $OutputDirectory -ItemType Directory -Force).FullName
$project = (New-Item -Path (Join-Path $work 'project') -ItemType Directory).FullName
foreach ($name in 'project.godot', 'assets', 'data', 'scripts', 'scenes', 'tests/wo15_export_probe.gd') {
    Copy-Item -LiteralPath (Join-Path $root "godot/$name") -Recurse -Destination $project
}
$configPath = Join-Path $project 'project.godot'
$config = [IO.File]::ReadAllText($configPath).Replace('Dicebound Summit', 'Dicebound WO15 QA')
$autoload = 'GameClient="*res://scripts/net/game_client.gd"'
$config = $config.Replace($autoload, $autoload + [Environment]::NewLine + 'Probe="*res://wo15_export_probe.gd"')
[IO.File]::WriteAllText($configPath, $config)

function Invoke-Wo15Check([string]$exe, [string]$name, [string[]]$arguments, [switch]$Probe) {
    $log = Join-Path $work "$name.log"
    $options = @('--headless', '--log-file', $log) + $arguments
    $quoted = $options | ForEach-Object { '"{0}"' -f $_ }
    $process = Start-Process -FilePath $exe -ArgumentList $quoted -WindowStyle Hidden -PassThru
    if (-not $process.WaitForExit(120000)) {
        $process.Kill()
        throw "Timeout in $name. See $log"
    }
    if ($process.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $log) -or
        (Select-String -LiteralPath $log -Pattern 'ERROR:|SCRIPT ERROR:' -Quiet)) {
        throw "Failure in $name. See $log"
    }
    if ($Probe) {
        $line = Select-String -LiteralPath $log -Pattern '^WO15 export PASS (.+)$'
        if (-not $line) { throw "No pass marker in $log" }
        $line.Line
        $report = $line.Matches[0].Groups[1].Value | ConvertFrom-Json
        if ($report.devTools -ne ($arguments -contains '--dev-tools')) { throw "Wrong flags for $name" }
        $results[$name] = $report
    }
}

$results = [ordered]@{}
Invoke-Wo15Check $Godot 'import' @('--path', $project, '--import')
foreach ($build in 'debug', 'release', 'release-with-scripts') {
    $directory = (New-Item -Path (Join-Path $work $build) -ItemType Directory).FullName
    $exe = Join-Path $directory 'Dicebound.exe'
    $exclude = if ($build -eq 'release') { 'scripts/debug/*' } else { '' }
    $preset = @"
[preset.0]
name="WO15"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter="*.json"
exclude_filter="$exclude"
script_export_mode=2

[preset.0.options]
binary_format/embed_pck=false
binary_format/architecture="x86_64"
application/modify_resources=false
"@
    [IO.File]::WriteAllText((Join-Path $project 'export_presets.cfg'), $preset)
    $mode = if ($build -eq 'debug') { '--export-debug' } else { '--export-release' }
    Invoke-Wo15Check $Godot "export-$build" @('--path', $project, $mode, 'WO15', $exe)
    $flags = @('--quit-after', '240', '--')
    if ($build -eq 'debug') { $flags += '--expect-debug' }
    if ($build -eq 'release') { $flags += '--expect-stripped' }
    Invoke-Wo15Check $exe $build $flags -Probe
    if ($build -ne 'debug') {
        Invoke-Wo15Check $exe "$build-dev-tools" ($flags + '--dev-tools') -Probe
    }
}
$results | ConvertTo-Json -Depth 4 | Set-Content -Encoding UTF8 -LiteralPath (Join-Path $work 'report.json')
Write-Host "WO15 export isolation passed. Test-only builds and logs: $work"
