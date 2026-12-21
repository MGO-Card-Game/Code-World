#Requires -Version 7.2
# Invoked explicitly by the publisher. Never print the secret or pass it via argv.
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/signing.ps1"
if ($env:DICEBOUND_SIGNING_KEY -or $env:GITHUB_ACTIONS) { throw 'Register only the local Windows key.' }
$repo = 'MGO-Card-Game/Code-World'
$api = "repos/$repo/environments/launcher-test"
$environment = gh api $api | ConvertFrom-Json
if ($LASTEXITCODE -or !$environment.deployment_branch_policy.custom_branch_policies) {
    throw 'Configure launcher-test with a custom deployment policy first.'
}
$rules = gh api "$api/deployment-branch-policies" | ConvertFrom-Json
if ($LASTEXITCODE -or $rules.total_count -ne 1 -or $rules.branch_policies[0].name -cne 'main' -or
    $rules.branch_policies[0].type -cne 'branch') { throw 'Only the main branch may use launcher-test.' }
$names = gh secret list --repo $repo --env launcher-test --json name --jq '.[].name'
if ($LASTEXITCODE -or $names -contains 'DICEBOUND_SIGNING_KEY') { throw 'Cannot confirm the environment secret is absent. No change made.' }
$signer = Get-DiceboundSigner
try {
    Assert-DiceboundChannelKey $signer
    [Convert]::ToBase64String($signer.ExportCspBlob($true)) |
        gh secret set DICEBOUND_SIGNING_KEY --repo $repo --env launcher-test
    if ($LASTEXITCODE) { throw 'Unable to register signing key' }
    gh api "$api/secrets/DICEBOUND_SIGNING_KEY" --jq '{name,created_at,updated_at}'
    if ($LASTEXITCODE) { throw 'Unable to verify secret metadata' }
} finally { $signer.Dispose() }
