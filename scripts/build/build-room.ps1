param(
    [string]$Godot = $env:GODOT_BIN,
    [ValidateSet('LinuxServer','WindowsServer','WindowsClient','All')][string]$Target = 'All',
    [string]$OutputDirectory,
    [string]$ServerUrl
)

# Reproducible from the Godot tree alone. Each export has an isolated project
# so the desktop autoload, debug tools and art cannot enter the server build.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'project-files.ps1')
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not $Godot) { $Godot = (Get-Command godot -ErrorAction Stop).Source }
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$engineDir = Split-Path -Parent $Godot
if (-not $OutputDirectory) { $OutputDirectory = Join-Path $root 'builds' }
$output = (New-Item -ItemType Directory -Path $OutputDirectory -Force).FullName
$source = Join-Path $root 'godot'

function Invoke-RoomBuild([string]$log, [string[]]$options) {
    $arguments = @('--headless','--path',$project,'--log-file',$log) + $options
    $quoted = $arguments | ForEach-Object { '"{0}"' -f $_ }
    $process = Start-Process -FilePath $Godot -WindowStyle Hidden -ArgumentList $quoted -PassThru
    if (-not $process.WaitForExit(180000)) {
        $process.Kill()
        throw "Godot timed out. See $log"
    }
    $marker = if ($options -contains '--import') { '\[ DONE \] loading_editor_layout' } else { '\[ DONE \] savepack' }
    Assert-DiceboundLog $log $process.ExitCode $marker
}

$targets = if ($Target -eq 'All') { 'LinuxServer', 'WindowsServer', 'WindowsClient' } else { $Target }
foreach ($kind in $targets) {
    $server = $kind -ne 'WindowsClient'
    $linux = $kind -eq 'LinuxServer'
    $platform = if ($linux) { 'Linux' } else { 'Windows Desktop' }
    $features = if ($server) { 'dedicated_server' } else { '' }
    $binary = if ($linux) { 'DiceboundServer.x86_64' } elseif ($server) { 'DiceboundServer.exe' } else { 'Dicebound.exe' }
    $name = "Dicebound-$kind-x64"
    $work = (New-Item -ItemType Directory -Path (Join-Path $output ('.work/' + [guid]::NewGuid().ToString('N')))).FullName
    $project = (New-Item -ItemType Directory -Path (Join-Path $work 'project')).FullName
    $package = (New-Item -ItemType Directory -Path (Join-Path $work 'package')).FullName
    $exe = Join-Path $package $binary
    if ($server) {
        $config = @'
config_version=5
[application]
config/name="Dicebound Room Server"
run/main_scene="res://scenes/room_server.tscn"
config/features=PackedStringArray("4.7")
config/use_custom_user_dir=true
config/custom_user_dir_name="dicebound-server"
[debug]
file_logging/enable_file_logging=false
'@
    } else {
        $config = [IO.File]::ReadAllText((Join-Path $source 'project.godot'))
        if (-not $ServerUrl) {
            $ServerUrl = [regex]::Match($config,'dicebound/pinned_url="([^"]+)"').Groups[1].Value
        }
        if ($ServerUrl -notmatch '^wss?://[a-zA-Z0-9.\[\]:_-]+(/[-a-zA-Z0-9_./]*)?$') { throw 'Invalid WebSocket URL' }
        $config = $config -replace 'dicebound/server_url="[^"]+"', ('dicebound/server_url="' + $ServerUrl + '"')
        Copy-Item -LiteralPath (Join-Path $source 'assets/fonts/LICENSES'), (Join-Path $source 'assets/fonts/OFL.txt') -Destination $package -Recurse
    }
    $profileName = if ($server) { 'Server' } else { 'Client' }
    $manifest = Copy-DiceboundProject $source $project $profileName (Join-Path $output "$name.copy.json") $config
    if (-not $server) { [IO.File]::WriteAllText((Join-Path $project 'project.godot'),$config) }
    $preset = @"
[preset.0]
name="Dicebound"
platform="$platform"
runnable=true
custom_features="$features"
export_filter="all_resources"
include_filter="*.json,*.pem"
exclude_filter="scenes/room_server.tscn"
script_export_mode=2

[preset.0.options]
binary_format/embed_pck=false
binary_format/architecture="x86_64"
application/modify_resources=false
"@
    if ($server) { $preset = $preset.Replace('exclude_filter="scenes/room_server.tscn"','exclude_filter=""') }
    [IO.File]::WriteAllText((Join-Path $project 'export_presets.cfg'), $preset)
    Invoke-RoomBuild (Join-Path $work 'import.log') @('--import')
    Invoke-RoomBuild (Join-Path $work 'export.log') @('--export-release','Dicebound',$exe)
    $pck = [IO.Path]::ChangeExtension($exe, '.pck')
    if (-not (Test-Path -LiteralPath $exe) -or -not (Test-Path -LiteralPath $pck)) {
        throw "Missing binary or PCK in $package"
    }
    Test-DiceboundPack $Godot $pck $project (Join-Path $output "$name.inventory.json") $manifest
    foreach ($license in 'LICENSE.txt','COPYRIGHT.txt') {
        $path = Join-Path $engineDir $license
        if (Test-Path -LiteralPath $path) { Copy-Item -LiteralPath $path -Destination (Join-Path $package "Godot-$license") }
    }
    if ($linux) {
        $archive = Join-Path $output "$name.tar.gz"
        & tar.exe -czf $archive -C $package .
        if ($LASTEXITCODE -ne 0) { throw 'Server archive creation failed' }
    } else {
        $archive = Join-Path $output "$name.zip"
        Compress-Archive -Path (Join-Path $package '*') -DestinationPath $archive -Force
    }
    $hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText("$archive.sha256", "$hash  " + (Split-Path -Leaf $archive) + "`n")
    Write-Output "$archive  $hash"
}
