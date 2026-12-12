param(
    [string]$Godot = $env:GODOT_BIN,
    [ValidateSet('LinuxServer','WindowsServer','WindowsClient','All')][string]$Target = 'All',
    [string]$OutputDirectory,
    [string]$ServerUrl
)

# Reproducible from the Godot tree alone. Each export has an isolated project
# so the desktop autoload, debug tools and art cannot enter the server build.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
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
    if ($process.ExitCode -ne 0 -or (Select-String -LiteralPath $log -Pattern 'ERROR:|SCRIPT ERROR:' -Quiet)) {
        throw "Godot build failed. See $log"
    }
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
    $files = @('data/rules_data.json','data/content_catalog.json','scripts/data','scripts/rules',
        'scripts/host/local_game.gd','scripts/net/room_protocol.gd','scripts/net/room_tls.gd')
    if ($server) {
        $files += @('scripts/host/room_host.gd','scripts/server','scenes/room_server.tscn')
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
        $files += @('assets','scenes','scripts/anim','scripts/ui','scripts/main.gd','scripts/net/game_client.gd',
            'scripts/host/local_host.gd','data/room_server.pem')
        $config = [IO.File]::ReadAllText((Join-Path $source 'project.godot'))
        if (-not $ServerUrl) {
            $ServerUrl = [regex]::Match($config,'dicebound/pinned_url="([^"]+)"').Groups[1].Value
        }
        if ($ServerUrl -notmatch '^wss?://[a-zA-Z0-9.\[\]:_-]+(/[-a-zA-Z0-9_./]*)?$') { throw 'Invalid WebSocket URL' }
        $config = $config -replace 'dicebound/server_url="[^"]+"', ('dicebound/server_url="' + $ServerUrl + '"')
        Copy-Item -LiteralPath (Join-Path $source 'assets/fonts/LICENSES'), (Join-Path $source 'assets/fonts/OFL.txt') -Destination $package -Recurse
    }
    foreach ($file in $files) {
        $path = Join-Path $source $file
        $parentDir = Split-Path -Parent (Join-Path $project $file)
        $null = New-Item -ItemType Directory -Path $parentDir -Force
        Copy-Item -LiteralPath $path -Destination $parentDir -Recurse
        if (Test-Path -LiteralPath "$path.uid") { Copy-Item -LiteralPath "$path.uid" -Destination $parentDir }
    }
    [IO.File]::WriteAllText((Join-Path $project 'project.godot'),$config)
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
    if (-not (Test-Path -LiteralPath $exe) -or -not (Get-ChildItem -LiteralPath $package -Filter '*.pck')) {
        throw "Missing binary or PCK in $package"
    }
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
