# Janus - Windows update script
# Updates a git install via git pull, or a zip install by downloading latest main.

[CmdletBinding()]
param(
    [switch]$Force,
    [switch]$SkipVerify
)

$ErrorActionPreference = "Stop"

function Write-Step([string]$Message) {
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}
function Write-Ok([string]$Message) { Write-Host "[ok] $Message" -ForegroundColor Green }
function Write-Warn([string]$Message) { Write-Host "[warn] $Message" -ForegroundColor Yellow }
function Fail([string]$Message) { Write-Host "[error] $Message" -ForegroundColor Red; exit 1 }

function Has-Command([string]$Name) {
    return $null -ne (Get-Command $Name -ErrorAction SilentlyContinue)
}

function Download-And-OverlayZip([string]$Target) {
    $url = "https://github.com/andrewherubin/Janus/archive/refs/heads/main.zip"
    $tempZip = Join-Path $env:TEMP ("Janus-update-" + [Guid]::NewGuid().ToString("N") + ".zip")
    $tempExtract = Join-Path $env:TEMP ("Janus-update-" + [Guid]::NewGuid().ToString("N"))
    try {
        Write-Step "Downloading latest Janus..."
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls11 -bor [Net.SecurityProtocolType]::Tls
        Invoke-WebRequest -Uri $url -OutFile $tempZip -UseBasicParsing
        Write-Ok "Download complete"
        if (Test-Path $tempExtract) { Remove-Item -Recurse -Force $tempExtract }
        Expand-Archive -Path $tempZip -DestinationPath $tempExtract -Force
        $dirs = @(Get-ChildItem -Path $tempExtract -Directory)
        $source = if ($dirs.Count -eq 1) { $dirs[0].FullName } else { $tempExtract }
        Write-Step "Applying update..."
        Copy-Tree $source $Target
        Write-Ok "Files updated"
    } finally {
        if (Test-Path $tempZip) { Remove-Item -Force $tempZip -ErrorAction SilentlyContinue }
        if (Test-Path $tempExtract) { Remove-Item -Recurse -Force $tempExtract -ErrorAction SilentlyContinue }
    }
}

function Copy-Tree([string]$Source, [string]$Dest) {
    if (-not (Test-Path $Dest)) { New-Item -ItemType Directory -Path $Dest | Out-Null }
    Get-ChildItem -Path $Source -Force | ForEach-Object {
        $name = $_.Name
        # Preserve local runtime/cache dirs
        if ($name -eq ".venv" -or $name -eq ".git" -or $name -eq ".godot") { return }
        if ($name -eq "tools") {
            # merge tools but preserve downloaded godot runtime
            $destTools = Join-Path $Dest "tools"
            if (-not (Test-Path $destTools)) { New-Item -ItemType Directory -Path $destTools | Out-Null }
            Get-ChildItem -Path $_.FullName -Force | ForEach-Object {
                if ($_.Name -eq "godot") { return }
                $t = Join-Path $destTools $_.Name
                if ($_.PSIsContainer) {
                    if (Test-Path $t) { Remove-Item -Recurse -Force $t }
                    Copy-Item -Recurse -Force $_.FullName $t
                } else {
                    Copy-Item -Force $_.FullName $t
                }
            }
            return
        }
        $target = Join-Path $Dest $name
        if ($_.PSIsContainer) {
            if (Test-Path $target) { Remove-Item -Recurse -Force $target }
            Copy-Item -Recurse -Force $_.FullName $target
        } else {
            Copy-Item -Force $_.FullName $target
        }
    }
}

$repoRoot = $PSScriptRoot
if (-not (Test-Path (Join-Path $repoRoot "tools\dev.py"))) {
    $repoRoot = Split-Path -Parent $PSScriptRoot
}
if (-not (Test-Path (Join-Path $repoRoot "project.godot"))) {
    $repoRoot = (Get-Location).Path
}
if (-not (Test-Path (Join-Path $repoRoot "project.godot"))) {
    Fail "Could not locate the Janus install folder. Run this script from the game folder."
}
Set-Location $repoRoot

Write-Step "Updating Janus"
Write-Host "Install folder: $repoRoot"

$didUpdate = $false
if ((Test-Path (Join-Path $repoRoot ".git")) -and (Has-Command "git")) {
    Write-Step "Git install detected - pulling latest"
    & git -C $repoRoot pull --ff-only
    if ($LASTEXITCODE -ne 0) {
        if ($Force) { Write-Warn "git pull failed; falling back to zip download."; Download-And-OverlayZip $repoRoot; $didUpdate = $true }
        else { Fail "git pull failed. Re-run with -Force to download latest zip instead." }
    } else {
        $didUpdate = $true
        Write-Ok "Git pull complete"
    }
} else {
    Download-And-OverlayZip $repoRoot
    $didUpdate = $true
}

# Optional verify for dev environments
$venvPython = Join-Path $repoRoot ".venv\Scripts\python.exe"
if (-not $SkipVerify -and (Test-Path $venvPython) -and (Test-Path (Join-Path $repoRoot "tools\dev.py"))) {
    Write-Step "Verifying (dev environment)"
    & $venvPython (Join-Path $repoRoot "tools\dev.py") verify
    if ($LASTEXITCODE -ne 0) { Write-Warn "Verification failed (update files were applied)." }
}

Write-Host ""
Write-Ok "Update complete. Restart Janus to use the new version."
exit 0
