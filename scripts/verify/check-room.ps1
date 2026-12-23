param(
    [string]$Godot = $env:GODOT_BIN,
    [string]$ReplayDirectory,
    [switch]$SkipTimeout,
    [string]$ServerExe,
    [string]$ClientPack
)

# No Node installation or external service is required. The default target
# is always a new loopback-only listener with an unused local port.
$ErrorActionPreference = 'Stop'
if (-not $Godot) { $Godot = (Get-Command godot -ErrorAction Stop).Source }
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$project = Join-Path $root 'godot'
$folder = (New-Item -ItemType Directory -Path (Join-Path $root ('builds/checks/' + [guid]::NewGuid().ToString('N')))).FullName
$listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
$listener.Start()
$port = $listener.LocalEndpoint.Port
$listener.Stop()

function Start-RoomProcess([string]$exe, [string]$log, [string[]]$options) {
    $arguments = @('--headless','--log-file',$log) + $options
    $quoted = $arguments | ForEach-Object { '"{0}"' -f $_ }
    Start-Process -FilePath $exe -ArgumentList $quoted -WindowStyle Hidden -PassThru
}

function Wait-RoomCheck($client, [string]$log, [string]$marker, [int]$timeoutMs = 600000) {
    if (-not $client.WaitForExit($timeoutMs)) {
        $client.Kill()
        throw "Timed out. See $log"
    }
    $lines = Get-Content -LiteralPath $log -Encoding UTF8
    $lines | ForEach-Object { Write-Host $_ }
    if ($client.ExitCode -ne 0 -or ($lines -match 'ERROR:|FAIL') -or -not ($lines -match $marker)) {
        throw "Failed. See $log"
    }
}

function Test-RoomScript([string]$name, [string]$marker) {
    $log = Join-Path $folder "$name.log"
    $options = @('--path',$project,'--script',"res://tests/integration/$name.gd",'--',"--server=ws://127.0.0.1:$port")
    Wait-RoomCheck (Start-RoomProcess $Godot $log $options) $log $marker
}

function Test-DesktopPair([string]$base, [string]$pack, [string]$endpoint) {
    $exchange = (New-Item -ItemType Directory -Path (Join-Path $base ('pair-' + [guid]::NewGuid().ToString('N')))).FullName
    $options = @('--path',$project)
    if ($pack) {
        $pack = (Resolve-Path -LiteralPath $pack).Path
        $options += @('--main-pack',$pack)
    }
    $options += @('--script',(Join-Path $project 'tests/integration/run_desktop_pair.gd'),'--',"--exchange=$exchange")
    if ($endpoint) { $options += "--server=$endpoint" }
    $clients = @{}
    try {
        foreach ($role in 'owner','guest') {
            $log = Join-Path $exchange "$role.log"
            $clients[$role] = Start-RoomProcess $Godot $log ($options + @("--$role","--profile=pair-$role"))
        }
        foreach ($role in 'owner','guest') {
            $log = Join-Path $exchange "$role.log"
            $client = $clients[$role]
            if (-not $client.WaitForExit(75000)) { throw "Timed out. See $log" }
            $lines = Get-Content -LiteralPath $log -Encoding UTF8
            $lines | ForEach-Object { Write-Host $_ }
            if ($client.ExitCode -ne 0 -or ($lines -match 'ERROR:|FAIL') -or -not ($lines -match "^Desktop pair PASS $role")) {
                throw "Desktop pair failed. See $exchange"
            }
        }
    } finally {
        foreach ($client in $clients.Values) {
            if (-not $client.HasExited) { $client.Kill(); $client.WaitForExit() }
        }
    }
}

$serverLog = Join-Path $folder 'server.log'
$flags = @('--', '--bind=127.0.0.1', "--port=$port")
if (-not $ServerExe) {
    $ServerExe = $Godot
    $flags = @('--path',$project,'res://scenes/room_server.tscn') + $flags
}
$service = Start-RoomProcess $ServerExe $serverLog $flags
try {
    $ready = $false
    for ($i=0; $i -lt 40; $i++) {
        if ($service.HasExited) { break }
        # Release templates can buffer stdout. Verify the listener's owner.
        if (Get-NetTCPConnection -State Listen -LocalPort $port -OwningProcess $service.Id -ErrorAction SilentlyContinue) {
            $ready = $true
            break
        }
        Start-Sleep -Milliseconds 100
    }
    if (-not $ready) { throw "Server not ready. See $serverLog" }
    Test-RoomScript 'run_dedicated_smoke' '^Dedicated WS PASS'
    Test-DesktopPair $folder $ClientPack "ws://127.0.0.1:$port"
    if (-not $SkipTimeout) { Test-RoomScript 'run_server_timeout' '^Dedicated timeout PASS' }
    if ($service.HasExited -or (Select-String -LiteralPath $serverLog -Pattern 'ERROR:' -Quiet)) {
        throw "Server failed. See $serverLog"
    }
} finally {
    if (-not $service.HasExited) { $service.Kill(); $service.WaitForExit() }
}
if ($ReplayDirectory) {
    # Each replay owns its port, temporary profiles and log. Keep the per-seat timing intact.
    $replays = [ordered]@{}
    try {
        foreach ($item in 'game-2-6','game-3-108','game-4-1829526068') {
            $path = (Resolve-Path -LiteralPath (Join-Path $ReplayDirectory "$item.jsonl")).Path
            $log = Join-Path $folder "$item.log"
            $options = @('--path',$project,'--script','res://tests/integration/run_room_replay.gd','--',"--journey=$path")
            $replays[$log] = Start-RoomProcess $Godot $log $options
        }
        foreach ($log in $replays.Keys) {
            # 四席需逐一登顶，每席请求仍保留至少 85 ms 间隔。
            Wait-RoomCheck $replays[$log] $log '^Dedicated replay PASS' 1200000
        }
    } finally {
        foreach ($client in $replays.Values) {
            if (-not $client.HasExited) { $client.Kill(); $client.WaitForExit() }
        }
    }
}
Write-Output "Godot room tests passed. See $folder"
