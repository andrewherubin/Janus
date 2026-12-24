# Janus - Windows launcher
# Launches the Janus game client when available.

[CmdletBinding()]
param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$GameArgs
)

$ErrorActionPreference = "Stop"

function Write-Warn([string]$Message) {
    Write-Host "[warn] $Message" -ForegroundColor Yellow
}

function Fail([string]$Message) {
    Write-Host "[error] $Message" -ForegroundColor Red
    exit 1
}

function Resolve-Godot {
    $configured = $env:GODOT_BIN
    if ($configured) {
        if (Test-Path $configured) { return $configured }
        $found = Get-Command $configured -ErrorAction SilentlyContinue
        if ($found) { return $found.Source }
        return $null
    }
    foreach ($name in @("godot", "godot4")) {
        $found = Get-Command $name -ErrorAction SilentlyContinue
        if ($found) { return $found.Source }
    }
    return $null
}

$repoRoot = $PSScriptRoot
if (-not (Test-Path (Join-Path $repoRoot "tools\dev.py"))) {
    $repoRoot = Split-Path -Parent $PSScriptRoot
}
if (-not (Test-Path (Join-Path $repoRoot "tools\dev.py"))) {
    Fail "Could not locate the Janus repo root."
}

# Future-proof: launch a Godot project when one exists.
$godotProject = $null
foreach ($candidate in @("project.godot", "game\project.godot")) {
    $path = Join-Path $repoRoot $candidate
    if (Test-Path $path) { $godotProject = Split-Path -Parent $path; break }
}

if ($godotProject) {
    $godot = Resolve-Godot
    if (-not $godot) {
        Write-Host "[error] Godot project found at $godotProject but Godot 4.8 was not found. Install Godot 4.8 and set GODOT_BIN." -ForegroundColor Red
        exit 1
    }
    $launchArgs = @("--path", $godotProject) + $GameArgs
    Write-Host "Launching Janus..." -ForegroundColor Cyan
    & $godot @launchArgs
    exit $LASTEXITCODE
}

# No packaged/client build exists yet.
Write-Host "Janus" -ForegroundColor White
Write-Host "Repo: $repoRoot"
Write-Host ""
Write-Host "The Janus Godot game client is not implemented yet." -ForegroundColor Yellow
Write-Host "Current implemented scope: pure-Python rules core, content, saves, net session rules, and tests."
Write-Host "See: docs\context\CURRENT_STATE.md"
Write-Host ""
Write-Host "Available now:" -ForegroundColor Cyan
Write-Host "  .\install.cmd                 Set up / verify the dev environment"
Write-Host "  .\update.cmd                  Update to the latest version"
Write-Host "  python tools\dev.py verify    Run static checks"
Write-Host "  python tools\dev.py test      Run tests"
exit 0
