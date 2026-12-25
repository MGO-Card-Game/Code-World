# Shared by the production exporter and both disposable QA projects.
# All scripts under a deployment root belong to that role, including future subdirectories.
function Get-DiceboundFileRole([string]$Path) {
    if ($Path -match '\.gdshader(\.uid)?$' -and $Path -cnotmatch '^shaders/') {
        throw "Shader outside shaders directory: $Path"
    }
    switch -Regex -CaseSensitive ($Path -creplace '\.uid$','') {
        '^(scripts/shared/|data/(content_catalog|rules_data)\.json$)' { return 'Shared' }
        '^(scripts/server/|scenes/room_server\.tscn$)' { return 'Server' }
        '^(scripts/client/|assets/|shaders/|scenes/|data/room_server\.pem$)' { return 'Client' }
        '^scripts/debug/' { return 'Debug' }
        '^tests/integration/export_isolation_probe\.gd$' { return 'Probe' }
        '^tests/' { return 'Test' }
        '^data/\.gitattributes$' { return 'Metadata' }
        default { throw "Unclassified project file: $Path" }
    }
}

function Get-DiceboundRoles([string]$Profile) {
    switch ($Profile) {
        'Server'      { 'Shared','Server' }
        'Client'      { 'Shared','Client' }
        'Isolation'   { 'Shared','Client','Debug','Probe' }
        'Multiplayer' { 'Shared','Server','Client','Debug','Probe','Test' }
        default       { throw "Unknown profile: $Profile" }
    }
}

function Assert-DiceboundFiles {
    param([string]$Profile, [string[]]$Files)
    $required = @('data/content_catalog.json','data/rules_data.json','scripts/shared/rules/engine.gd',
        'scripts/shared/session/local_game.gd','scripts/shared/net/room_protocol.gd','scripts/shared/net/room_tls.gd')
    $roles = Get-DiceboundRoles $Profile
    if ('Server' -in $roles) {
        $required += @('scenes/room_server.tscn','scripts/server/server_main.gd','scripts/server/room_host.gd')
    }
    if ('Client' -in $roles) {
        $required += @('scenes/main.tscn','scripts/client/main.gd','scripts/client/session/local_host.gd','scripts/client/net/game_client.gd',
            'data/room_server.pem','assets/audio/buses.tres','assets/fonts/invite-code.fnt',
            'shaders/battle_landscape.gdshader','shaders/board_shade.gdshader','shaders/impact_flash.gdshader',
            'shaders/map_landscape.gdshader','shaders/trail_surface.gdshader')
    }
    if ('Debug' -in $roles) {
        $required += @('scripts/debug/local_debug_game.gd','scripts/debug/local_debug_panel.gd','scripts/debug/debug_picker.gd')
    }
    if ($Profile -eq 'Isolation') { $required += 'tests/integration/export_isolation_probe.gd' }
    if ($Profile -eq 'Multiplayer') { $required += @('tests/run_tests.gd','tests/integration/run_multiplayer_sim.gd') }
    foreach ($path in $required) {
        if ($path -cnotin $Files) { throw "[$Profile] Missing required file: $path" }
    }
    foreach ($path in $Files) {
        if ($path -ceq 'project.godot') { continue }
        if ($path -match '\.(key|pfx|p12|pem)$' -and $path -cne 'data/room_server.pem') {
            throw "[$Profile] Unexpected key or certificate: $path"
        }
        if ($path -cmatch '\.(import|uid)$' -and ($path -creplace '\.(import|uid)$','') -cnotin $Files) {
            throw "[$Profile] Orphaned metadata: $path"
        }
        if ((Get-DiceboundFileRole $path) -notin $roles) { throw "[$Profile] Forbidden file: $path" }
    }
}

function Compare-DiceboundFiles([string[]]$Expected, [string[]]$Actual, [string]$Label) {
    $diff = @(Compare-Object -ReferenceObject $Expected -DifferenceObject $Actual -CaseSensitive)
    if ($diff.Count) {
        $changes = $diff | ForEach-Object { "$($_.SideIndicator) $($_.InputObject)" }
        throw "[$Label] File mismatch (<= missing, => unexpected): $($changes -join ', ')"
    }
}

function Copy-DiceboundProject {
    param(
        [string]$Source, [string]$Destination, [string]$Profile, [string]$Manifest,
        [string]$ServerConfig
    )
    $allowed = Get-DiceboundRoles $Profile
    $sourceRoot = (Resolve-Path -LiteralPath $Source).Path
    $targetRoot = (Resolve-Path -LiteralPath $Destination).Path
    if (Get-ChildItem -LiteralPath $targetRoot -Force) { throw "Project directory must be empty: $targetRoot" }
    $selected = @('project.godot')
    $folders = @('assets','data','scenes','scripts','tests')
    if ('Client' -in $allowed) { $folders += 'shaders' }
    foreach ($name in $folders) {
        foreach ($file in (Get-ChildItem -LiteralPath (Join-Path $sourceRoot $name) -File -Recurse -Force)) {
            $relative = $file.FullName.Substring($sourceRoot.Length + 1).Replace('\','/')
            if ((Get-DiceboundFileRole $relative) -in $allowed) { $selected += $relative }
        }
    }
    Assert-DiceboundFiles $Profile $selected
    foreach ($relative in $selected) {
        $to = Join-Path $targetRoot $relative
        if ($relative -eq 'project.godot' -and $Profile -eq 'Server') {
            if (-not $ServerConfig) { throw 'Missing standalone server settings' }
            [IO.File]::WriteAllText($to, $ServerConfig)
        } else {
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
            [IO.File]::Copy((Join-Path $sourceRoot $relative), $to)
        }
    }
    $copied = @(Get-ChildItem -LiteralPath $targetRoot -File -Recurse -Force | ForEach-Object {
        $_.FullName.Substring($targetRoot.Length + 1).Replace('\','/')
    })
    $record = [ordered]@{profile=$Profile; selected=@($selected | Sort-Object); copied=@($copied | Sort-Object)}
    [IO.File]::WriteAllText($Manifest, ($record | ConvertTo-Json -Depth 4))
    Compare-DiceboundFiles $selected $copied "$Profile copy"
    Assert-DiceboundFiles $Profile $copied
    return $record
}

function Add-DiceboundExportProbe([string]$Config) {
    $autoload = 'GameClient="*res://scripts/client/net/game_client.gd"'
    if ([regex]::Matches($Config, '(?m)^\s*GameClient\s*=').Count -ne 1 -or
        $Config -cnotmatch ('(?m)^' + [regex]::Escape($autoload) + '\r?$') -or
        $Config -match '(?m)^\s*Probe\s*=') { throw 'Expected one GameClient and no existing Probe autoload' }
    return $Config.Replace($autoload, $autoload + [Environment]::NewLine + 'Probe="*res://tests/integration/export_isolation_probe.gd"')
}

function Assert-DiceboundLog([string]$Log, [int]$ExitCode, [string]$Marker) {
    if ($ExitCode -ne 0 -or -not (Test-Path -LiteralPath $Log -PathType Leaf)) {
        throw "Godot exited with $ExitCode or did not produce a log. See $Log"
    }
    $lines = Get-Content -LiteralPath $Log -Encoding UTF8
    if (-not $lines -or ($lines -cmatch 'ERROR:|\bFAIL\b') -or ($Marker -and -not ($lines -cmatch $Marker))) {
        throw "Godot error or missing success marker. See $Log"
    }
}

function Assert-DiceboundPack([string]$Profile, [string[]]$Copied, $Inventory, [string]$Project) {
    if ($Inventory.problems.Count -or 'project.binary' -cnotin $Inventory.files) { throw "[$Profile] Invalid PCK inventory" }
    $server = $Profile -eq 'Server'
    if (('icudt_godot.dat' -cin $Inventory.files) -ne (-not $server)) {
        throw "[$Profile] Only client packs must include icudt_godot.dat for Unicode line breaking"
    }
    foreach ($file in $Inventory.files) {
        if ($file -match '^(tests/|scripts/debug/)|\.(key|p12|pfx)$' -or
            ($server -and $file -match '^(scripts/client/|assets/|shaders/|\.godot/imported/)|\.pem$') -or
            (-not $server -and $file -match '^(scripts/server/|scenes/room_server\.)')) {
            throw "[$Profile] Forbidden physical PCK file: $file"
        }
    }
    $entry = if ($server) { 'res://scenes/room_server.tscn' } else { 'res://scenes/main.tscn' }
    $autoloads = @($Inventory.autoloads.PSObject.Properties | ForEach-Object { $_.Name })
    if ($Inventory.mainScene -cne $entry -or ($server -and $autoloads.Count) -or
        (-not $server -and ($autoloads.Count -ne 1 -or $Inventory.autoloads.'autoload/GameClient' -cne '*res://scripts/client/net/game_client.gd'))) {
        throw "[$Profile] Wrong startup scene or autoloads"
    }
    # The bitmap font embeds its source PNG. Font licenses ship next to the executable.
    $expected = @($Copied | Where-Object {
        $_ -notmatch '\.(uid|import|txt)$' -and $_ -notin 'project.godot','assets/fonts/invite-code.png'
    })
    Assert-DiceboundFiles $Profile $Inventory.resources
    Compare-DiceboundFiles $expected $Inventory.resources "$Profile PCK"
    foreach ($path in ($expected | Where-Object { $_ -like 'data/*' })) {
        if ($Inventory.hashes.$path -ne (Get-FileHash -LiteralPath (Join-Path $Project $path) -Algorithm SHA256).Hash) {
            throw "[$Profile] Packaged data mismatch: $path"
        }
    }
}

function Test-DiceboundPack {
    param([string]$Godot, [string]$Pack, [string]$Project, [string]$Report, $Manifest)
    $log = "$Report.log"
    $arguments = @('--headless','--main-pack',$Pack,'--script',(Join-Path $PSScriptRoot 'inspect-pack.gd'),
        '--log-file',$log,'--',$Report)
    $quoted = $arguments | ForEach-Object { '"{0}"' -f $_ }
    $process = Start-Process -FilePath $Godot -WindowStyle Hidden -ArgumentList $quoted -PassThru
    if (-not $process.WaitForExit(60000)) { $process.Kill(); throw "PCK inspection timeout. See $log" }
    Assert-DiceboundLog $log $process.ExitCode '^Pack inventory PASS'
    $inventory = Get-Content -LiteralPath $Report -Encoding UTF8 -Raw | ConvertFrom-Json
    Assert-DiceboundPack $Manifest.profile $Manifest.copied $inventory $Project
    Write-Host "Verified $($Manifest.profile) PCK: $($inventory.resources.Count) resources. See $Report"
}
