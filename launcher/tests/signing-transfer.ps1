#Requires -Version 7.2
# Use only disposable keys and a disposable public pin. Never open the publisher's store.
$ErrorActionPreference = 'Stop'
if ($env:DICEBOUND_SIGNING_KEY -or $env:GITHUB_ACTIONS) { throw 'Run locally without signing environment variables.' }
$original = $env:LOCALAPPDATA
$root = Join-Path ([IO.Path]::GetTempPath()) ('dicebound-restore-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $root
function New-TransferTestPassword {
    $password = [securestring]::new()
    foreach ($n in [Security.Cryptography.RandomNumberGenerator]::GetBytes(24)) {
        $password.AppendChar([char](0x4e00 + $n))
    }
    $password.MakeReadOnly()
    return $password
}
function Assert-Transfer([bool]$Condition, [string]$Label) {
    if (!$Condition) { throw "FAIL $Label" }
    Write-Output "PASS $Label"
}
function Assert-Rejected([scriptblock]$Action, [string]$Label) {
    $failed = $false
    try { $null = & $Action } catch { $failed = $true }
    Assert-Transfer $failed $Label
}

$pass = New-TransferTestPassword
$wrong = New-TransferTestPassword
try {
    $env:LOCALAPPDATA = Join-Path $root 'old'
    foreach ($name in 'signing.ps1','key-transfer.ps1','PortableKey.cs','export-signing-key.ps1','import-signing-key.ps1') {
        Copy-Item -LiteralPath "$PSScriptRoot/../tools/$name" -Destination $root
    }
    . "$root/signing.ps1"
    $first = Get-DiceboundSigner -Initialize
    try {
        $pin = Get-DiceboundKeyFingerprint $first
        [IO.File]::WriteAllText("$root/test-channel.sha256", $pin)
        $challenge = [Security.Cryptography.RandomNumberGenerator]::GetBytes(32)
        $signature = $first.SignData($challenge, [Security.Cryptography.HashAlgorithmName]::SHA256,
            [Security.Cryptography.RSASignaturePadding]::Pkcs1)
    } finally { $first.Dispose() }

    $backup = Join-Path $root 'test.p8'
    $export = & "$root/export-signing-key.ps1" -Path $backup -Password $pass
    Assert-Transfer ($export.PublicKeySHA256 -ceq $pin) 'export and round trip'
    Assert-Rejected { & "$root/export-signing-key.ps1" -Path $backup -Password $pass } 'no backup overwrite'
    $env:LOCALAPPDATA = Join-Path $root 'new'
    $target = Get-DiceboundSigningPath
    $verify = & "$root/import-signing-key.ps1" -Path $backup -Password $pass -CheckOnly
    Assert-Transfer ($verify.Status -eq 'Verified' -and !(Test-Path $target)) 'verify without installing'
    Assert-Rejected { & "$root/import-signing-key.ps1" -Path $backup -Password $wrong } 'wrong password'
    $bad = [IO.File]::ReadAllBytes($backup) + [byte]1
    [IO.File]::WriteAllBytes("$root/invalid.p8", $bad)
    Assert-Rejected { & "$root/import-signing-key.ps1" -Path "$root/invalid.p8" -Password $pass } 'trailing data'
    [IO.File]::WriteAllText("$root/test-channel.sha256", ('0' * 64))
    Assert-Rejected { & "$root/import-signing-key.ps1" -Path $backup -Password $pass } 'wrong publisher'
    Assert-Transfer (!(Test-Path $target)) 'negative cases did not install anything'
    [IO.File]::WriteAllText("$root/test-channel.sha256", $pin)
    $result = & "$root/import-signing-key.ps1" -Path $backup -Password $pass
    Assert-Transfer ($result.Status -eq 'Installed' -and $result.PublicKeySHA256 -ceq $pin) 'new local store'
    $second = Get-DiceboundSigner
    try {
        Assert-Transfer ($second.VerifyData($challenge, $signature, [Security.Cryptography.HashAlgorithmName]::SHA256,
            [Security.Cryptography.RSASignaturePadding]::Pkcs1)) 'original signature verified'
    } finally { $second.Dispose() }
    $digest = (Get-FileHash -LiteralPath $target).Hash
    $result = & "$root/import-signing-key.ps1" -Path $backup -Password $pass
    Assert-Transfer ($result.Status -eq 'AlreadyInstalled' -and (Get-FileHash $target).Hash -ceq $digest) 'idempotent restore'
    $env:LOCALAPPDATA = Join-Path $root 'other'
    $other = Get-DiceboundSigner -Initialize
    $other.Dispose()
    $target = Get-DiceboundSigningPath
    $digest = (Get-FileHash -LiteralPath $target).Hash
    Assert-Rejected { & "$root/import-signing-key.ps1" -Path $backup -Password $pass } 'existing different key'
    Assert-Transfer ((Get-FileHash -LiteralPath $target).Hash -ceq $digest) 'existing key unchanged'
} finally {
    $env:LOCALAPPDATA = $original
    $pass.Dispose()
    $wrong.Dispose()
    $absolute = (Resolve-Path -LiteralPath $root).Path
    if ((Split-Path $absolute -Parent) -eq [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetTempPath()) -and
        (Split-Path $absolute -Leaf) -cmatch '^dicebound-restore-[0-9a-f]{32}$') {
        Remove-Item -LiteralPath $absolute -Recurse -Force
    }
}
