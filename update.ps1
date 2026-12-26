# Janus - Windows update script
# Updates a git install via git pull, or a zip install by downloading latest main.

[CmdletBinding()]
param(
    [switch]$Force,
    [switch]$SkipVerify,
    [string]$StatusFile = ""
)

$ErrorActionPreference = "Stop"

function Write-Status([string]$Phase, [string]$Message, [string]$State = "running") {
    if (-not $StatusFile) { return }
    try {
        $obj = @{ phase = $Phase; message = $Message; state = $State; ts = (Get-Date).ToString("o") }
        $json = $obj | ConvertTo-Json -Compress
        # Write UTF-8 without BOM for reliable parsing by the game.
        [System.IO.File]::WriteAllText($StatusFile, $json, (New-Object System.Text.UTF8Encoding($false)))
    } catch { }
}

function Write-Step([string]$Message) {
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
    Write-Status "step" $Message "running"
}
function Write-Ok([string]$Message) { Write-Host "[ok] $Message" -ForegroundColor Green; Write-Status "ok" $Message "running" }
function Write-Warn([string]$Message) { Write-Host "[warn] $Message" -ForegroundColor Yellow; Write-Status "warn" $Message "running" }
function Fail([string]$Message) {
    Write-Host "[error] $Message" -ForegroundColor Red
    Write-Status "error" $Message "error"
    exit 1
}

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
        Write-Step "Extracting update..."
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
            try {
                Copy-Item -Force $_.FullName $target
            } catch {
                Write-Warn "Could not update $name (in use)."
            }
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
Write-Status "start" "Starting update..." "running"

$didUpdate = $false
if ((Test-Path (Join-Path $repoRoot ".git")) -and (Has-Command "git")) {
    Write-Step "Git install detected - pulling latest"
    & git -C $repoRoot fetch --prune origin 2>$null
    & git -C $repoRoot pull --ff-only
    if ($LASTEXITCODE -ne 0) {
        Write-Warn "git pull failed (local changes or conflict). Falling back to zip download..."
        Download-And-OverlayZip $repoRoot
        # Best-effort: align git state so future update checks are accurate.
        & git -C $repoRoot fetch --prune origin 2>$null
        & git -C $repoRoot reset --hard origin/main 2>$null
        if ($LASTEXITCODE -eq 0) { Write-Ok "Git state aligned to origin/main" } else { Write-Warn "Could not align git state (files were still updated)." }
        $didUpdate = $true
    } else {
        $didUpdate = $true
        Write-Ok "Git pull complete"
    }
} else {
    Download-And-OverlayZip $repoRoot
    $didUpdate = $true
}

function Resolve-GodotBinary([string]$Root) {
    if ($env:GODOT_BIN -and (Test-Path $env:GODOT_BIN)) { return $env:GODOT_BIN }
    $godotTools = Join-Path $Root "tools\godot"
    if (Test-Path $godotTools) {
        $preferred = @(
            (Join-Path $godotTools "4.8\Godot_v4.8-stable_win64_console.exe"),
            (Join-Path $godotTools "4.8\Godot_v4.8-stable_win64.exe")
        )
        foreach ($candidate in $preferred) {
            if (Test-Path $candidate) { return $candidate }
        }
        $found = Get-ChildItem -Path $godotTools -Recurse -Filter "Godot_v*win64_console.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($found) { return $found.FullName }
        $found = Get-ChildItem -Path $godotTools -Recurse -Filter "Godot_v*win64.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($found) { return $found.FullName }
    }
    foreach ($name in @("godot", "godot4", "godot4.8")) {
        $cmd = Get-Command $name -ErrorAction SilentlyContinue
        if ($cmd) { return $cmd.Source }
    }
    return $null
}

# Optional verify for dev environments
$venvPython = Join-Path $repoRoot ".venv\Scripts\python.exe"
if (-not $SkipVerify -and (Test-Path $venvPython) -and (Test-Path (Join-Path $repoRoot "tools\dev.py"))) {
    Write-Step "Verifying (dev environment)"
    & $venvPython (Join-Path $repoRoot "tools\dev.py") verify
    if ($LASTEXITCODE -ne 0) { Write-Warn "Verification failed (update files were applied)." }
}

# Import new 3D models/assets so the next launch has them ready.
if ($didUpdate) {
    Write-Step "Importing game assets..."
    $godot = Resolve-GodotBinary $repoRoot
    if (-not $godot) {
        Write-Warn "Godot executable not found; assets will be imported on next launch."
    } else {
        $previousErrorAction = $ErrorActionPreference
        try {
            $ErrorActionPreference = "Continue"
            & $godot --headless --path $repoRoot --import --quit *> $null
            $importCode = $LASTEXITCODE
        } catch {
            $importCode = 1
        } finally {
            $ErrorActionPreference = $previousErrorAction
        }
        if ($importCode -eq 0) {
            Write-Ok "Game assets imported"
        } else {
            Write-Warn "Asset import exited with code $importCode (the game will retry on launch)."
        }
    }
}

function Update-DesktopShortcutIcon([string]$Root) {
    $iconPath = Join-Path $Root "game\assets\janus.ico"
    if (-not (Test-Path $iconPath)) { return }
    $desktop = [Environment]::GetFolderPath("Desktop")
    if (-not $desktop -or -not (Test-Path $desktop)) { return }
    $shortcutPath = Join-Path $desktop "Janus.lnk"
    if (-not (Test-Path $shortcutPath)) { return }
    try {
        $shell = New-Object -ComObject WScript.Shell
        $shortcut = $shell.CreateShortcut($shortcutPath)
        $shortcut.IconLocation = "$iconPath,0"
        $shortcut.Save()
        Write-Ok "Desktop shortcut icon refreshed"
    } catch {
        Write-Warn "Could not refresh desktop shortcut icon."
    }
}

if ($didUpdate) {
    Write-Step "Refreshing desktop shortcut icon..."
    Update-DesktopShortcutIcon $repoRoot
}

Write-Host ""
Write-Ok "Update complete. Restart Janus to use the new version."
Write-Status "done" "Update complete. Restarting..." "done"
exit 0
