# PowerShell installer for AniRelay on Windows
# 1. Deploys your own US relay to Vercel
# 2. Patches ani-cli to use the Vercel relay
# 3. Creates CMD and Bash wrapper shims

$ErrorActionPreference = "Continue"

$repoDir = $PSScriptRoot
$binDir = Join-Path $repoDir "bin"
$relayDir = Join-Path $repoDir "relay"

# Detect target directory for shims
$scoopDir = if ($env:SCOOP) { $env:SCOOP } else { Join-Path $env:USERPROFILE "scoop" }
$shimsDir = Join-Path $scoopDir "shims"

if (Test-Path $shimsDir) {
    $targetDir = $shimsDir
    $isScoop = $true
} else {
    $targetDir = $binDir
    $isScoop = $false
}

$cmdShimPath = Join-Path $targetDir "ani-cli-relay.cmd"
$bashShimPath = Join-Path $targetDir "ani-cli-relay"

Write-Host "==> Checking dependencies..." -ForegroundColor Cyan
$vercelCmd = Get-Command vercel -ErrorAction SilentlyContinue
if (-not $vercelCmd) {
    Write-Error "Need the Vercel CLI. Please install it, or make sure it's on your PATH."
    exit 1
}

# Verify vercel login status
Write-Host "==> Checking Vercel login status..." -ForegroundColor Cyan
$whoami = & vercel whoami 2>$null
if ($LASTEXITCODE -ne 0) {
    Write-Error "Not logged in to Vercel. Please run 'vercel login' first."
    exit 1
}
Write-Host "Logged in as: $whoami" -ForegroundColor Green

# Deploy to Vercel
Write-Host "==> Deploying your relay to Vercel (US region)..." -ForegroundColor Cyan
Push-Location $relayDir
try {
    $deployOut = cmd.exe /c "vercel deploy --prod --yes 2>&1" | Out-String
}
finally {
    Pop-Location
}

# Extract relay host URL
$matches = [regex]::Matches($deployOut, 'https://[a-zA-Z0-9.-]+\.vercel\.app')
if ($matches.Count -gt 0) {
    $relayUrl = $matches[$matches.Count - 1].Value
    $relayHost = $relayUrl.Replace("https://", "")
} else {
    Write-Host "Deployment output was:" -ForegroundColor Gray
    Write-Host $deployOut
    Write-Error "Could not detect the deployed relay URL from Vercel output."
    exit 1
}

Write-Host "==> Relay successfully deployed at: https://$relayHost" -ForegroundColor Green

# Sanity check if relay responds
Write-Host "==> Verifying relay connectivity..." -ForegroundColor Cyan
if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
    $code = & curl.exe -s -o /dev/null -w "%{http_code}" --max-time 15 "https://$relayHost/a/api"
    Write-Host "Relay returned HTTP status: $code" -ForegroundColor Green
} else {
    Write-Host "curl.exe not found, skipping sanity check." -ForegroundColor Yellow
}

# Patch ani-cli and save to bin
Write-Host "==> Installing patched ani-cli..." -ForegroundColor Cyan
if (-not (Test-Path $binDir)) {
    $null = New-Item -ItemType Directory -Path $binDir
}

$originalPath = Join-Path $repoDir "ani-cli"
$patchedPath = Join-Path $binDir "ani-cli"

$content = [System.IO.File]::ReadAllText($originalPath)
$content = $content -replace '__RELAY_HOST__', $relayHost
$content = $content -replace "`r`n", "`n" # Critical: enforce Unix LF line endings for bash compatibility

$utf8WithoutBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($patchedPath, $content, $utf8WithoutBom)
Write-Host "Saved patched script to: $patchedPath" -ForegroundColor Green

# Create CMD wrapper shim
Write-Host "==> Creating CMD wrapper shim at: $cmdShimPath" -ForegroundColor Cyan
$cmdWrapper = @'
@rem {0}
@echo off
bash -c "command -v wslpath >/dev/null"
if %errorlevel% equ 0 (
  bash "$(wslpath -u '{0}')"  %*
) else (
  set args= %*
  setlocal enabledelayedexpansion
  if not "!args!"=="" set args=!args:"=""!
  bash -c "$(cygpath -u '{0}') !args!"
)
'@ -f $patchedPath

[System.IO.File]::WriteAllText($cmdShimPath, $cmdWrapper, $utf8WithoutBom)
Write-Host "Created CMD wrapper shim successfully." -ForegroundColor Green

# Create Bash wrapper shim
Write-Host "==> Creating Bash wrapper shim at: $bashShimPath" -ForegroundColor Cyan
$bashWrapper = @'
#!/bin/sh
# {0}
if [ $WSL_INTEROP ]
then
  "$(wslpath -u '{0}')"  "$@"
else
  "$(cygpath -u '{0}')"  "$@"
fi
'@ -f $patchedPath

[System.IO.File]::WriteAllText($bashShimPath, $bashWrapper, $utf8WithoutBom)
Write-Host "Created Bash wrapper shim successfully." -ForegroundColor Green

Write-Host "`n==> Installation Complete!" -ForegroundColor Green
if ($isScoop) {
    Write-Host "Since Scoop was detected, the commands are now available globally in Git Bash." -ForegroundColor Green
    Write-Host "Open Git Bash and run: ani-cli-relay <anime_name>" -ForegroundColor Cyan
} else {
    Write-Host "Scoop was not detected. The wrapper scripts are created in: $binDir" -ForegroundColor Yellow
    Write-Host "To run globally, add the following directory to your system/user PATH:" -ForegroundColor Yellow
    Write-Host "    $binDir" -ForegroundColor Cyan
    Write-Host "Then, open a new Git Bash window and run: ani-cli-relay <anime_name>" -ForegroundColor Cyan
}
