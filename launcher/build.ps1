#Requires -Version 7.2
[CmdletBinding()]
param(
    [string]$ClientZip,
    [string]$OutputDirectory,
    [ValidatePattern('^(0|[1-9][0-9]{0,4})(\.(0|[1-9][0-9]{0,4})){2}$')]
    [string]$Version = '0.0.0',
    [string]$Notes = '本机双人可直接游玩。联机前请查看房间服版本提示。',
    [switch]$InitializeKey,
    [switch]$TemporaryKey,
    [switch]$Test,
    [switch]$Bundle
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. "$PSScriptRoot/tools/signing.ps1"
. "$PSScriptRoot/tools/icon.ps1"
$root = Split-Path $PSScriptRoot
if (!$OutputDirectory) { $OutputDirectory = Join-Path $root 'builds/launcher' }
$out = (New-Item -ItemType Directory -Path $OutputDirectory -Force).FullName
if (!$ClientZip) {
    & "$root/scripts/build/build-room.ps1" -Target WindowsClient -OutputDirectory "$out/export"
    $ClientZip = "$out/export/Dicebound-WindowsClient-x64.zip"
}
$ClientZip = (Resolve-Path -LiteralPath $ClientZip).Path
$work = (New-Item -ItemType Directory -Path (Join-Path $out ('.work/' + [guid]::NewGuid().ToString('N')))).FullName
if ($Notes.Length -gt 2000) { throw 'Notes must not exceed 2000 characters' }
$commit = git -C $root rev-parse HEAD
if ($LASTEXITCODE) { throw 'Cannot identify source commit' }
$archiveHash = (Get-FileHash -LiteralPath $ClientZip).Hash.ToLowerInvariant()
if ((Get-Content -LiteralPath "$ClientZip.sha256" -Raw).Trim() -cne "$archiveHash  $(Split-Path $ClientZip -Leaf)") {
    throw 'Client ZIP checksum mismatch'
}
$inventory = Get-Content -Raw -LiteralPath ($ClientZip -replace '\.zip$', '.inventory.json') | ConvertFrom-Json
function Get-TextHash([string]$Text) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text))).ToLowerInvariant()
}
function Get-Asset([string]$Path) {
    @{ Size = (Get-Item -LiteralPath $Path).Length; Sha256 = (Get-FileHash -LiteralPath $Path).Hash.ToLowerInvariant() }
}
$hashes = foreach ($name in 'rules_data.json','content_catalog.json','room_server.pem') {
    $path = Join-Path $root "godot/data/$name"
    if ((Get-FileHash $path).Hash -ne $inventory.hashes."data/$name") { throw "Exported data does not match $name" }
    if ($name -ne 'room_server.pem') { Get-TextHash ([IO.File]::ReadAllText($path).Replace("`r`n","`n")) }
}
$protocol = [regex]::Match([IO.File]::ReadAllText("$root/godot/scripts/shared/net/room_protocol.gd"), '(?m)^const VERSION := (\d+)')
$endpoint = [regex]::Match([IO.File]::ReadAllText("$root/godot/project.godot"), 'dicebound/pinned_url="(wss://[^"]+)"')
if (!$protocol.Success -or !$endpoint.Success) { throw 'Cannot determine game protocol or room endpoint' }
[IO.File]::WriteAllText("$work/endpoint", $endpoint.Groups[1].Value)
Expand-Archive -LiteralPath $ClientZip -DestinationPath "$work/client"
$files = [ordered]@{}
foreach ($file in Get-ChildItem "$work/client" -Recurse -File | Sort-Object FullName) {
    $name = [IO.Path]::GetRelativePath("$work/client", $file.FullName).Replace('\','/')
    $files[$name] = Get-Asset $file.FullName
}
foreach ($name in 'Dicebound.exe','Dicebound.pck','Godot-COPYRIGHT.txt','Godot-LICENSE.txt','OFL.txt') {
    if (!$files.Contains($name)) { throw "Missing $name" }
}
Move-Item -LiteralPath "$work/client/Dicebound.pck" -Destination "$work/Dicebound.pck"
[IO.Compression.ZipFile]::CreateFromDirectory("$work/client", "$work/runtime.zip")
$manifest = [ordered]@{
    Product = 'dicebound-test-win64-v1'
    Version = $Version
    Commit = $commit
    Notes = $Notes
    Protocol = [int]$protocol.Groups[1].Value
    Content = Get-TextHash ($hashes -join '')
    Runtime = Get-Asset "$work/runtime.zip"
    Files = $files
}
$signer = Get-DiceboundSigner -Initialize:$InitializeKey -Temporary:$TemporaryKey
try {
    [IO.File]::WriteAllBytes("$work/public.bin", $signer.ExportCspBlob($false))
    $data = [Text.Encoding]::UTF8.GetBytes(($manifest | ConvertTo-Json -Depth 6 -Compress))
    $signature = $signer.SignData($data, [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
    $envelope = @{ payload = [Convert]::ToBase64String($data); signature = [Convert]::ToBase64String($signature) }
    [IO.File]::WriteAllText("$work/channel.json", ($envelope | ConvertTo-Json -Compress))
} finally { $signer.Dispose() }
# The launcher tests and the exported game must never inherit CI signing material.
if ($env:GITHUB_ACTIONS) { Remove-Item Env:DICEBOUND_SIGNING_KEY -ErrorAction SilentlyContinue }
New-DiceboundIcon $work

$framework = "$env:WINDIR/Microsoft.NET/Framework64/v4.0.30319"
$compile = @('/nologo','/platform:x64','/optimize+','/codepage:65001','/warnaserror+',
    '/r:System.IO.Compression.dll','/r:System.IO.Compression.FileSystem.dll','/r:System.Net.Http.dll',
    '/r:System.Web.Extensions.dll','/r:System.Xaml.dll',"/lib:$framework/WPF",
    '/r:WindowsBase.dll','/r:PresentationCore.dll','/r:PresentationFramework.dll',
    "/win32icon:$work/die.ico","/resource:$work/die.png,die.png",
    "/resource:$work/public.bin,public.bin","/resource:$work/endpoint,endpoint",
    "/resource:$root/godot/data/room_server.pem,room.pem","/resource:$PSScriptRoot/src/Window.xaml,Window.xaml")
foreach ($asset in 'summit-camp.png','camp-travelers.png','campfire.png') {
    $compile += "/resource:$root/godot/assets/lobby/$asset,$asset"
}
$compile += (Get-ChildItem "$PSScriptRoot/src/*.cs").FullName
function Build-Launcher([string]$Name, [string[]]$Options) {
    & "$framework/csc.exe" "/out:$work/$Name" @Options @compile
    if ($LASTEXITCODE) { throw "Compilation failed for $Name" }
}
Build-Launcher 'DiceboundLauncher.exe' @('/target:winexe')
$products = @('channel.json','DiceboundLauncher.exe','runtime.zip','Dicebound.pck')
$embedded = @("/resource:$work/channel.json,channel.json","/resource:$work/Dicebound.pck,Dicebound.pck","/resource:$work/runtime.zip,runtime.zip")
if ($Bundle) {
    Build-Launcher 'DiceboundStarter.exe' (@('/target:winexe') + $embedded)
    $products += 'DiceboundStarter.exe'
}
if ($Test) {
    Build-Launcher 'LauncherTests.exe' (@('/target:exe','/main:Dicebound.Tests',"$PSScriptRoot\tests\Tests.cs") + $embedded)
    & "$work/LauncherTests.exe" $work
    if ($LASTEXITCODE) { throw 'Launcher tests failed' }
    Copy-Item -LiteralPath "$work/preview.png" -Destination $out -Force
}
foreach ($name in $products) { Copy-Item -LiteralPath "$work/$name" -Destination $out -Force }
Write-Host "Dicebound v$Version -> $out (public key SHA256 $((Get-FileHash "$work/public.bin").Hash))"
# Only the new GUID directory belongs to this run.
$parent = [IO.Path]::GetFullPath((Join-Path $out '.work'))
if ((Split-Path -Parent $work) -eq $parent -and (Split-Path -Leaf $work) -cmatch '^[a-f0-9]{32}$') {
    Remove-Item -LiteralPath $work -Recurse -Force
}
