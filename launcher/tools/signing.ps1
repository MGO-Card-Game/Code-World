# Local keys are bound to this Windows user. Only the public CSP blob is embedded.
function Get-DiceboundKeyFingerprint([Security.Cryptography.RSACryptoServiceProvider]$Signer) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($Signer.ExportCspBlob($false)))
}

function Assert-DiceboundChannelKey([Security.Cryptography.RSACryptoServiceProvider]$Signer) {
    $expected = [IO.File]::ReadAllText("$PSScriptRoot/test-channel.sha256").Trim()
    if ((Get-DiceboundKeyFingerprint $Signer) -ne $expected) {
        throw 'Signing key does not match the public key in the test launchers.'
    }
}

function Get-DiceboundSigningPath {
    Join-Path $env:LOCALAPPDATA 'Dicebound\Signing\test-channel.dpapi'
}

function Write-DiceboundNewFile([string]$Path, [byte[]]$Bytes) {
    $parent = [IO.Path]::GetDirectoryName($Path)
    [void][IO.Directory]::CreateDirectory($parent)
    $temp = Join-Path $parent ('.' + [guid]::NewGuid().ToString('N') + '.tmp')
    $file = [IO.File]::Open($temp, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try {
        try {
            $file.Write($Bytes, 0, $Bytes.Length)
            $file.Flush($true)
        } finally { $file.Dispose() }
        [IO.File]::Move($temp, $Path, $false)
    } finally {
        if ([IO.File]::Exists($temp)) { Remove-Item -LiteralPath $temp }
    }
}

function Save-DiceboundLocalSigner([Security.Cryptography.RSACryptoServiceProvider]$Signer) {
    $raw = $Signer.ExportCspBlob($true)
    try {
        $wrapped = [Security.Cryptography.ProtectedData]::Protect($raw, $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
        Write-DiceboundNewFile (Get-DiceboundSigningPath) $wrapped
    } finally { [Array]::Clear($raw, 0, $raw.Length) }
}

function Get-DiceboundSigner([switch]$Initialize, [switch]$Temporary) {
    $rsa = [Security.Cryptography.RSACryptoServiceProvider]::new(3072)
    $rsa.PersistKeyInCsp = $false
    if ($Temporary) { return $rsa }
    try {
        if ($env:DICEBOUND_SIGNING_KEY) {
            $raw = [Convert]::FromBase64String($env:DICEBOUND_SIGNING_KEY)
        } else {
            if ($env:GITHUB_ACTIONS) { throw 'Missing DICEBOUND_SIGNING_KEY secret' }
            $path = Get-DiceboundSigningPath
            if (-not (Test-Path -LiteralPath $path)) {
                if (!$Initialize) { throw 'No local key. Use -InitializeKey once, or provide DICEBOUND_SIGNING_KEY.' }
                Save-DiceboundLocalSigner $rsa
            }
            $raw = [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($path), $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
        }
        try { $rsa.ImportCspBlob($raw) } finally { [Array]::Clear($raw, 0, $raw.Length) }
        if ($rsa.PublicOnly -or $rsa.KeySize -lt 2048) { throw 'Expected a private RSA signing key' }
        if ($env:GITHUB_ACTIONS) { Assert-DiceboundChannelKey $rsa }
        return $rsa
    } catch {
        $rsa.Dispose()
        throw
    }
}
