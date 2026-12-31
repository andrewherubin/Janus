# Janus - Windows update script
# Updates a git install via git pull, or applies a verified versioned release
# archive over a zip/git install. Falls back to the documented main archive
# fallback when no release artifact is available. Never resets git history and
# rolls back file changes if applying an update fails.
# Supports -CheckOnly for the boot screen's asynchronous update check.

[CmdletBinding()]
param(
    [switch]$Force,
    [switch]$SkipVerify,
    [switch]$SkipPostSteps,
    [switch]$CheckOnly,
    [switch]$RefreshShortcutOnly,
    [string]$StatusFile = "",
    [string]$RunId = "",
    [string]$ProjectRoot = "",
    [string]$ReleaseBaseUrl = "https://github.com/andrewherubin/Janus/releases/download",
    [string]$MainArchiveUrl = "https://github.com/andrewherubin/Janus/archive/refs/heads/main.zip",
    [string]$RemoteVersionUrl = "https://api.github.com/repos/andrewherubin/Janus/releases/latest"
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
$env:GIT_TERMINAL_PROMPT = "0"

# When Windows PowerShell 5.1 is launched from a PowerShell 7 session it can
# inherit PSModulePath entries containing incompatible PowerShell 7 modules
# (Get-FileHash/Expand-Archive/Invoke-WebRequest then fail to auto-load). Keep
# the desktop edition on its own built-in module paths.
if ($PSVersionTable.PSEdition -eq "Desktop") {
    $desktopModules = @()
    if ($env:SystemRoot) { $desktopModules += (Join-Path $env:SystemRoot "system32\WindowsPowerShell\v1.0\Modules") }
    if ($env:ProgramFiles) { $desktopModules += (Join-Path $env:ProgramFiles "WindowsPowerShell\Modules") }
    if ($desktopModules.Count -gt 0) {
        $env:PSModulePath = ($desktopModules -join ";")
    }
}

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

function Resolve-LocalSourcePath([string]$Location) {
    if (-not $Location) { return $null }
    if ($Location -match '^file://') {
        try {
            return ([System.Uri]$Location).LocalPath
        } catch {
            return $null
        }
    }
    if ($Location -notmatch '^[a-zA-Z][a-zA-Z0-9+.-]*://' -and (Test-Path -LiteralPath $Location)) {
        return (Resolve-Path -LiteralPath $Location).Path
    }
    return $null
}

function Get-RemoteText([string]$Location, [int]$TimeoutSec = 8) {
    $local = Resolve-LocalSourcePath $Location
    if ($local) {
        return [System.IO.File]::ReadAllText($local)
    }
    if ($Location -match '^file://' -or $Location -notmatch '^[a-zA-Z][a-zA-Z0-9+.-]*://') {
        throw "Local update source not found: $Location"
    }
    Enable-Tls
    $request = [System.Net.WebRequest]::Create($Location)
    if (-not ($request -is [System.Net.HttpWebRequest])) {
        throw "Unsupported update URL: $Location"
    }
    $http = [System.Net.HttpWebRequest]$request
    $http.UserAgent = "Janus-Updater"
    $http.Timeout = $TimeoutSec * 1000
    $response = $http.GetResponse()
    try {
        $stream = $response.GetResponseStream()
        $reader = New-Object System.IO.StreamReader($stream)
        try {
            return $reader.ReadToEnd()
        } finally {
            $reader.Close()
            $stream.Close()
        }
    } finally {
        $response.Close()
    }
}

function Get-LocalVersion([string]$Root) {
    $versionPath = Join-Path $Root "VERSION"
    if (-not (Test-Path -LiteralPath $versionPath)) { return "" }
    try {
        return ([System.IO.File]::ReadAllText($versionPath)).Trim()
    } catch {
        return ""
    }
}

function ConvertFrom-ReleaseMetadata([string]$ResponseText) {
    if (-not $ResponseText) { return "" }
    $match = [regex]::Match($ResponseText, '"tag_name"\s*:\s*"v?([^"]+)"')
    if ($match.Success) { return $match.Groups[1].Value.Trim() }
    $trimmed = $ResponseText.Trim()
    if ($trimmed -match '^v?[0-9A-Za-z][0-9A-Za-z._+-]*$') {
        if ($trimmed.StartsWith("v")) { return $trimmed.Substring(1) }
        return $trimmed
    }
    return ""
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
    $local = Resolve-LocalSourcePath $Url
    if ($local) {
        $parent = Split-Path -Parent $Destination
        if ($parent -and -not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
        Copy-Item -LiteralPath $local -Destination $Destination -Force
        $item = Get-Item -LiteralPath $Destination
        if ($ProgressEnd -gt $ProgressStart) {
            Write-Status "download" ("Copied update artifact ({0:N1} MB)" -f ($item.Length / 1MB)) "running" @{ progress = $ProgressEnd }
        }
        return [int64]$item.Length
    }
    if ($Url -match '^file://' -or $Url -notmatch '^[a-zA-Z][a-zA-Z0-9+.-]*://') {
        throw "Local update source not found: $Url"
    }
    Enable-Tls
    $webRequest = [System.Net.WebRequest]::Create($Url)
    if (-not ($webRequest -is [System.Net.HttpWebRequest])) {
        throw "Unsupported update URL: $Url"
    }
    $request = [System.Net.HttpWebRequest]$webRequest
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

function Read-ChecksumsFile([string]$Path) {
    $entries = @{}
    foreach ($line in (Get-Content -LiteralPath $Path -ErrorAction Stop)) {
        if (-not $line) { continue }
        if ($line -notmatch '^([0-9a-f]{64})  (.+)$') {
            throw "Invalid checksum line: $line"
        }
        $digest = $Matches[1]
        $name = $Matches[2]
        if ($entries.ContainsKey($name)) {
            throw "Duplicate checksum entry: $name"
        }
        $entries[$name] = $digest
    }
    return $entries
}

function Test-SafeRelativePackagePath([string]$PathValue) {
    if (-not $PathValue) { return $false }
    if ($PathValue.StartsWith("/") -or $PathValue.Contains("\")) { return $false }
    $parts = $PathValue.Split("/")
    foreach ($part in $parts) {
        if (-not $part -or $part -eq "." -or $part -eq "..") { return $false }
    }
    $blocked = @(".git", ".godot", ".venv", ".worktrees", "dist", "__pycache__", ".pytest_cache", "htmlcov")
    foreach ($part in $parts) {
        if ($blocked -contains $part) { return $false }
    }
    return $true
}

function Try-Get-ReleaseUpdate {
    param(
        [string]$Version,
        [string]$ReleaseBaseUrlValue,
        [string]$TempRoot
    )
    if (-not $Version) { return $null }
    $base = $ReleaseBaseUrlValue.TrimEnd('/')
    $urlPrefix = "$base/v$Version"
    $zipName = "Janus-$Version.zip"
    $manifestName = "Janus-$Version.json"
    $checksumsName = "SHA256SUMS.txt"
    $zipPath = Join-Path $TempRoot $zipName
    $manifestPath = Join-Path $TempRoot $manifestName
    $checksumsPath = Join-Path $TempRoot $checksumsName
    try {
        Write-Step "Downloading versioned release $Version..." 12
        [void](Download-FileWithProgress -Url "$urlPrefix/$checksumsName" -Destination $checksumsPath -ProgressStart 12 -ProgressEnd 13)
        [void](Download-FileWithProgress -Url "$urlPrefix/$manifestName" -Destination $manifestPath -ProgressStart 13 -ProgressEnd 15)
        [void](Download-FileWithProgress -Url "$urlPrefix/$zipName" -Destination $zipPath -ProgressStart 15 -ProgressEnd 55)
        Write-Ok "Release download complete" 55
        $checksums = Read-ChecksumsFile $checksumsPath
        if (-not $checksums.ContainsKey($zipName) -or -not $checksums.ContainsKey($manifestName)) {
            throw "Checksum file does not cover release package and manifest."
        }
        $zipSha = Get-Sha256Hex $zipPath
        $manifestSha = Get-Sha256Hex $manifestPath
        if ($zipSha -ne $checksums[$zipName]) {
            throw "Release package checksum mismatch."
        }
        if ($manifestSha -ne $checksums[$manifestName]) {
            throw "Release manifest checksum mismatch."
        }
        $manifest = (Get-Content -LiteralPath $manifestPath -Raw) | ConvertFrom-Json
        if ([int]$manifest.schema_version -ne 1 -or [string]$manifest.format -ne "janus-release-manifest") {
            throw "Unsupported release manifest format."
        }
        if ([string]$manifest.version -ne $Version) {
            throw "Release manifest version mismatch."
        }
        if ([string]$manifest.package.filename -ne $zipName) {
            throw "Release manifest package filename mismatch."
        }
        if ([int64]$manifest.package.size -ne (Get-Item -LiteralPath $zipPath).Length) {
            throw "Release manifest package size mismatch."
        }
        if ([string]$manifest.package.sha256 -ne $zipSha) {
            throw "Release manifest package checksum mismatch."
        }
        return @{
            Source = "release"
            Version = $Version
            ZipPath = $zipPath
            ManifestPath = $manifestPath
            Manifest = $manifest
        }
    } catch {
        $message = $_.Exception.Message
        if ($message -match '(?i)checksum|manifest|unsupported release|duplicate checksum|invalid checksum') {
            throw "Release verification failed: $message"
        }
        Write-Warn "Versioned release artifact unavailable ($message); using documented fallback." 12
        return $null
    }
}

function Start-UpdateBackup([string]$BackupRoot) {
    if (Test-Path -LiteralPath $BackupRoot) {
        Remove-Item -LiteralPath $BackupRoot -Recurse -Force
    }
    New-Item -ItemType Directory -Path $BackupRoot -Force | Out-Null
    return @{
        Root = $BackupRoot
        Entries = New-Object System.Collections.ArrayList
        Seen = @{}
    }
}

function Backup-TargetFile([hashtable]$Transaction, [string]$TargetRoot, [string]$RelativePath) {
    $rel = $RelativePath.Replace("/", "\").TrimStart("\")
    $key = $rel.ToLowerInvariant()
    if ($Transaction.Seen.ContainsKey($key)) { return }
    $Transaction.Seen[$key] = $true
    $dest = Join-Path $TargetRoot $rel
    if (Test-Path -LiteralPath $dest -PathType Leaf) {
        $backup = Join-Path $Transaction.Root $rel
        $parent = Split-Path -Parent $backup
        if ($parent -and -not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
        Copy-Item -LiteralPath $dest -Destination $backup -Force
        [void]$Transaction.Entries.Add(@{ Rel = $rel; Existed = $true })
    } elseif (-not (Test-Path -LiteralPath $dest)) {
        [void]$Transaction.Entries.Add(@{ Rel = $rel; Existed = $false })
    } else {
        throw "Cannot update path because a directory exists there: $rel"
    }
}

function Restore-UpdateBackup([hashtable]$Transaction, [string]$TargetRoot) {
    for ($i = $Transaction.Entries.Count - 1; $i -ge 0; $i--) {
        $entry = $Transaction.Entries[$i]
        $dest = Join-Path $TargetRoot ([string]$entry.Rel)
        if ($entry.Existed) {
            $backup = Join-Path $Transaction.Root ([string]$entry.Rel)
            if (Test-Path -LiteralPath $backup -PathType Leaf) {
                $parent = Split-Path -Parent $dest
                if ($parent -and -not (Test-Path -LiteralPath $parent)) {
                    New-Item -ItemType Directory -Path $parent -Force | Out-Null
                }
                Copy-Item -LiteralPath $backup -Destination $dest -Force
            }
        } elseif (Test-Path -LiteralPath $dest -PathType Leaf) {
            Remove-Item -LiteralPath $dest -Force -ErrorAction SilentlyContinue
        }
    }
}

function Apply-VerifiedReleasePackage {
    param(
        [hashtable]$ReleaseUpdate,
        [string]$TargetRoot,
        [string]$TempRoot
    )
    $extractDir = Join-Path $TempRoot "release-extract"
    if (Test-Path -LiteralPath $extractDir) { Remove-Item -LiteralPath $extractDir -Recurse -Force }
    Write-Step "Extracting update..." 60
    Expand-Archive -LiteralPath $ReleaseUpdate.ZipPath -DestinationPath $extractDir -Force
    $manifest = $ReleaseUpdate.Manifest
    $records = @($manifest.files)
    if ($records.Count -lt 1) {
        throw "Release manifest contains no files."
    }
    Write-Step "Verifying release files..." 66
    foreach ($record in $records) {
        $relative = [string]$record.path
        if (-not (Test-SafeRelativePackagePath $relative)) {
            throw "Unsafe release path: $relative"
        }
        $source = Join-Path $extractDir ($relative.Replace("/", "\"))
        if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
            throw "Release archive is missing $relative"
        }
        if ((Get-Item -LiteralPath $source).Length -ne [int64]$record.size) {
            throw "Release file size mismatch: $relative"
        }
        if ((Get-Sha256Hex $source) -ne [string]$record.sha256) {
            throw "Release file checksum mismatch: $relative"
        }
    }
    $transaction = Start-UpdateBackup (Join-Path $TempRoot "backup")
    try {
        Write-Step "Applying update..." 70
        foreach ($record in $records) {
            $relative = [string]$record.path
            $source = Join-Path $extractDir ($relative.Replace("/", "\"))
            $dest = Join-Path $TargetRoot ($relative.Replace("/", "\"))
            Backup-TargetFile $transaction $TargetRoot $relative
            $parent = Split-Path -Parent $dest
            if ($parent -and -not (Test-Path -LiteralPath $parent)) {
                New-Item -ItemType Directory -Path $parent -Force | Out-Null
            }
            Copy-Item -LiteralPath $source -Destination $dest -Force -ErrorAction Stop
            if ((Get-Sha256Hex $dest) -ne [string]$record.sha256) {
                throw "Applied file checksum mismatch: $relative"
            }
        }
        Write-Ok "Files updated (verified release $($ReleaseUpdate.Version))" 82
        return $transaction
    } catch {
        Write-Status "rollback" "Restoring previous files..." "running" @{ progress = 80 }
        try {
            Restore-UpdateBackup $transaction $TargetRoot
            throw "Update failed; previous files were restored: $($_.Exception.Message)"
        } catch {
            throw
        }
    }
}

function Copy-Tree {
    param(
        [string]$Source,
        [string]$Dest,
        [hashtable]$Transaction = $null
    )
    if (-not (Test-Path -LiteralPath $Dest)) { New-Item -ItemType Directory -Path $Dest -Force | Out-Null }
    $sourceRoot = (Resolve-Path -LiteralPath $Source).Path.TrimEnd("\")
    $files = @(Get-ChildItem -LiteralPath $sourceRoot -Recurse -File -Force)
    foreach ($file in $files) {
        $relative = $file.FullName.Substring($sourceRoot.Length).TrimStart("\")
        $parts = $relative.Split("\")
        if ($parts.Length -gt 0 -and ($parts[0] -eq ".venv" -or $parts[0] -eq ".git" -or $parts[0] -eq ".godot")) { continue }
        if ($parts.Length -gt 1 -and $parts[0] -eq "tools" -and $parts[1] -eq "godot") { continue }
        if ($Transaction -ne $null) {
            Backup-TargetFile $Transaction $Dest $relative
        }
        $target = Join-Path $Dest $relative
        $parent = Split-Path -Parent $target
        if ($parent -and -not (Test-Path -LiteralPath $parent)) {
            New-Item -ItemType Directory -Path $parent -Force | Out-Null
        }
        Copy-Item -LiteralPath $file.FullName -Destination $target -Force -ErrorAction Stop
    }
}

function Apply-FallbackMainArchive {
    param(
        [string]$ArchiveUrl,
        [string]$TargetRoot,
        [string]$TempRoot,
        [string]$Version = ""
    )
    $tempZip = Join-Path $TempRoot "Janus-main-fallback.zip"
    $tempExtract = Join-Path $TempRoot "fallback-extract"
    Write-Step "Downloading main archive fallback (unverified fallback)..." 15
    [void](Download-FileWithProgress -Url $ArchiveUrl -Destination $tempZip -ProgressStart 15 -ProgressEnd 55)
    Write-Ok "Download complete" 55
    if (Test-Path -LiteralPath $tempExtract) { Remove-Item -LiteralPath $tempExtract -Recurse -Force }
    Write-Step "Extracting update..." 60
    Expand-Archive -LiteralPath $tempZip -DestinationPath $tempExtract -Force
    $dirs = @(Get-ChildItem -LiteralPath $tempExtract -Directory)
    $source = if ($dirs.Count -eq 1) { $dirs[0].FullName } else { $tempExtract }
    $transaction = Start-UpdateBackup (Join-Path $TempRoot "backup")
    try {
        Write-Step "Applying update..." 70
        Copy-Tree -Source $source -Dest $TargetRoot -Transaction $transaction
        if ($Version) {
            $versionPath = Join-Path $TargetRoot "VERSION"
            Backup-TargetFile $transaction $TargetRoot "VERSION"
            $encoding = New-Object System.Text.UTF8Encoding($false)
            [System.IO.File]::WriteAllText($versionPath, $Version + "`n", $encoding)
        }
        Write-Ok "Files updated (main archive fallback; no checksum available)" 82
        return $transaction
    } catch {
        Write-Status "rollback" "Restoring previous files..." "running" @{ progress = 80 }
        Restore-UpdateBackup $transaction $TargetRoot
        throw "Update failed; previous files were restored: $($_.Exception.Message)"
    }
}

function Get-ShortcutIconPath([string]$Root) {
    # Windows caches shortcut icons by path. Copy the current icon to a
    # content-hashed filename so a new emblem always gets a fresh cache entry.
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
        $remoteVersion = ConvertFrom-ReleaseMetadata (Get-RemoteText $RemoteVersionUrl 8)
        if (-not $remoteVersion) {
            throw "Latest release metadata did not contain a tag_name."
        }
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

$localVersion = Get-LocalVersion $repoRoot
$remoteVersion = ""
try {
    $remoteVersion = ConvertFrom-ReleaseMetadata (Get-RemoteText $RemoteVersionUrl 8)
} catch {
    $remoteVersion = ""
}

function Test-UpdaterGeneratedDirtyPath([string]$PathValue) {
    $normalized = $PathValue.Trim().Replace('\', '/')
    if ($normalized.StartsWith('"') -and $normalized.EndsWith('"') -and $normalized.Length -ge 2) {
        $normalized = $normalized.Substring(1, $normalized.Length - 2)
    }
    if (-not $normalized) { return $false }
    # Local runtime/update artifacts that should never block in-game updates.
    # These are generated on the user's machine (Godot download, updater status
    # files, launcher refresh) and are safe to overlay.
    $allowed = @(
        '^tools/godot(/|$)',
        '^\.godot(/|$)',
        '^update-status\.json$',
        '^update-check\.json$',
        '^Play Janus\.cmd$',
        '^Play-Janus\.cmd$',
        '^launch\.cmd$',
        '^launch\.ps1$',
        '^launch\.vbs$',
        '^launch-hidden\.vbs$',
        '^update\.cmd$',
        '^update\.ps1$',
        '^install\.cmd$',
        '^install\.ps1$',
        '^VERSION$'
    )
    foreach ($pattern in $allowed) {
        if ($normalized -match $pattern) { return $true }
    }
    return $false
}

function Get-BlockingGitDirtyPaths([string]$StatusOutput) {
    $blocking = @()
    foreach ($line in ($StatusOutput -split "`n")) {
        $entry = $line.TrimEnd("`r")
        if (-not $entry) { continue }
        # Porcelain format: XY <path> or XY <orig> -> <path>
        $pathValue = $entry
        if ($entry.Length -gt 3) {
            $pathValue = $entry.Substring(3)
        }
        if ($pathValue -match ' -> ') {
            $pathValue = ($pathValue -split ' -> ')[-1]
        }
        $pathValue = $pathValue.Trim()
        if (-not (Test-UpdaterGeneratedDirtyPath $pathValue)) {
            $blocking += $pathValue
        }
    }
    return @($blocking)
}

$hasGit = (Test-Path -LiteralPath (Join-Path $repoRoot ".git")) -and (Has-Command "git")
$gitDirty = $false
$gitBlockingDirty = @()
if ($hasGit) {
    $statusRes = Invoke-Process -FilePath "git" -Arguments @("status", "--porcelain", "--untracked-files=all") -TimeoutMs 10000 -WorkingDirectory $repoRoot
    if ($statusRes.ExitCode -ne 0) { $hasGit = $false }
    elseif ($statusRes.StdOut.Trim().Length -gt 0) {
        $gitDirty = $true
        $gitBlockingDirty = @(Get-BlockingGitDirtyPaths $statusRes.StdOut)
        if ($gitBlockingDirty.Count -eq 0) {
            Write-Warn "Local updater/runtime artifacts detected in git status; continuing update (no user source edits detected)." 6
            $gitDirty = $false
        }
    }
}
if ($hasGit -and $gitDirty -and -not $Force) {
    $preview = ($gitBlockingDirty | Select-Object -First 5) -join ", "
    Fail "Local changes detected in $repoRoot ($preview). Update cancelled to protect your edits. Commit or stash them, or run update.cmd -Force to overlay the update (without resetting git)."
}

$tempRoot = Join-Path $env:TEMP ("Janus-update-" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $tempRoot -Force | Out-Null
$transaction = $null
$updateSource = ""
$didUpdate = $false

try {
    $releaseUpdate = Try-Get-ReleaseUpdate -Version $remoteVersion -ReleaseBaseUrlValue $ReleaseBaseUrl -TempRoot $tempRoot
    if ($releaseUpdate -ne $null) {
        $transaction = Apply-VerifiedReleasePackage -ReleaseUpdate $releaseUpdate -TargetRoot $repoRoot -TempRoot $tempRoot
        $didUpdate = $true
        $updateSource = "release:" + $remoteVersion
    } elseif ($hasGit -and -not $gitDirty) {
        Write-Step "Git install detected - fetching latest" 10
        $fetch = Invoke-Process -FilePath "git" -Arguments @("fetch", "--prune", "origin") -TimeoutMs 60000 -WorkingDirectory $repoRoot
        if ($fetch.ExitCode -ne 0) {
            Write-Warn "git fetch failed; trying git pull..." 15
        } elseif ($fetch.TimedOut) {
            Write-Warn "git fetch timed out; trying git pull..." 15
        } else {
            Write-Step "Git install detected - pulling latest files" 20
        }
        $pull = Invoke-Process -FilePath "git" -Arguments @("pull", "--ff-only") -TimeoutMs 180000 -WorkingDirectory $repoRoot
        if ($pull.StdOut) { Write-Host $pull.StdOut.TrimEnd() }
        if ($pull.ExitCode -eq 0) {
            Write-Ok "Git pull complete" 82
            $didUpdate = $true
            $updateSource = "git"
        } else {
            if ($pull.TimedOut) {
                Write-Warn "git pull timed out. Falling back to main archive overlay..." 20
            } else {
                Write-Warn "git pull failed (local changes or conflict). Falling back to main archive overlay without resetting git..." 20
            }
            $transaction = Apply-FallbackMainArchive -ArchiveUrl $MainArchiveUrl -TargetRoot $repoRoot -TempRoot $tempRoot -Version $remoteVersion
            $didUpdate = $true
            $updateSource = "main_archive_fallback"
        }
    } else {
        if ($hasGit -and $gitDirty) {
            Write-Warn "Local changes present (-Force): applying main archive overlay without resetting git..." 20
        }
        $transaction = Apply-FallbackMainArchive -ArchiveUrl $MainArchiveUrl -TargetRoot $repoRoot -TempRoot $tempRoot -Version $remoteVersion
        $didUpdate = $true
        $updateSource = "main_archive_fallback"
    }
} catch {
    $failureMessage = $_.Exception.Message
    if (-not $failureMessage) { $failureMessage = "Update failed." }
    if ($transaction -ne $null) {
        try { Restore-UpdateBackup $transaction $repoRoot } catch { }
    }
    Fail $failureMessage
} finally {
    if (Test-Path -LiteralPath $tempRoot) {
        try { Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue } catch { }
    }
}

if (-not $didUpdate) {
    Fail "Update did not apply any files."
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

if (-not $SkipPostSteps) {
    $venvPython = Join-Path $repoRoot ".venv\Scripts\python.exe"
    if (-not $SkipVerify -and (Test-Path -LiteralPath $venvPython) -and (Test-Path -LiteralPath (Join-Path $repoRoot "tools\dev.py"))) {
        Write-Step "Verifying (dev environment)" 86
        $verify = Invoke-Process -FilePath $venvPython -Arguments @((Join-Path $repoRoot "tools\dev.py"), "verify") -TimeoutMs 180000 -WorkingDirectory $repoRoot
        if ($verify.ExitCode -ne 0) { Write-Warn "Verification failed (update files were applied)." 88 }
    }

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
}

Write-Host ""
Write-Ok "Update complete. Restart Janus to use the new version." 100
Write-Status "done" "Update complete. Restarting..." "done" @{ progress = 100; source = $updateSource }
exit 0
