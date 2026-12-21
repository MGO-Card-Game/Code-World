#Requires -Version 7.2
[CmdletBinding()]
param(
    [string]$Path = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) ("Dicebound Backups/dicebound-test-{0}.p8" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))),
    [securestring]$Password
)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/key-transfer.ps1"
$Path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
if ([IO.Path]::GetExtension($Path) -ne '.p8') { throw '请选择 .p8 文件。' }
if (Test-Path -LiteralPath $Path) { throw '备份文件已存在，请选择一个新文件名。' }
$prompt = $null -eq $Password
$signer = Get-DiceboundSigner
try {
    Assert-DiceboundChannelKey $signer
    if ($prompt) { $Password = Read-DiceboundBackupPassword -Path $Path -Confirm }
    $encrypted = [Dicebound.Tools.PortableKey]::Export($signer, $Password)
    $restored = Open-DiceboundBackup $encrypted $Password
    $restored.Dispose()
    Write-DiceboundNewFile $Path $encrypted
    if ((Get-FileHash -LiteralPath $Path).Hash -ne [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($encrypted))) {
        throw '备份文件写入后校验失败。'
    }
    [pscustomobject]@{ File = $Path; PublicKeySHA256 = Get-DiceboundKeyFingerprint $signer }
} finally {
    $signer.Dispose()
    if ($prompt -and $null -ne $Password) { $Password.Dispose() }
}
