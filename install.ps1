# Janus - Windows install script
# Creates/refreshes the local Python environment and runs verification.

[CmdletBinding()]
param(
    [switch]$SkipVerify
)

$ErrorActionPreference = "Stop"

if ($PSVersionTable.PSEdition -eq "Desktop") {
    $desktopModules = @()
    if ($env:SystemRoot) { $desktopModules += (Join-Path $env:SystemRoot "system32\WindowsPowerShell\v1.0\Modules") }
    if ($env:ProgramFiles) { $desktopModules += (Join-Path $env:ProgramFiles "WindowsPowerShell\Modules") }
    if ($desktopModules.Count -gt 0) {
        $env:PSModulePath = ($desktopModules -join ";")
    }
}

function Write-Step([string]$Message) {
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Write-Ok([string]$Message) {
    Write-Host "[ok] $Message" -ForegroundColor Green
}

function Write-Warn([string]$Message) {
    Write-Host "[warn] $Message" -ForegroundColor Yellow
}

function Fail([string]$Message) {
    Write-Host "[error] $Message" -ForegroundColor Red
    exit 1
}

function Get-Sha256Hex([string]$Path) {
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $stream = [System.IO.File]::OpenRead($Path)
        try {
            $digest = $sha.ComputeHash($stream)
            return ([System.BitConverter]::ToString($digest)).Replace("-", "").ToLowerInvariant()
        } finally {
            $stream.Dispose()
        }
    } finally {
        $sha.Dispose()
    }
}

function Get-ShortcutIconPath([string]$Root) {
    # Use a content-hashed filename so Windows does not reuse a stale icon cache entry.
    $iconPath = Join-Path $Root "game\assets\janus.ico"
    if (-not (Test-Path -LiteralPath $iconPath)) { return "" }
    try {
        $hash = Get-Sha256Hex $iconPath
        $stamp = $hash.Substring(0, [Math]::Min(16, $hash.Length))
        $base = [Environment]::GetFolderPath("LocalApplicationData")
        if (-not $base) { $base = $Root }
        $iconsDir = Join-Path $base "Janus\icons"
        if (-not (Test-Path -LiteralPath $iconsDir)) {
            New-Item -ItemType Directory -Path $iconsDir -Force | Out-Null
        }
        $cachedIcon = Join-Path $iconsDir ("janus-" + $stamp + ".ico")
        if (-not (Test-Path -LiteralPath $cachedIcon)) {
            Copy-Item -LiteralPath $iconPath -Destination $cachedIcon -Force
        }
        return $cachedIcon
    } catch {
        return $iconPath
    }
}

function Resolve-Python {
    $candidates = @(
        @{ Cmd = "py"; Args = @("-3.13") },
        @{ Cmd = "py"; Args = @("-3") },
        @{ Cmd = "python"; Args = @() },
        @{ Cmd = "python3"; Args = @() }
    )
    foreach ($candidate in $candidates) {
        $cmd = Get-Command $candidate.Cmd -ErrorAction SilentlyContinue
        if (-not $cmd) { continue }
        try {
            $versionArgs = @($candidate.Args) + @("-c", "import sys; print(f'{sys.version_info[0]}.{sys.version_info[1]}')")
            $version = & $candidate.Cmd @versionArgs 2>$null
            if ($LASTEXITCODE -ne 0 -or -not $version) { continue }
            $version = $version.Trim()
            $parts = $version.Split(".")
            $major = [int]$parts[0]
            $minor = [int]$parts[1]
            if ($major -eq 3 -and $minor -ge 13) {
                return @{ Cmd = $candidate.Cmd; Args = @($candidate.Args); Version = $version }
            }
        } catch {
            continue
        }
    }
    return $null
}

$repoRoot = Split-Path -Parent $PSScriptRoot
# When run from repo root (scripts placed at root), PSScriptRoot is the root.
if (Test-Path (Join-Path $PSScriptRoot "tools\dev.py")) {
    $repoRoot = $PSScriptRoot
} elseif (Test-Path (Join-Path $repoRoot "tools\dev.py")) {
    # script is in scripts/ subfolder
} else {
    $repoRoot = (Get-Location).Path
}

if (-not (Test-Path (Join-Path $repoRoot "tools\dev.py"))) {
    Fail "Could not locate the Janus repo root. Run this script from the repository."
}

Set-Location $repoRoot
Write-Host "Janus installer" -ForegroundColor White
Write-Host "Repo: $repoRoot"

Write-Step "Checking prerequisites"
$git = Get-Command git -ErrorAction SilentlyContinue
if (-not $git) {
    Write-Warn "git was not found on PATH. Install Git for Windows to use update.cmd later."
} else {
    Write-Ok "git found: $($git.Source)"
}

$python = Resolve-Python
if (-not $python) {
    Fail "Python 3.13+ was not found. Install Python 3.13 (or newer) from https://www.python.org/downloads/ and make sure the 'py' launcher or 'python' is on PATH."
}
$pyDisplay = if ($python.Args.Count -gt 0) { "$($python.Cmd) $($python.Args -join ' ')" } else { $python.Cmd }
Write-Ok "Python found: $pyDisplay (version $($python.Version))"

$venvDir = Join-Path $repoRoot ".venv"
$venvPython = Join-Path $venvDir "Scripts\python.exe"

Write-Step "Setting up virtual environment"
if (-not (Test-Path $venvPython)) {
    Write-Host "Creating .venv ..."
    & $python.Cmd @($python.Args) -m venv $venvDir
    if ($LASTEXITCODE -ne 0) { Fail "Failed to create virtual environment." }
    Write-Ok "Created .venv"
} else {
    Write-Ok "Existing .venv found"
}

Write-Step "Installing dependencies"
& $venvPython -m pip install --upgrade pip --disable-pip-version-check
if ($LASTEXITCODE -ne 0) { Fail "Failed to upgrade pip." }
& $venvPython -m pip install -r (Join-Path $repoRoot "tools\requirements.txt")
if ($LASTEXITCODE -ne 0) { Fail "Failed to install Python dependencies." }
Write-Ok "Dependencies installed"

if (-not $SkipVerify) {
    Write-Step "Verifying installation"
    & $venvPython (Join-Path $repoRoot "tools\dev.py") verify
    if ($LASTEXITCODE -ne 0) { Fail "Verification failed. See output above." }
    Write-Ok "Verification passed"
} else {
    Write-Warn "Skipped verification (-SkipVerify)"
}

Write-Step "Creating desktop shortcut"
$desktop = [Environment]::GetFolderPath("Desktop")
if ($desktop -and (Test-Path $desktop)) {
    $shortcutPath = Join-Path $desktop "Janus.lnk"
    $shell = New-Object -ComObject WScript.Shell
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $launchVbs = Join-Path $repoRoot "launch.vbs"
    $wscript = Join-Path $env:SystemRoot "System32\wscript.exe"
    if ((Test-Path -LiteralPath $launchVbs) -and (Test-Path -LiteralPath $wscript)) {
        $shortcut.TargetPath = $wscript
        $shortcut.Arguments = "//B //Nologo `"$launchVbs`""
    } else {
        $shortcut.TargetPath = Join-Path $repoRoot "launch.cmd"
    }
    $shortcut.WorkingDirectory = $repoRoot
    $shortcut.Description = "Launch Janus"
    $iconPath = Join-Path $repoRoot "game\assets\janus.ico"
    $shortcutIcon = Get-ShortcutIconPath $repoRoot
    if ($shortcutIcon) {
        $shortcut.IconLocation = "$shortcutIcon,0"
    }
    $shortcut.Save()
    Write-Ok "Desktop shortcut created: $shortcutPath"
} else {
    Write-Warn "Desktop folder not found; skipped shortcut creation."
}

Write-Step "Install complete"
Write-Host "Next steps:" -ForegroundColor White
Write-Host "  1. Activate the environment:  .\.venv\Scripts\Activate.ps1"
Write-Host "  2. Run tests:                 python tools\dev.py test"
Write-Host "  3. Run coverage:              python tools\dev.py coverage"
Write-Host "  4. Launch (when available):   .\launch.cmd (or desktop shortcut)"
Write-Host "  5. Update later:              .\update.cmd"
Write-Host ""
Write-Host "Godot 4.8 is required to run the Godot client; Python tests do not need it." -ForegroundColor DarkGray
exit 0


