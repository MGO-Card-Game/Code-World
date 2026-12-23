param(
    [Parameter(Mandatory)][string]$RunDirectory,
    [string]$BaselineDirectory
)

# Compare a completed refactor run with the clean pre-migration checkout.
# Do not update the reference implicitly when a comparison fails.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../build/project-files.ps1')
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$run = (Resolve-Path -LiteralPath $RunDirectory).Path
$project = Join-Path $root 'godot'

function Read-RefactorReport([string]$Path) {
    $value = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    if ($null -eq $value) { throw "Empty report: $Path" }
    return $value
}

function Test-ExpectedFailure([string]$Reason, [scriptblock]$Action) {
    try { $null = & $Action }
    catch {
        if ($_.Exception.Message -notmatch $Reason) { throw }
        return
    }
    throw "Expected validation to reject: $Reason"
}

function Compare-RefactorValues($Expected, $Actual, [string]$Label) {
    foreach ($field in $Expected.PSObject.Properties) {
        $value = $Actual.($field.Name)
        if ($null -eq $value -or $value -cne $field.Value) {
            throw "$Label $($field.Name): expected $($field.Value), received $value"
        }
    }
}

$reference = Read-RefactorReport (Join-Path $root 'docs/work-orders/reference/refactor/phase1.json')
$main = Join-Path $run 'main.log'
Assert-DiceboundLog (Join-Path $run 'unit.log') 0 '^Unit tests: [1-9]\d* checks, 0 failed, 0 runtime errors during tests, 0 orphan nodes'
Assert-DiceboundLog $main 0 'checks, 0 failed, 0 runtime errors during tests, 0 orphan nodes'
$counts = Select-String -LiteralPath $main -Pattern '(\d+) checks, 0 failed'
$architecture = Select-String -LiteralPath $main -Pattern '^Architecture: \d+ files, 0 violations'
if (@($counts).Count -ne 1 -or -not $architecture -or [int]$counts.Matches[0].Groups[1].Value -lt $reference.checks) {
    throw "Missing regression or architecture checks in $main"
}
foreach ($name in 'journeys','debug','events','shop','presentation','muted','window') {
    Assert-DiceboundLog (Join-Path $run "$name.log") 0 '^Scene smoke PASS'
}
$journeys = Select-String -LiteralPath (Join-Path $run 'journeys.log') -Pattern 'journey PASS seed=(\d+) winner=(\w+) turn=(\d+) steps=(\d+) handoffs=(\d+)'
if ($journeys.Count -ne $reference.journeys.Count) { throw 'Incomplete local journeys' }
for ($i = 0; $i -lt $journeys.Count; $i++) {
    $values = $journeys[$i].Matches[0].Groups
    $actual = @{seed=$values[1].Value; winner=$values[2].Value; turn=$values[3].Value; steps=$values[4].Value; handoffs=$values[5].Value}
    Compare-RefactorValues $reference.journeys[$i] $actual "Journey $i"
}

$multi = Read-RefactorReport (Join-Path $run 'multiplayer/simulation.json')
Compare-RefactorValues $reference.versions $multi.versions 'Handshake'
Compare-RefactorValues $reference.timeouts $multi.timeouts 'Disconnect matrix'
if ($multi.games.Count -ne $reference.games.Count -or $multi.hostChecks -lt $reference.hostChecks -or
    $multi.runtimeErrors -ne 0 -or $multi.orphanNodes -ne 0) { throw 'Incomplete multiplayer run' }
foreach ($game in $reference.games) {
    $id = "game-$($game.seats)-$($game.seed)"
    $played = @($multi.games | Where-Object { $_.seed -eq $game.seed -and $_.seats -eq $game.seats })
    if ($played.Count -ne 1 -or -not $played[0].roomClosed -or $played[0].finishOrder.Count -ne $game.seats -or -not $played[0].replayMatches) {
        throw "Missing replay or final standings: $id"
    }
    $trace = Join-Path $run "multiplayer/$id.jsonl"
    $digest = (Get-FileHash -Algorithm SHA256 -LiteralPath $trace).Hash
    if ($digest -ne $game.sha256 -and $BaselineDirectory) {
        $previous = Get-Content -LiteralPath (Join-Path $BaselineDirectory "multiplayer/$id.jsonl") -Encoding UTF8
        $current = Get-Content -LiteralPath $trace -Encoding UTF8
        for ($i = 0; $i -lt [Math]::Max($previous.Count, $current.Count); $i++) {
            if ($previous[$i] -cne $current[$i]) { throw "$id first differs at JSONL line $($i + 1)" }
        }
    }
    $played[0] | Add-Member -NotePropertyName sha256 -NotePropertyValue $digest.ToLowerInvariant()
    Compare-RefactorValues $game $played[0] $id
}
Write-Host "Verified local journeys and multiplayer traces against $($reference.commit)"

foreach ($name in 'multiplayer','isolation') {
    $copy = Read-RefactorReport (Join-Path $run "$name/copy.json")
    Compare-DiceboundFiles $copy.selected $copy.copied $name
    Assert-DiceboundFiles $name $copy.copied
}
$probe = Read-RefactorReport (Join-Path $run 'isolation/report.json')
$shaders = @(Get-ChildItem -LiteralPath (Join-Path $project 'shaders') -File -Filter '*.gdshader' |
    ForEach-Object { $_.BaseName })
foreach ($key in 'debug','release','release-dev-tools','release-with-scripts','release-with-scripts-dev-tools') {
    if (-not $probe.$key.local -or ($key -eq 'debug' -and -not $probe.$key.open) -or
        ($key -ne 'debug' -and -not $probe.$key.locked)) { throw "Failed isolation probe: $key" }
    Compare-DiceboundFiles $shaders $probe.$key.shaders "$key loaded shaders"
}

foreach ($target in 'LinuxServer','WindowsServer','WindowsClient') {
    $prefix = Join-Path $run "packages/Dicebound-$target-x64"
    $profileName = if ($target -eq 'WindowsClient') { 'Client' } else { 'Server' }
    $copy = Read-RefactorReport "$prefix.copy.json"
    $pack = Read-RefactorReport "$prefix.inventory.json"
    Compare-DiceboundFiles $copy.selected $copy.copied $target
    Assert-DiceboundFiles $profileName $copy.copied
    Assert-DiceboundPack $profileName $copy.copied $pack $project
    # Derive coverage from the source tree independently of the exporter's file selection.
    $roots = @('scripts/shared', "scripts/$($profileName.ToLowerInvariant())")
    if ($profileName -eq 'Client') { $roots += 'shaders' }
    $scripts = foreach ($folder in $roots) {
        Get-ChildItem -LiteralPath (Join-Path $project $folder) -Recurse -File |
            Where-Object { $_.Extension -in '.gd','.gdshader' } |
            ForEach-Object { $_.FullName.Substring($project.Length + 1).Replace('\','/') }
    }
    Compare-DiceboundFiles $scripts @($pack.resources | Where-Object { $_ -cmatch '^(scripts/|shaders/)' }) "$target scripts and shaders"
    if ($profileName -eq 'Client') {
        $clientCopy = $copy
        $clientPack = $pack
        Assert-DiceboundFiles Client ($copy.copied + 'scripts/client/app/example.gd')
        Test-ExpectedFailure 'Forbidden file' { Assert-DiceboundFiles Client ($copy.copied + 'scripts/server/room_host.gd') }
    } else {
        Test-ExpectedFailure 'Forbidden file' { Assert-DiceboundFiles Server ($copy.copied + 'assets/preview.png') }
        Test-ExpectedFailure 'Forbidden file' { Assert-DiceboundFiles Server ($copy.copied + 'shaders/board_shade.gdshader') }
        Test-ExpectedFailure 'Forbidden file' { Assert-DiceboundFiles Server ($copy.copied + 'scripts/client/session/local_host.gd') }
        Test-ExpectedFailure 'Forbidden physical' {
            $invalid = $pack.PSObject.Copy()
            $invalid.files = $pack.files + 'scripts/client/net/game_client.gdc'
            Assert-DiceboundPack Server $copy.copied $invalid $project
        }
    }
    $archive = if ($target -eq 'LinuxServer') { "$prefix.tar.gz" } else { "$prefix.zip" }
    $hash = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
    $expected = (Get-Content -LiteralPath "$archive.sha256" -Raw).Trim().Split(' ')[0]
    if ($hash -ne $expected) { throw "Archive checksum mismatch: $target" }
    Write-Host "Verified $target $($pack.resources.Count) resources, SHA256 $hash"
}

# Exercise failures on arrays and strings only, never alter the packaged files.
$copy = $clientCopy
$pack = $clientPack
Test-ExpectedFailure 'Missing required file' {
    Assert-DiceboundFiles Client @($copy.copied | Where-Object { $_ -ne 'shaders/board_shade.gdshader' })
}
Test-ExpectedFailure 'Forbidden file' { Assert-DiceboundFiles Client ($copy.copied + 'tests/unexpected.gd') }
Test-ExpectedFailure 'Forbidden file' { Assert-DiceboundFiles Client ($copy.copied + 'scripts/debug/tool.gd') }
Test-ExpectedFailure 'Unclassified project file' { Assert-DiceboundFiles Client ($copy.copied + 'scripts/unassigned/example.gd') }
Test-ExpectedFailure 'Shader outside' { Assert-DiceboundFiles Client ($copy.copied + 'scripts/client/misplaced.gdshader') }
Test-ExpectedFailure 'Unexpected key' { Assert-DiceboundFiles Client ($copy.copied + 'assets/private.key') }
Test-ExpectedFailure 'File mismatch' { Compare-DiceboundFiles $copy.selected ($copy.copied + 'extra.gd') 'copy' }
Test-ExpectedFailure 'Forbidden physical' {
    $invalid = $pack.PSObject.Copy()
    $invalid.files = $pack.files + 'scripts/server/server_main.gdc'
    Assert-DiceboundPack Client $copy.copied $invalid $project
}
Test-ExpectedFailure 'Wrong startup' {
    $invalid = $pack.PSObject.Copy()
    $invalid.mainScene = 'res://scenes/room_server.tscn'
    Assert-DiceboundPack Client $copy.copied $invalid $project
}
Test-ExpectedFailure 'Expected one GameClient' { Add-DiceboundExportProbe '[autoload]' }
Test-ExpectedFailure 'missing success marker' { Assert-DiceboundLog $main 0 '^Missing result$' }

$docs = @('README.md','godot/README.md') + @(Get-ChildItem -LiteralPath (Join-Path $root 'docs') -Recurse -File -Filter '*.md' |
    ForEach-Object { $_.FullName.Substring($root.Length + 1) })
foreach ($doc in $docs) {
    $path = Join-Path $root $doc
    $text = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    foreach ($link in [regex]::Matches($text, '\]\(([^?#)]+)')) {
        $relative = $link.Groups[1].Value
        if ($relative -match '^\w+:') { continue }
        $file = Join-Path (Split-Path -Parent $path) ([Uri]::UnescapeDataString($relative))
        if (-not (Test-Path -LiteralPath $file)) { throw "$doc has a broken link: $relative" }
    }
}
Write-Output "Refactor checks PASS. Reports: $run"
