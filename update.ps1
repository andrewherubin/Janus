# Janus - Windows update script
# Updates a git install via git pull, or a zip install by downloading latest main.
# Supports -CheckOnly for the boot screen's asynchronous update check.

[CmdletBinding()]
param(
    [switch]$Force,
    [switch]$SkipVerify,
    [switch]$CheckOnly,
    [switch]$RefreshShortcutOnly,
    [string]$StatusFile = "",
    [string]$RunId = "",
    [string]$ProjectRoot = ""
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$env:GIT_TERMINAL_PROMPT = "0"

function Write-Status([string]$Phase, [string]$Message, [string]$State = "running", [hashtable]$Extra = @{}) {
    if (-not $StatusFile) { return }
    try {
        $obj = @{
            phase = $Phase
            message = $Message
            state = $State
            ts = (Get-Date).ToString("o")
            run_id = $RunId
        }
        foreach ($key in $Extra.Keys) { $obj[$key] = $Extra[$key] }
        $json = $obj | ConvertTo-Json -Compress
        $encoding = New-Object System.Text.UTF8Encoding($false)
        $tempPath = "$StatusFile.tmp"
        [System.IO.File]::WriteAllText($tempPath, $json, $encoding)
        try {
            Move-Item -LiteralPath $tempPath -Destination $StatusFile -Force -ErrorAction Stop
        } catch {
            [System.IO.File]::WriteAllText($StatusFile, $json, $encoding)
            Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue
        }
    } catch { }
}

function Write-Step([string]$Message, [int]$Progress = -1) {
    Write-Host ""
    Write-Host "==> $Message" -ForegroundColor Cyan
    if ($Progress -ge 0) {
        Write-Status "step" $Message "running" @{ progress = $Progress }
    } else {
        Write-Status "step" $Message "running"
    }
}
function Write-Ok([string]$Message, [int]$Progress = -1) {
    Write-Host "[ok] $Message" -ForegroundColor Green
    if ($Progress -ge 0) {
        Write-Status "ok" $Message "running" @{ progress = $Progress }
    } else {
        Write-Status "ok" $Message "running"
    }
}
function Write-Warn([string]$Message, [int]$Progress = -1) {
    Write-Host "[warn] $Message" -ForegroundColor Yellow
    if ($Progress -ge 0) {
        Write-Status "warn" $Message "running" @{ progress = $Progress }
    } else {
        Write-Status "warn" $Message "running"
    }
}
function Fail([string]$Message) {
    Write-Host "[error] $Message" -ForegroundColor Red
    Write-Status "error" $Message "error"
    exit 1
}

trap {
    $message = $_.Exception.Message
    if (-not $message) { $message = "Update failed." }
    try { Write-Host "[error] $message" -ForegroundColor Red } catch { }
    Write-Status "error" $message "error"
    exit 1
}

function Has-Command([string]$Name) {
    return $null -ne (Get-Command $Name -ErrorAction SilentlyContinue)
}

function Enable-Tls {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls11 -bor [Net.SecurityProtocolType]::Tls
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

function Invoke-Process {
    param(
        [string]$FilePath,
        [string[]]$Arguments = @(),
        [int]$TimeoutMs = 120000,
        [string]$WorkingDirectory = ""
    )
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $FilePath
    $quoted = @()
    foreach ($arg in $Arguments) { $quoted += ConvertTo-ProcessArgument $arg }
    $psi.Arguments = ($quoted -join " ")
    if ($WorkingDirectory) { $psi.WorkingDirectory = $WorkingDirectory }
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    try {
        [void]$proc.Start()
    } catch {
        return @{ ExitCode = -1; StdOut = ""; StdErr = $_.Exception.Message; TimedOut = $false }
    }
    $outTask = $proc.StandardOutput.ReadToEndAsync()
    $errTask = $proc.StandardError.ReadToEndAsync()
    $exited = $proc.WaitForExit($TimeoutMs)
    if (-not $exited) {
        try { $proc.Kill() } catch { }
        return @{ ExitCode = -1; StdOut = ""; StdErr = "Timed out."; TimedOut = $true }
    }
    $proc.WaitForExit()
    return @{
        ExitCode = $proc.ExitCode
        StdOut = $outTask.Result
        StdErr = $errTask.Result
        TimedOut = $false
    }
}

function Get-GitCheckInfo([string]$Root) {
    if (-not ((Test-Path -LiteralPath (Join-Path $Root ".git")) -and (Has-Command "git"))) {
        return @{ available = $false; error = "" }
    }
    $branchRes = Invoke-Process -FilePath "git" -Arguments @("rev-parse", "--abbrev-ref", "HEAD") -TimeoutMs 5000 -WorkingDirectory $Root
    $branch = if ($branchRes.ExitCode -eq 0) { $branchRes.StdOut.Trim() } else { "" }
    if ($branch -ne "main") {
        return @{ available = $false; error = "" }
    }
    $fetch = Invoke-Process -FilePath "git" -Arguments @("fetch", "--prune", "origin") -TimeoutMs 20000 -WorkingDirectory $Root
    if ($fetch.ExitCode -ne 0) {
        return @{ available = $false; error = "git fetch failed" }
    }
    $localRes = Invoke-Process -FilePath "git" -Arguments @("rev-parse", "--short", "HEAD") -TimeoutMs 5000 -WorkingDirectory $Root
    $localSha = if ($localRes.ExitCode -eq 0) { $localRes.StdOut.Trim() } else { "" }
    $remoteRes = Invoke-Process -FilePath "git" -Arguments @("rev-parse", "--short", "origin/main") -TimeoutMs 5000 -WorkingDirectory $Root
    $remoteSha = if ($remoteRes.ExitCode -eq 0) { $remoteRes.StdOut.Trim() } else { "" }
    if (-not $localSha -or -not $remoteSha) {
        return @{ available = $false; error = "Could not determine local/remote version." }
    }
    $counts = ""
    if ($localSha -ne $remoteSha) {
        $countRes = Invoke-Process -FilePath "git" -Arguments @("rev-list", "--left-right", "--count", "HEAD...origin/main") -TimeoutMs 5000 -WorkingDirectory $Root
        if ($countRes.ExitCode -eq 0) { $counts = $countRes.StdOut.Trim() }
    }
    return @{
        available = $true
        error = ""
        branch = $branch
        local_sha = $localSha
        remote_sha = $remoteSha
        counts = $counts
    }
}

function Download-FileWithProgress([string]$Url, [string]$Destination, [int]$ProgressStart = 15, [int]$ProgressEnd = 55) {
    Enable-Tls
    $request = [System.Net.HttpWebRequest]::Create($Url)
    $request.UserAgent = "Janus-Updater"
    $request.Timeout = 30000
    $request.ReadWriteTimeout = 30000
    $response = $request.GetResponse()
    $total = $response.ContentLength
    $inStream = $response.GetResponseStream()
    $outStream = [System.IO.File]::Create($Destination)
    $buffer = New-Object byte[] 65536
    $readTotal = [int64]0
    $lastReport = [DateTime]::MinValue
    try {
        while ($true) {
            $read = $inStream.Read($buffer, 0, $buffer.Length)
            if ($read -le 0) { break }
            $outStream.Write($buffer, 0, $read)
            $readTotal += $read
            $now = Get-Date
            if (($now - $lastReport).TotalMilliseconds -ge 400) {
                $lastReport = $now
                if ($total -gt 0) {
                    $ratio = [Math]::Min(1.0, [double]$readTotal / [double]$total)
                    $pct = $ProgressStart + [int]([Math]::Round($ratio * ($ProgressEnd - $ProgressStart)))
                    $msg = "Downloading update... {0:N1} / {1:N1} MB" -f ($readTotal / 1MB), ($total / 1MB)
                } else {
                    $pct = $ProgressStart
                    $msg = "Downloading update... {0:N1} MB" -f ($readTotal / 1MB)
                }
                Write-Status "download" $msg "running" @{ progress = $pct }
            }
        }
    } finally {
        $outStream.Flush()
        $outStream.Close()
        $inStream.Close()
        $response.Close()
    }
    return $readTotal
}

function Download-And-OverlayZip([string]$Target) {
    $url = "https://github.com/andrewherubin/Janus/archive/refs/heads/main.zip"
    $tempZip = Join-Path $env:TEMP ("Janus-update-" + [Guid]::NewGuid().ToString("N") + ".zip")
    $tempExtract = Join-Path $env:TEMP ("Janus-update-" + [Guid]::NewGuid().ToString("N"))
    try {
        Write-Step "Downloading latest Janus..." 15
        [void](Download-FileWithProgress -Url $url -Destination $tempZip -ProgressStart 15 -ProgressEnd 55)
        Write-Ok "Download complete" 55
        if (Test-Path -LiteralPath $tempExtract) { Remove-Item -LiteralPath $tempExtract -Recurse -Force }
        Write-Step "Extracting update..." 60
        Expand-Archive -LiteralPath $tempZip -DestinationPath $tempExtract -Force
        $dirs = @(Get-ChildItem -LiteralPath $tempExtract -Directory)
        $source = if ($dirs.Count -eq 1) { $dirs[0].FullName } else { $tempExtract }
        Write-Step "Applying update..." 70
        Copy-Tree $source $Target
        Write-Ok "Files updated" 82
    } finally {
        if (Test-Path -LiteralPath $tempZip) { Remove-Item -LiteralPath $tempZip -Force -ErrorAction SilentlyContinue }
        if (Test-Path -LiteralPath $tempExtract) { Remove-Item -LiteralPath $tempExtract -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

function Copy-Tree([string]$Source, [string]$Dest) {
    if (-not (Test-Path -LiteralPath $Dest)) { New-Item -ItemType Directory -Path $Dest | Out-Null }
    Get-ChildItem -LiteralPath $Source -Force | ForEach-Object {
        $name = $_.Name
        # Preserve local runtime/cache dirs
        if ($name -eq ".venv" -or $name -eq ".git" -or $name -eq ".godot") { return }
        if ($name -eq "tools") {
            # merge tools but preserve downloaded godot runtime
            $destTools = Join-Path $Dest "tools"
            if (-not (Test-Path -LiteralPath $destTools)) { New-Item -ItemType Directory -Path $destTools | Out-Null }
            Get-ChildItem -LiteralPath $_.FullName -Force | ForEach-Object {
                if ($_.Name -eq "godot") { return }
                $t = Join-Path $destTools $_.Name
                if ($_.PSIsContainer) {
                    if (Test-Path -LiteralPath $t) { Remove-Item -LiteralPath $t -Recurse -Force }
                    Copy-Item -LiteralPath $_.FullName -Destination $t -Recurse -Force
                } else {
                    Copy-Item -LiteralPath $_.FullName -Destination $t -Force
                }
            }
            return
        }
        $target = Join-Path $Dest $name
        if ($_.PSIsContainer) {
            if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Recurse -Force }
            Copy-Item -LiteralPath $_.FullName -Destination $target -Recurse -Force
        } else {
            try {
                Copy-Item -LiteralPath $_.FullName -Destination $target -Force
            } catch {
                Write-Warn "Could not update $name (in use)."
            }
        }
    }
}

function Get-ShortcutIconPath([string]$Root) {
    # Windows caches shortcut icons by path. Copy the current icon to a
    # content-hashed filename so a new emblem always gets a fresh cache entry.
    $iconPath = Join-Path $Root "game\assets\janus.ico"
    if (-not (Test-Path -LiteralPath $iconPath)) { return "" }
    try {
        $hash = (Get-FileHash -LiteralPath $iconPath -Algorithm SHA256).Hash.ToLowerInvariant()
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

function Invoke-ShellIconRefresh([string]$ShortcutPath) {
    try {
        if (-not ("JanusShellNotify.Native" -as [type])) {
            Add-Type -Namespace JanusShellNotify -Name Native -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("shell32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern void SHChangeNotify(int eventId, uint flags, string item1, System.IntPtr item2);
'@
        }
        # SHCNE_UPDATEITEM for the shortcut, then SHCNE_ASSOCCHANGED to refresh the desktop.
        [JanusShellNotify.Native]::SHChangeNotify(0x00002000, 0x1005, $ShortcutPath, [IntPtr]::Zero)
        [JanusShellNotify.Native]::SHChangeNotify(0x08000000, 0x0000, $null, [IntPtr]::Zero)
    } catch { }
}

function Update-LauncherWrapper([string]$Root) {
    # Installer-created Play Janus.cmd used to run Godot attached to a console.
    # Replace it with a windowless launch.vbs handoff when present.
    $wrapperPath = Join-Path $Root "Play Janus.cmd"
    if (-not (Test-Path -LiteralPath $wrapperPath)) { return }
    try {
        $content = "@echo off`r`nsetlocal`r`nwscript.exe //B //Nologo `"%~dp0launch.vbs`" %*`r`nexit /b %ERRORLEVEL%`r`n"
        [System.IO.File]::WriteAllText($wrapperPath, $content, [System.Text.Encoding]::ASCII)
    } catch { }
}

function Update-DesktopShortcutIcon([string]$Root) {
    $iconPath = Get-ShortcutIconPath $Root
    $desktop = [Environment]::GetFolderPath("Desktop")
    if (-not $desktop -or -not (Test-Path -LiteralPath $desktop)) { return }
    $shortcutPath = Join-Path $desktop "Janus.lnk"
    if (-not (Test-Path -LiteralPath $shortcutPath)) { return }
    try {
        $shell = New-Object -ComObject WScript.Shell
        $shortcut = $shell.CreateShortcut($shortcutPath)
        $launchVbs = Join-Path $Root "launch.vbs"
        $wscript = Join-Path $env:SystemRoot "System32\wscript.exe"
        if ((Test-Path -LiteralPath $launchVbs) -and (Test-Path -LiteralPath $wscript)) {
            $shortcut.TargetPath = $wscript
            $shortcut.Arguments = "//B //Nologo `"$launchVbs`""
        }
        if ($iconPath) {
            $shortcut.IconLocation = "$iconPath,0"
        }
        $shortcut.Save()
        Invoke-ShellIconRefresh $shortcutPath
        Write-Ok "Desktop shortcut refreshed" 97
    } catch {
        Write-Warn "Could not refresh desktop shortcut." 97
    }
}

$repoRoot = $PSScriptRoot
if ($ProjectRoot -and (Test-Path -LiteralPath (Join-Path $ProjectRoot "project.godot"))) {
    $repoRoot = $ProjectRoot
} elseif (-not (Test-Path -LiteralPath (Join-Path $repoRoot "tools\dev.py"))) {
    $repoRoot = Split-Path -Parent $PSScriptRoot
    if (-not (Test-Path -LiteralPath (Join-Path $repoRoot "project.godot"))) {
        $repoRoot = (Get-Location).Path
    }
}
if (-not (Test-Path -LiteralPath (Join-Path $repoRoot "project.godot"))) {
    Fail "Could not locate the Janus install folder. Run this script from the game folder."
}
$repoRoot = [System.IO.Path]::GetFullPath($repoRoot)
Set-Location -LiteralPath $repoRoot

if ($RefreshShortcutOnly) {
    Update-LauncherWrapper $repoRoot
    Update-DesktopShortcutIcon $repoRoot
    exit 0
}

if ($CheckOnly) {
    Write-Status "check" "Checking for updates..." "running"
    $remoteVersion = ""
    $versionError = ""
    try {
        Enable-Tls
        $response = Invoke-WebRequest -Uri "https://raw.githubusercontent.com/andrewherubin/Janus/main/VERSION" -UseBasicParsing -TimeoutSec 8
        $remoteVersion = ([string]$response.Content).Trim()
    } catch {
        $remoteVersion = ""
        $versionError = $_.Exception.Message
    }
    $gitInfo = Get-GitCheckInfo $repoRoot
    if ($remoteVersion) {
        $extra = @{
            mode = "version"
            remote_version = $remoteVersion
            error = ""
            git_checked = [bool]$gitInfo.available
        }
        if ($gitInfo.available) {
            $extra["branch"] = $gitInfo.branch
            $extra["local_sha"] = $gitInfo.local_sha
            $extra["remote_sha"] = $gitInfo.remote_sha
            $extra["counts"] = $gitInfo.counts
        }
        if ($gitInfo.error) {
            $extra["git_error"] = $gitInfo.error
        }
        Write-Status "checked" "Version check complete." "done" $extra
        exit 0
    }
    if ($gitInfo.available) {
        Write-Status "checked" "Git check complete." "done" @{
            mode = "git"
            remote_version = ""
            branch = $gitInfo.branch
            local_sha = $gitInfo.local_sha
            remote_sha = $gitInfo.remote_sha
            counts = $gitInfo.counts
            error = ""
        }
        exit 0
    }
    if ($gitInfo.error) {
        Write-Status "error" $gitInfo.error "error"
        exit 1
    }
    if ($versionError) {
        Write-Status "error" "Could not check online. Check your internet connection." "error"
    } else {
        Write-Status "error" "could not check online (version check unavailable)." "error"
    }
    exit 1
}

Write-Step "Updating Janus" 2
Write-Host "Install folder: $repoRoot"
Write-Status "start" "Starting update..." "running" @{ progress = 2 }

$didUpdate = $false
if ((Test-Path -LiteralPath (Join-Path $repoRoot ".git")) -and (Has-Command "git")) {
    Write-Step "Git install detected - fetching latest" 10
    $fetch = Invoke-Process -FilePath "git" -Arguments @("fetch", "--prune", "origin") -TimeoutMs 60000 -WorkingDirectory $repoRoot
    if ($fetch.ExitCode -ne 0) {
        Write-Warn "git fetch failed; trying local pull..." 15
    } else {
        Write-Step "Git install detected - pulling latest files" 20
    }
    $pull = Invoke-Process -FilePath "git" -Arguments @("pull", "--ff-only") -TimeoutMs 180000 -WorkingDirectory $repoRoot
    if ($pull.StdOut) { Write-Host $pull.StdOut.TrimEnd() }
    if ($pull.ExitCode -ne 0) {
        if ($pull.TimedOut) {
            Write-Warn "git pull timed out. Falling back to zip download..." 20
        } else {
            Write-Warn "git pull failed (local changes or conflict). Falling back to zip download..." 20
        }
        Download-And-OverlayZip $repoRoot
        # Best-effort: align git state so future update checks are accurate.
        Write-Step "Aligning git state..." 82
        $alignFetch = Invoke-Process -FilePath "git" -Arguments @("fetch", "--prune", "origin") -TimeoutMs 60000 -WorkingDirectory $repoRoot
        $alignReset = Invoke-Process -FilePath "git" -Arguments @("reset", "--hard", "origin/main") -TimeoutMs 60000 -WorkingDirectory $repoRoot
        if ($alignFetch.ExitCode -eq 0 -and $alignReset.ExitCode -eq 0) {
            Write-Ok "Git state aligned to origin/main" 86
        } else {
            Write-Warn "Could not align git state (files were still updated)." 86
        }
        $didUpdate = $true
    } else {
        $didUpdate = $true
        Write-Ok "Git pull complete" 82
    }
} else {
    Download-And-OverlayZip $repoRoot
    $didUpdate = $true
}

function Resolve-GodotBinary([string]$Root) {
    if ($env:GODOT_BIN -and (Test-Path -LiteralPath $env:GODOT_BIN)) { return $env:GODOT_BIN }
    $godotTools = Join-Path $Root "tools\godot"
    if (Test-Path -LiteralPath $godotTools) {
        $preferred = @(
            (Join-Path $godotTools "4.8\Godot_v4.8-stable_win64_console.exe"),
            (Join-Path $godotTools "4.8\Godot_v4.8-stable_win64.exe")
        )
        foreach ($candidate in $preferred) {
            if (Test-Path -LiteralPath $candidate) { return $candidate }
        }
        $found = Get-ChildItem -LiteralPath $godotTools -Recurse -Filter "Godot_v*win64_console.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($found) { return $found.FullName }
        $found = Get-ChildItem -LiteralPath $godotTools -Recurse -Filter "Godot_v*win64.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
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
if (-not $SkipVerify -and (Test-Path -LiteralPath $venvPython) -and (Test-Path -LiteralPath (Join-Path $repoRoot "tools\dev.py"))) {
    Write-Step "Verifying (dev environment)" 86
    $verify = Invoke-Process -FilePath $venvPython -Arguments @((Join-Path $repoRoot "tools\dev.py"), "verify") -TimeoutMs 180000 -WorkingDirectory $repoRoot
    if ($verify.ExitCode -ne 0) { Write-Warn "Verification failed (update files were applied)." 88 }
}

# Import new 3D models/assets so the next launch has them ready.
if ($didUpdate) {
    Write-Step "Importing game assets..." 88
    $godot = Resolve-GodotBinary $repoRoot
    if (-not $godot) {
        Write-Warn "Godot executable not found; assets will be imported on next launch." 92
    } else {
        $import = Invoke-Process -FilePath $godot -Arguments @("--headless", "--path", $repoRoot, "--import", "--quit") -TimeoutMs 180000 -WorkingDirectory $repoRoot
        if ($import.ExitCode -eq 0) {
            Write-Ok "Game assets imported" 95
        } elseif ($import.TimedOut) {
            Write-Warn "Asset import timed out (the game will retry on launch)." 92
        } else {
            Write-Warn "Asset import exited with code $($import.ExitCode) (the game will retry on launch)." 92
        }
    }
}

if ($didUpdate) {
    Write-Step "Refreshing desktop shortcut..." 96
    Update-LauncherWrapper $repoRoot
    Update-DesktopShortcutIcon $repoRoot
}

Write-Host ""
Write-Ok "Update complete. Restart Janus to use the new version." 100
Write-Status "done" "Update complete. Restarting..." "done" @{ progress = 100 }
exit 0
