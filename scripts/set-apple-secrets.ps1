# Puts the App Store Connect API key and team details into this repo's GitHub Actions secrets,
# so the "testflight" job in .github/workflows/apple.yml can sign and upload. Run it yourself:
#   pwsh scripts/set-apple-secrets.ps1
# Values go straight from this prompt to GitHub (gh secret set); nothing is written to disk or the repo.
$ErrorActionPreference = 'Stop'
$repo = '7Yearsss/watch-buddy'

gh auth status *> $null
if ($LASTEXITCODE -ne 0) { throw 'Run "gh auth login" first.' }

$p8 = (Read-Host 'Path to the AuthKey_XXXXXXXXXX.p8 file').Trim('"', ' ')
if (-not (Test-Path $p8)) { throw "Not found: $p8" }

# The Key ID is in the file name (AuthKey_<KeyID>.p8); confirm or type it.
$guess = if ((Split-Path $p8 -Leaf) -match '^AuthKey_([A-Z0-9]{10})\.p8$') { $Matches[1] } else { '' }
$keyId = Read-Host "Key ID [$guess]"
if (-not $keyId) { $keyId = $guess }
$issuer = Read-Host 'Issuer ID (UUID shown above the keys list)'
$team = Read-Host 'Team ID (10 characters, developer.apple.com → Membership)'
$prefix = Read-Host 'Bundle ID of the iPhone app (e.g. com.yourname.pulseling)'

if ($keyId -notmatch '^[A-Z0-9]{10}$') { throw "Key ID looks wrong: $keyId" }
if ($issuer -notmatch '^[0-9a-fA-F-]{36}$') { throw "Issuer ID looks wrong: $issuer" }
if ($team -notmatch '^[A-Z0-9]{10}$') { throw "Team ID looks wrong: $team" }
if ($prefix -notmatch '^[A-Za-z0-9.-]+$') { throw "Bundle ID looks wrong: $prefix" }

$b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path $p8)))

function Set-RepoSecret($name, $value) {
    $value | gh secret set $name --repo $repo
    if ($LASTEXITCODE -ne 0) { throw "Failed to set $name" }
    Write-Host "  set $name"
}
Set-RepoSecret ASC_KEY_ID $keyId
Set-RepoSecret ASC_ISSUER_ID $issuer
Set-RepoSecret ASC_KEY_P8_BASE64 $b64
Set-RepoSecret APPLE_TEAM_ID $team
Set-RepoSecret BUNDLE_PREFIX $prefix

Write-Host "`nDone. Keep the .p8 somewhere safe outside the repo (Apple lets you download it only once)."
gh secret list --repo $repo
