# Janus - Windows launcher
# Launches the Janus game client when available.
# -Detach starts Godot in its own process and returns immediately so no
# console/PowerShell window remains attached to the game.

[CmdletBinding()]
param(
    [switch]$Detach,
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$GameArgs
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

function Show-LaunchError([string]$Message) {
    if ($Detach) {
        try {
            Add-Type -AssemblyName System.Windows.Forms
            [System.Windows.Forms.MessageBox]::Show(
                $Message,
                "Janus",
                [System.Windows.Forms.MessageBoxButtons]::OK,
                [System.Windows.Forms.MessageBoxIcon]::Error
            ) | Out-Null
            return
        } catch {
            try {
                $shell = New-Object -ComObject WScript.Shell
                [void]$shell.Popup($Message, 0, "Janus", 16)
            } catch { }
        }
        return
    }
    Write-Host "[error] $Message" -ForegroundColor Red
}

function Fail([string]$Message) {
    Show-LaunchError $Message
    exit 1
}

function ConvertTo-ProcessArgument([string]$Arg) {
    if ($null -eq $Arg -or $Arg.Length -eq 0) { return '""' }
    if ($Arg -notmatch '[\s"]') { return $Arg }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    $backslashes = 0
    for ($i = 0; $i -lt $Arg.Length; $i++) {
        $ch = $Arg[$i]
        if ($ch -eq '\') {
            $backslashes++
        } elseif ($ch -eq '"') {
            [void]$sb.Append(('\' * ($backslashes * 2 + 1)))
            [void]$sb.Append('"')
            $backslashes = 0
        } else {
            if ($backslashes -gt 0) {
                [void]$sb.Append(('\' * $backslashes))
                $backslashes = 0
            }
            [void]$sb.Append($ch)
        }
    }
    if ($backslashes -gt 0) {
        [void]$sb.Append(('\' * ($backslashes * 2)))
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

function Resolve-Godot([string]$Root) {
    $configured = $env:GODOT_BIN
    if ($configured) {
        if (Test-Path -LiteralPath $configured) { return $configured }
        $found = Get-Command $configured -ErrorAction SilentlyContinue
        if ($found) { return $found.Source }
        return $null
    }
    foreach ($name in @("godot", "godot4")) {
        $found = Get-Command $name -ErrorAction SilentlyContinue
        if ($found) { return $found.Source }
    }
    $localCandidates = @(
        (Join-Path $Root "tools\godot\4.8\Godot_v4.8-stable_win64.exe"),
        (Join-Path $Root "tools\godot\4.8\Godot_v4.8-stable_win64_console.exe"),
        (Join-Path $env:LOCALAPPDATA "Janus\tools\godot\4.8\Godot_v4.8-stable_win64.exe")
    )
    foreach ($candidate in $localCandidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate)) { return $candidate }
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
    $godot = Resolve-Godot $repoRoot
    if (-not $godot) {
        Fail "Godot project found at $godotProject but Godot 4.8 was not found. Install Godot 4.8 and set GODOT_BIN."
    }
    $launchArgs = @("--path", $godotProject) + $GameArgs
    if ($Detach) {
        $argString = ($launchArgs | ForEach-Object { ConvertTo-ProcessArgument ([string]$_) }) -join " "
        try {
            Start-Process -FilePath $godot -ArgumentList $argString -WorkingDirectory $godotProject -WindowStyle Normal | Out-Null
            exit 0
        } catch {
            Fail "Could not launch Janus: $($_.Exception.Message)"
        }
    }
    Write-Host "Launching Janus..." -ForegroundColor Cyan
    & $godot @launchArgs
    exit $LASTEXITCODE
}

# No Godot found / no project launch path.
$summary = "Godot project was not launched (Godot not found). Install Godot 4.8 stable and set GODOT_BIN, or run Janus-Setup.exe to install."
if ($Detach) {
    Fail $summary
}
Write-Host "Janus" -ForegroundColor White
Write-Host "Repo: $repoRoot"
Write-Host ""
Write-Host $summary -ForegroundColor Yellow
Write-Host "See: docs\context\CURRENT_STATE.md"
Write-Host ""
Write-Host "Available now:" -ForegroundColor Cyan
Write-Host "  .\install.cmd                 Set up / verify the dev environment"
Write-Host "  .\update.cmd                  Update to the latest version"
Write-Host "  python tools\dev.py verify    Run static checks"
Write-Host "  python tools\dev.py test      Run tests"
exit 0
