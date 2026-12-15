param(
    [string]$Godot = $env:GODOT_BIN,
    [string]$OutputDirectory
)

# Probe real Windows builds in a disposable copy. No project presets or binaries are installed.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../build/project-files.ps1')
if (-not $Godot) { $Godot = (Get-Command godot -ErrorAction Stop).Source }
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $OutputDirectory) {
    $OutputDirectory = Join-Path $root ('builds/checks/export-isolation-' + [guid]::NewGuid().ToString('N'))
}
$work = (New-Item -Path $OutputDirectory -ItemType Directory -Force).FullName
$project = (New-Item -Path (Join-Path $work 'project') -ItemType Directory).FullName
$null = Copy-DiceboundProject (Join-Path $root 'godot') $project Isolation (Join-Path $work 'copy.json')
$configPath = Join-Path $project 'project.godot'
$config = [IO.File]::ReadAllText($configPath).Replace('Dicebound Summit', 'Dicebound Export QA')
$config = Add-DiceboundExportProbe $config
[IO.File]::WriteAllText($configPath, $config)

function Invoke-ExportCheck([string]$exe, [string]$name, [string[]]$arguments, [switch]$Probe) {
    $log = Join-Path $work "$name.log"
    $options = @('--headless', '--log-file', $log) + $arguments
    $quoted = $options | ForEach-Object { '"{0}"' -f $_ }
    $process = Start-Process -FilePath $exe -ArgumentList $quoted -WindowStyle Hidden -PassThru
    if (-not $process.WaitForExit(120000)) {
        $process.Kill()
        throw "Timeout in $name. See $log"
    }
    $marker = if ($Probe) { '^WO15 export PASS ' } elseif ($name -eq 'import') { '\[ DONE \] loading_editor_layout' } else { '\[ DONE \] savepack' }
    Assert-DiceboundLog $log $process.ExitCode $marker
    if ($Probe) {
        $line = Select-String -LiteralPath $log -Pattern '^WO15 export PASS (.+)$'
        if (@($line).Count -ne 1) { throw "Expected one probe result in $log" }
        $line.Line
        $report = $line.Matches[0].Groups[1].Value | ConvertFrom-Json
        if ($null -eq $report -or $report.devTools -ne ($arguments -contains '--dev-tools')) { throw "Wrong flags for $name" }
        $results[$name] = $report
    }
}

$results = [ordered]@{}
Invoke-ExportCheck $Godot 'import' @('--path', $project, '--import')
foreach ($build in 'debug', 'release', 'release-with-scripts') {
    $directory = (New-Item -Path (Join-Path $work $build) -ItemType Directory).FullName
    $exe = Join-Path $directory 'Dicebound.exe'
    $exclude = if ($build -eq 'release') { 'scripts/debug/*' } else { '' }
    $preset = @"
[preset.0]
name="Isolation"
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
    Invoke-ExportCheck $Godot "export-$build" @('--path', $project, $mode, 'Isolation', $exe)
    $flags = @('--quit-after', '240', '--')
    if ($build -eq 'debug') { $flags += '--expect-debug' }
    if ($build -eq 'release') { $flags += '--expect-stripped' }
    Invoke-ExportCheck $exe $build $flags -Probe
    if ($build -ne 'debug') {
        Invoke-ExportCheck $exe "$build-dev-tools" ($flags + '--dev-tools') -Probe
    }
}
if ($results.Count -ne 5) { throw 'Incomplete export isolation matrix' }
$results | ConvertTo-Json -Depth 4 | Set-Content -Encoding UTF8 -LiteralPath (Join-Path $work 'report.json')
Write-Host "WO15 export isolation passed. Test-only builds and logs: $work"
