#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Path,
    [securestring]$Password,
    [switch]$CheckOnly
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/key-transfer.ps1"
$file = Get-Item -LiteralPath $Path
if ($file.PSIsContainer -or $file.Length -gt 65536 -or $file.Length -eq 0) { throw '无效的签名密钥备份。' }
$prompt = $null -eq $Password
try {
    if ($prompt) { $Password = Read-DiceboundBackupPassword -Path $file.FullName }
    $restored = Open-DiceboundBackup ([IO.File]::ReadAllBytes($file.FullName)) $Password
} finally {
    if ($prompt -and $null -ne $Password) { $Password.Dispose() }
}
try {
    $action = 'Verified'
    if (!$CheckOnly) {
        if (Test-Path -LiteralPath (Get-DiceboundSigningPath)) {
            $action = 'AlreadyInstalled'
        } else {
            Save-DiceboundLocalSigner $restored
            $action = 'Installed'
        }
        $local = Get-DiceboundSigner
        try { Assert-DiceboundChannelKey $local }
        finally { $local.Dispose() }
    }
    [pscustomobject]@{ Status = $action; PublicKeySHA256 = Get-DiceboundKeyFingerprint $restored }
} finally { $restored.Dispose() }
