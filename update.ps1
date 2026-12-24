# Janus - Windows update script
# Pulls latest changes safely, refreshes dependencies, and verifies the install.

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

function Fail([string]$Message) {
    Write-Host "[error] $Message" -ForegroundColor Red
    exit 1
}

$repoRoot = $PSScriptRoot
if (-not (Test-Path (Join-Path $repoRoot "tools\dev.py"))) {
    $repoRoot = Split-Path -Parent $PSScriptRoot
}
if (-not (Test-Path (Join-Path $repoRoot "tools\dev.py"))) {
    $repoRoot = (Get-Location).Path
}
if (-not (Test-Path (Join-Path $repoRoot "tools\dev.py"))) {
    Fail "Could not locate the Janus repo root. Run this script from the repository."
}

Set-Location $repoRoot

$venvPython = Join-Path $repoRoot ".venv\Scripts\python.exe"
$pythonExe = $null
if (Test-Path $venvPython) {
    $pythonExe = $venvPython
} else {
    $py = Get-Command py -ErrorAction SilentlyContinue
    if ($py) { $pythonExe = "py" }
    else {
        $pythonCmd = Get-Command python -ErrorAction SilentlyContinue
        if ($pythonCmd) { $pythonExe = "python" }
    }
}

if (-not $pythonExe) {
    Fail "No Python found. Run install.cmd first."
}

if (-not (Test-Path $venvPython)) {
    Write-Host "[warn] .venv not found. Run install.cmd for a full setup. Continuing with system Python..." -ForegroundColor Yellow
}

Write-Step "Updating Janus"
$devArgs = @((Join-Path $repoRoot "tools\dev.py"), "update")
if ($Force) { $devArgs += "--force" }
if ($SkipVerify) { $devArgs += "--skip-verify" }

if ($pythonExe -eq "py" -and -not (Test-Path $venvPython)) {
    & py -3 $devArgs
} else {
    & $pythonExe @devArgs
}
$exitCode = $LASTEXITCODE
if ($exitCode -ne 0) {
    exit $exitCode
}
exit 0
