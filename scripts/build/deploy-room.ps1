param(
    [ValidateSet('Status','Stage','Activate')][string]$Action = 'Status',
    [string]$Server = 'ubuntu@212.129.221.32',
    [string]$OutputDirectory
)

# The default action is read-only. Stage leaves the production process alone.
# Activate only selects the exact staged build and refuses occupied rooms.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if ($Server -notmatch '^[a-zA-Z0-9_][a-zA-Z0-9_.-]*@[a-zA-Z0-9][a-zA-Z0-9.-]*$') {
    throw 'Expected user@host'
}
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$sshOptions = @('-o','BatchMode=yes','-o','StrictHostKeyChecking=yes','-o','ConnectTimeout=10')
function Invoke-RoomCommand([string]$Command) {
    & ssh.exe @sshOptions $Server $Command
    if ($LASTEXITCODE -ne 0) { throw "Room server command failed ($LASTEXITCODE)" }
}

if ($Action -eq 'Status') {
    Invoke-RoomCommand (@(
        'cd /opt/dicebound-room',
        'readlink -f current',
        'systemctl show dicebound-room@current --property=ActiveState,SubState,UnitFileState,NRestarts,MemoryCurrent',
        'sudo -n -u nobody env HOME=/tmp ./current/DiceboundServer.x86_64 --headless -- --check --cert=/opt/dicebound-room/public.pem'
    ) -join ' && ')
    return
}

if (-not $OutputDirectory) { $OutputDirectory = Join-Path $root 'builds' }
$name = 'Dicebound-LinuxServer-x64.tar.gz'
$archive = (Resolve-Path -LiteralPath (Join-Path $OutputDirectory $name)).Path
$hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant()
if ((Get-Content -LiteralPath "$archive.sha256" -Raw).Trim() -cne "$hash  $name") {
    throw 'Server package checksum mismatch'
}
$folder = "dicebound-staging/$hash"
if ($Action -eq 'Stage') {
    $files = @($archive, (Join-Path $root 'godot/data/room_server.pem'))
    foreach ($file in 'stage.sh','activate.sh','dicebound-room@.service') {
        $files += (Join-Path $root "ops/room/$file")
    }
    Invoke-RoomCommand "umask 077 && mkdir -p '$folder'"
    & scp.exe @sshOptions @files "${Server}:$folder/"
    if ($LASTEXITCODE -ne 0) { throw 'Upload failed' }
    Invoke-RoomCommand "cd '$folder' && sudo -n bash ./stage.sh '$hash'"
    return
}

Invoke-RoomCommand "cd '$folder' && sudo -n bash ./activate.sh '$hash'"
