# Publish immutable version-specific URLs first. Only then switch the test channel.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
if ($env:GITHUB_REPOSITORY -cne 'MGO-Card-Game/Code-World' -or $env:GITHUB_REF -cne 'refs/heads/main') {
    throw 'Publish from Code-World main only'
}
function Invoke-DiceboundGh {
    & gh @args
    if ($LASTEXITCODE) { throw "GitHub CLI failed ($LASTEXITCODE)" }
}
function Read-DiceboundChannel([string]$Path) {
    $envelope = Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json
    [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($envelope.payload)) | ConvertFrom-Json
}
$channel = 'dicebound-test'
$manifest = Read-DiceboundChannel "$Directory/channel.json"
$version = [version]$manifest.Version
if ($version -le [version]'0.0.0' -or $manifest.Commit -cne $env:GITHUB_SHA) { throw 'Invalid version or revision' }
$tag = "$channel-v$version"
$tags = @(Invoke-DiceboundGh release list --limit 1000 --json tagName --jq '.[].tagName')
if ($tags -contains $tag) { throw "Already published $tag. Choose a new version." }
if ($tags -contains $channel) {
    $old = Join-Path $Directory 'previous.json'
    Invoke-DiceboundGh release download $channel --pattern channel.json --output $old
    if ($version -le [version](Read-DiceboundChannel $old).Version) { throw 'Choose a higher test version' }
}
$notes = Join-Path $Directory 'release-notes.txt'
[IO.File]::WriteAllText($notes, $manifest.Notes)
$assets = @('DiceboundLauncher.exe','runtime.zip','Dicebound.pck','channel.json') |
    ForEach-Object { (Resolve-Path -LiteralPath (Join-Path $Directory $_)).Path }
Invoke-DiceboundGh release create $tag @assets --target $env:GITHUB_SHA --prerelease --latest=false --title "骰境登峰 · 测试版 v$version" --notes-file $notes
if ($tags -contains $channel) {
    Invoke-DiceboundGh release upload $channel "$Directory/channel.json" --clobber
} else {
    Invoke-DiceboundGh release create $channel "$Directory/channel.json" --target $env:GITHUB_SHA --prerelease --latest=false --title '骰境登峰 · 测试频道' --notes '启动器使用的签名版本清单。请从带版本号的测试版下载 DiceboundLauncher.exe。'
}
