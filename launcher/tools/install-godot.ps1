#Requires -Version 7.2
# Official 4.7.2 SHA512-SUMS.txt. Download only on a disposable Windows runner.
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference = 'Stop'
$dir = (New-Item -ItemType Directory -Path $Directory -Force).FullName
$base = 'https://github.com/godotengine/godot/releases/download/4.7.2-stable'
function Receive-DiceboundDependency([string]$Url,[string]$Name,[string]$Hash) {
    $file = Join-Path $dir $Name
    & curl.exe -fsSL --retry 3 --output $file $Url
    if ($LASTEXITCODE) { throw "Download failed for $Name" }
    $algorithm = if ($Hash.Length -eq 128) { 'SHA512' } else { 'SHA256' }
    if ((Get-FileHash -LiteralPath $file -Algorithm $algorithm).Hash -ne $Hash) { throw "Checksum failure for $Name" }
}
Receive-DiceboundDependency "$base/Godot_v4.7.2-stable_win64.exe.zip" editor.zip '83decd58fdf67b9d657958a1ae6bf1929c20785315a81effe245874cdc57acb709bf868e00778a96984338c1b29dafdb453c6847747694621c6ecf5da2259993'
Receive-DiceboundDependency "$base/Godot_v4.7.2-stable_export_templates.tpz" templates.zip 'ca4d71c4d7b81dfc15d1a98baa07534aa95b03fdda78a0075b06672e1648d2e5f40980c9adc28d23e1b92e732ee7bf3461997aa804af74ec2fcd7a93ccb84079'
Expand-Archive -LiteralPath "$dir/editor.zip" -DestinationPath $dir -Force
$src = 'https://raw.githubusercontent.com/godotengine/godot/4.7.2-stable'
Receive-DiceboundDependency "$src/LICENSE.txt" LICENSE.txt 'B0435E3B3E4E55238F05F4B306F30524A1B2E20147810D436EAA554FA6855C80'
Receive-DiceboundDependency "$src/COPYRIGHT.txt" COPYRIGHT.txt 'CB1980C88089573BCACD7221D777C689BB8BBD778799F24C27FCA0FE5F774D6D'
New-Item -ItemType File -Path "$dir/._sc_" -Force | Out-Null
$templates = New-Item -ItemType Directory -Path "$dir/editor_data/export_templates/4.7.2.stable" -Force
$zip = [IO.Compression.ZipFile]::OpenRead("$dir/templates.zip")
try {
    foreach ($file in 'windows_release_x86_64.exe','windows_debug_x86_64.exe','icudt_godot.dat','version.txt') {
        $entry = $zip.GetEntry("templates/$file")
        if (!$entry) { throw "Missing Godot export template $file" }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $templates.FullName $file), $true)
    }
} finally { $zip.Dispose() }
$env:GODOT_BIN = Join-Path $dir 'Godot_v4.7.2-stable_win64.exe'
if (!(Test-Path -LiteralPath $env:GODOT_BIN)) { throw 'Missing Godot editor' }
