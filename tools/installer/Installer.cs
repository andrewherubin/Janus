using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

class Installer {
    const string RepoOwner = "andrewherubin";
    const string RepoName = "Janus";
    const string GodotVersion = "4.8";
    const string GodotUrl = "https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_win64.exe.zip";
    const string GodotExeName = "Godot_v4.8-stable_win64.exe";
    const string MainArchiveUrl = "https://github.com/andrewherubin/Janus/archive/refs/heads/main.zip";
    const string LatestReleaseUrl = "https://api.github.com/repos/andrewherubin/Janus/releases/latest";
    const string ReleaseBaseUrl = "https://github.com/andrewherubin/Janus/releases/download";

    static int Main(string[] args) {
        string defaultDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Janus", "game");
        Console.WriteLine();
        Console.WriteLine("  Janus Setup");
        Console.WriteLine("  ====================");
        Console.WriteLine();
        Console.WriteLine("  This will install Janus on this PC.");
        Console.WriteLine("  It prefers a checksum-verified versioned release from GitHub and");
        Console.WriteLine("  downloads Godot 4.8 if needed.");
        Console.WriteLine();
        Console.Write("  Install location [" + defaultDir + "]: ");
        string input = null;
        try { input = Console.ReadLine(); } catch { }
        string target = string.IsNullOrWhiteSpace(input) ? defaultDir : input.Trim().Trim('"');

        try {
            EnsureTls();
            InstallGameFiles(target);
            string godotExe = EnsureGodot(target);
            string launcher = CreateLauncher(target);
            CreateShortcut(launcher, target);

            Console.WriteLine();
            Console.WriteLine("  Setup complete.");
            Console.WriteLine("  Launch with: " + launcher);
            Console.WriteLine("  Or use the Desktop shortcut: Janus");
            Pause();
            return 0;
        } catch (Exception ex) {
            Console.WriteLine();
            Console.WriteLine("  ERROR: " + ex.Message);
            Console.WriteLine();
            Console.WriteLine("  Manual install:");
            Console.WriteLine("  1. Download https://github.com/andrewherubin/Janus/releases");
            Console.WriteLine("  2. Install Godot 4.8 stable");
            Console.WriteLine("  3. Run Godot with --path <repo-folder>");
            Pause();
            return 1;
        }
    }

    static void InstallGameFiles(string target) {
        bool hasGit = HasCommand("git");
        if (Directory.Exists(target) && Directory.Exists(Path.Combine(target, ".git"))) {
            if (hasGit) {
                Console.WriteLine();
                Console.WriteLine("  Existing git install found. Updating via git pull...");
                Run("git", "-C \"" + target + "\" pull --ff-only", true);
                return;
            }
            Console.WriteLine();
            Console.WriteLine("  Existing install found. Downloading latest version...");
            DownloadAndInstallLatest(target);
            return;
        }

        if (Directory.Exists(target)) {
            Console.WriteLine();
            Console.WriteLine("  Existing install found. Updating via release/fallback archive...");
            DownloadAndInstallLatest(target);
            return;
        }

        Console.WriteLine();
        DownloadAndInstallLatest(target);
    }

    static void DownloadAndInstallLatest(string target) {
        if (TryInstallFromRelease(target)) return;
        Console.WriteLine("  Versioned release artifact unavailable. Using documented main archive fallback (no checksum available).");
        DownloadAndExtractFallback(target);
    }

    static bool TryInstallFromRelease(string target) {
        string version = "";
        try {
            version = ParseReleaseVersion(FetchText(LatestReleaseUrl) ?? "");
        } catch {
            version = "";
        }
        if (version.Length == 0) {
            Console.WriteLine("  Could not read latest release version for release lookup.");
            return false;
        }
        string baseUrl = ReleaseBaseUrl + "/v" + version;
        string zipName = "Janus-" + version + ".zip";
        string manifestName = "Janus-" + version + ".json";
        string checksumsName = "SHA256SUMS.txt";
        string tempRoot = Path.Combine(Path.GetTempPath(), "Janus-release-" + Guid.NewGuid().ToString("N"));
        string zipPath = Path.Combine(tempRoot, zipName);
        string manifestPath = Path.Combine(tempRoot, manifestName);
        string checksumsPath = Path.Combine(tempRoot, checksumsName);
        string extractDir = Path.Combine(tempRoot, "extract");

        try {
            Directory.CreateDirectory(tempRoot);
            Console.WriteLine();
            Console.WriteLine("  Downloading versioned release " + version + "...");
            try {
                DownloadFile(baseUrl + "/" + checksumsName, checksumsPath);
                DownloadFile(baseUrl + "/" + manifestName, manifestPath);
                DownloadFile(baseUrl + "/" + zipName, zipPath);
            } catch (WebException ex) {
                if (IsNotFound(ex)) {
                    Console.WriteLine("  Versioned release artifact not found.");
                    return false;
                }
                Console.WriteLine("  Versioned release download failed: " + ex.Message);
                return false;
            }
            VerifyReleaseArtifacts(version, checksumsPath, manifestPath, zipPath);
            Console.WriteLine("  Release checksum and manifest verified. Extracting...");
            ZipFile.ExtractToDirectory(zipPath, extractDir);
            string versionFile = Path.Combine(extractDir, "VERSION");
            if (!File.Exists(versionFile) || File.ReadAllText(versionFile).Trim() != version) {
                throw new Exception("Extracted release VERSION does not match expected " + version);
            }
            if (!File.Exists(Path.Combine(extractDir, "project.godot"))) {
                throw new Exception("Extracted release is missing project.godot");
            }
            ApplyDirectoryWithBackup(extractDir, target);
            Console.WriteLine("  Extracted verified release " + version + " to: " + target);
            return true;
        } finally {
            try { if (Directory.Exists(tempRoot)) Directory.Delete(tempRoot, true); } catch { }
        }
    }

    static void VerifyReleaseArtifacts(string version, string checksumsPath, string manifestPath, string zipPath) {
        string zipName = "Janus-" + version + ".zip";
        string manifestName = "Janus-" + version + ".json";
        Dictionary<string, string> checksums = ParseChecksums(checksumsPath);
        if (!checksums.ContainsKey(zipName) || !checksums.ContainsKey(manifestName)) {
            throw new Exception("SHA256SUMS.txt does not cover release package and manifest.");
        }
        string zipSha = ComputeSha256(zipPath);
        string manifestSha = ComputeSha256(manifestPath);
        if (!string.Equals(checksums[zipName], zipSha, StringComparison.OrdinalIgnoreCase)) {
            throw new Exception("Release package checksum mismatch.");
        }
        if (!string.Equals(checksums[manifestName], manifestSha, StringComparison.OrdinalIgnoreCase)) {
            throw new Exception("Release manifest checksum mismatch.");
        }
        string manifestText = File.ReadAllText(manifestPath);
        long zipSize = new FileInfo(zipPath).Length;
        if (!Regex.IsMatch(manifestText, "\"schema_version\"\\s*:\\s*1\\b")) {
            throw new Exception("Unsupported release manifest schema.");
        }
        if (!Regex.IsMatch(manifestText, "\"format\"\\s*:\\s*\"" + Regex.Escape("janus-release-manifest") + "\"")) {
            throw new Exception("Unexpected release manifest format.");
        }
        if (!Regex.IsMatch(manifestText, "\"version\"\\s*:\\s*\"" + Regex.Escape(version) + "\"")) {
            throw new Exception("Release manifest version mismatch.");
        }
        if (!Regex.IsMatch(manifestText, "\"filename\"\\s*:\\s*\"" + Regex.Escape(zipName) + "\"")) {
            throw new Exception("Release manifest package filename mismatch.");
        }
        if (!Regex.IsMatch(manifestText, "\"size\"\\s*:\\s*" + zipSize.ToString() + "\\b")) {
            throw new Exception("Release manifest package size mismatch.");
        }
        if (!Regex.IsMatch(manifestText, "\"sha256\"\\s*:\\s*\"" + Regex.Escape(zipSha) + "\"")) {
            throw new Exception("Release manifest package checksum mismatch.");
        }
    }

    static Dictionary<string, string> ParseChecksums(string path) {
        Dictionary<string, string> entries = new Dictionary<string, string>();
        string[] lines = File.ReadAllLines(path);
        Regex pattern = new Regex("^([0-9a-f]{64})  (.+)$");
        foreach (string rawLine in lines) {
            string line = rawLine.TrimEnd('\r');
            if (line.Length == 0) continue;
            Match match = pattern.Match(line);
            if (!match.Success) throw new Exception("Invalid checksum line: " + line);
            string digest = match.Groups[1].Value;
            string name = match.Groups[2].Value;
            if (entries.ContainsKey(name)) throw new Exception("Duplicate checksum entry: " + name);
            entries[name] = digest;
        }
        return entries;
    }

    static string FetchText(string url) {
        using (WebClient wc = new WebClient()) {
            wc.Headers.Add("User-Agent", "Janus-Setup");
            return wc.DownloadString(url);
        }
    }

    static string ParseReleaseVersion(string responseText) {
        if (string.IsNullOrEmpty(responseText)) return "";
        Match match = Regex.Match(responseText, "\"tag_name\"\\s*:\\s*\"v?([^\"]+)\"");
        if (match.Success) return match.Groups[1].Value.Trim();
        string trimmed = responseText.Trim();
        if (Regex.IsMatch(trimmed, "^v?[0-9A-Za-z][0-9A-Za-z._+-]*$")) {
            return trimmed.StartsWith("v") ? trimmed.Substring(1) : trimmed;
        }
        return "";
    }

    static bool IsNotFound(WebException ex) {
        HttpWebResponse response = ex.Response as HttpWebResponse;
        return response != null && response.StatusCode == HttpStatusCode.NotFound;
    }

    static void DownloadAndExtractFallback(string target) {
        string tempZip = Path.Combine(Path.GetTempPath(), RepoName + "-setup-" + Guid.NewGuid().ToString("N") + ".zip");
        string tempExtract = Path.Combine(Path.GetTempPath(), RepoName + "-extract-" + Guid.NewGuid().ToString("N"));

        try {
            DownloadFile(MainArchiveUrl, tempZip);
            Console.WriteLine("  Download complete. Extracting...");

            if (Directory.Exists(tempExtract)) Directory.Delete(tempExtract, true);
            ZipFile.ExtractToDirectory(tempZip, tempExtract);

            string[] dirs = Directory.GetDirectories(tempExtract);
            string source = dirs.Length == 1 ? dirs[0] : tempExtract;
            ApplyDirectoryWithBackup(source, target);
            Console.WriteLine("  Extracted to: " + target);
        } finally {
            try { if (File.Exists(tempZip)) File.Delete(tempZip); } catch { }
            try { if (Directory.Exists(tempExtract)) Directory.Delete(tempExtract, true); } catch { }
        }
    }

    static bool ShouldSkipRelative(string relative) {
        string normalized = relative.Replace('\\', '/');
        if (normalized.StartsWith(".venv/") || normalized.StartsWith(".git/") || normalized.StartsWith(".godot/")) return true;
        if (normalized.StartsWith("tools/godot/")) return true;
        return false;
    }

    static void ApplyDirectoryWithBackup(string source, string target) {
        if (!Directory.Exists(target)) {
            DirectoryInfo parent = Directory.GetParent(target);
            if (parent != null && !parent.Exists) parent.Create();
            Directory.Move(source, target);
            return;
        }
        string backupRoot = Path.Combine(Path.GetTempPath(), "Janus-backup-" + Guid.NewGuid().ToString("N"));
        List<string[]> entries = new List<string[]>();
        try {
            Directory.CreateDirectory(backupRoot);
            string sourceFull = Path.GetFullPath(source);
            string[] files = Directory.GetFiles(sourceFull, "*", SearchOption.AllDirectories);
            foreach (string file in files) {
                string relative = file.Substring(sourceFull.Length).TrimStart(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);
                if (ShouldSkipRelative(relative)) continue;
                string dest = Path.Combine(target, relative);
                bool existed = File.Exists(dest);
                if (existed) {
                    string backupFile = Path.Combine(backupRoot, relative);
                    string backupParent = Path.GetDirectoryName(backupFile);
                    if (!string.IsNullOrEmpty(backupParent)) Directory.CreateDirectory(backupParent);
                    File.Copy(dest, backupFile, true);
                }
                entries.Add(new string[] { relative, existed ? "1" : "0" });
                string destParent = Path.GetDirectoryName(dest);
                if (!string.IsNullOrEmpty(destParent)) Directory.CreateDirectory(destParent);
                File.Copy(file, dest, true);
            }
        } catch (Exception ex) {
            for (int i = entries.Count - 1; i >= 0; i--) {
                string relative = entries[i][0];
                string dest = Path.Combine(target, relative);
                try {
                    if (entries[i][1] == "1") {
                        string backupFile = Path.Combine(backupRoot, relative);
                        if (File.Exists(backupFile)) {
                            string destParent = Path.GetDirectoryName(dest);
                            if (!string.IsNullOrEmpty(destParent)) Directory.CreateDirectory(destParent);
                            File.Copy(backupFile, dest, true);
                        }
                    } else if (File.Exists(dest)) {
                        File.Delete(dest);
                    }
                } catch { }
            }
            throw new Exception("Update failed; previous files were restored. " + ex.Message, ex);
        } finally {
            try { if (Directory.Exists(backupRoot)) Directory.Delete(backupRoot, true); } catch { }
        }
    }

    static string ComputeSha256(string path) {
        using (SHA256 sha = SHA256.Create())
        using (FileStream stream = File.OpenRead(path)) {
            return BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "").ToLowerInvariant();
        }
    }

    static string EnsureGodot(string target) {
        string toolsDir = Path.Combine(target, "tools", "godot", GodotVersion);
        string godotExe = Path.Combine(toolsDir, GodotExeName);
        if (File.Exists(godotExe)) {
            Console.WriteLine("  Godot 4.8 already present.");
            return godotExe;
        }

        Console.WriteLine();
        Console.WriteLine("  Downloading Godot " + GodotVersion + "...");
        Directory.CreateDirectory(toolsDir);
        string zipPath = Path.Combine(toolsDir, "godot.zip");
        DownloadFile(GodotUrl, zipPath);
        Console.WriteLine("  Extracting Godot...");
        ZipFile.ExtractToDirectory(zipPath, toolsDir);
        try { File.Delete(zipPath); } catch { }

        if (!File.Exists(godotExe)) {
            string[] exes = Directory.GetFiles(toolsDir, "Godot_v*win64*.exe", SearchOption.AllDirectories);
            if (exes.Length > 0) godotExe = exes[0];
        }
        if (!File.Exists(godotExe)) throw new Exception("Godot executable not found after download.");
        Console.WriteLine("  Godot installed: " + godotExe);
        return godotExe;
    }

    static string CreateLauncher(string target) {
        string launcher = Path.Combine(target, "Play Janus.cmd");
        string content = "@echo off\r\n"
            + "setlocal\r\n"
            + "if not exist \"%~dp0launch.vbs\" (\r\n"
            + "  echo Janus launcher is missing. Re-run Janus-Setup.exe to repair install.\r\n"
            + "  pause\r\n"
            + "  exit /b 1\r\n"
            + ")\r\n"
            + "wscript.exe //B //Nologo \"%~dp0launch.vbs\" %*\r\n"
            + "exit /b %ERRORLEVEL%\r\n";
        File.WriteAllText(launcher, content);
        Console.WriteLine("  Launcher created: " + launcher);
        return launcher;
    }

    static void CreateShortcut(string launcher, string target) {
        try {
            string desktop = Environment.GetFolderPath(Environment.SpecialFolder.Desktop);
            if (string.IsNullOrEmpty(desktop) || !Directory.Exists(desktop)) {
                Console.WriteLine("  Desktop folder not found; skipped shortcut.");
                return;
            }
            string shortcutPath = Path.Combine(desktop, "Janus.lnk");
            string iconPath = Path.Combine(target, "game", "assets", "janus.ico");
            string shortcutIcon = CacheBustedIcon(iconPath, target);
            string iconLine = File.Exists(shortcutIcon) ? "$s.IconLocation='" + shortcutIcon.Replace("'", "''") + ",0';" : "";
            string launchVbs = Path.Combine(target, "launch.vbs");
            string wscriptPath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.System), "wscript.exe");
            bool hiddenReady = File.Exists(launchVbs) && File.Exists(wscriptPath);
            string targetPath = hiddenReady ? wscriptPath : launcher;
            string argumentsLine = hiddenReady
                ? "$s.Arguments='//B //Nologo ' + [char]34 + '" + launchVbs.Replace("'", "''") + "' + [char]34;"
                : "";
            string ps = "$s=(New-Object -ComObject WScript.Shell).CreateShortcut('" + shortcutPath.Replace("'", "''") + "');"
                + "$s.TargetPath='" + targetPath.Replace("'", "''") + "';"
                + argumentsLine
                + "$s.WorkingDirectory='" + target.Replace("'", "''") + "';"
                + "$s.Description='Launch Janus';"
                + iconLine
                + "$s.Save()";
            Run("powershell", "-NoProfile -ExecutionPolicy Bypass -Command \"" + ps.Replace("\"", "\\\"") + "\"", false);
            if (File.Exists(shortcutPath)) {
                Console.WriteLine("  Desktop shortcut created: " + shortcutPath);
                try {
                    SHChangeNotify(0x00002000, 0x1005, shortcutPath, IntPtr.Zero);
                    SHChangeNotify(0x08000000, 0x0000, null, IntPtr.Zero);
                } catch { }
            }
            else Console.WriteLine("  Shortcut not created (non-fatal).");
        } catch (Exception ex) {
            Console.WriteLine("  Shortcut creation failed (non-fatal): " + ex.Message);
        }
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    static extern void SHChangeNotify(int eventId, uint flags, string item1, IntPtr item2);

    static string CacheBustedIcon(string iconPath, string target) {
        if (!File.Exists(iconPath)) return iconPath;
        try {
            string baseDir = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
            if (string.IsNullOrEmpty(baseDir)) baseDir = target;
            string iconsDir = Path.Combine(baseDir, "Janus", "icons");
            Directory.CreateDirectory(iconsDir);
            string stamp;
            using (SHA256 sha = SHA256.Create())
            using (FileStream stream = File.OpenRead(iconPath)) {
                stamp = BitConverter.ToString(sha.ComputeHash(stream)).Replace("-", "").ToLowerInvariant();
            }
            if (stamp.Length > 16) stamp = stamp.Substring(0, 16);
            string cachedIcon = Path.Combine(iconsDir, "janus-" + stamp + ".ico");
            if (!File.Exists(cachedIcon)) File.Copy(iconPath, cachedIcon, true);
            return cachedIcon;
        } catch {
            return iconPath;
        }
    }

    static bool HasCommand(string name) {
        try {
            Process p = Process.Start(new ProcessStartInfo {
                FileName = "where",
                Arguments = name,
                UseShellExecute = false,
                RedirectStandardOutput = true,
                RedirectStandardError = true,
                CreateNoWindow = true
            });
            if (p == null) return false;
            p.WaitForExit();
            return p.ExitCode == 0;
        } catch { return false; }
    }

    static void DownloadFile(string url, string destination) {
        using (WebClient wc = new WebClient()) {
            wc.Headers.Add("User-Agent", "Janus-Setup");
            wc.DownloadFile(url, destination);
        }
    }

    static void EnsureTls() {
        try {
            ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072 | (SecurityProtocolType)768 | (SecurityProtocolType)192 | (SecurityProtocolType)48;
        } catch { }
    }

    static void Run(string file, string args, bool throwOnFail) {
        Process p = Process.Start(new ProcessStartInfo {
            FileName = file,
            Arguments = args,
            UseShellExecute = false
        });
        if (p != null) {
            p.WaitForExit();
            if (throwOnFail && p.ExitCode != 0) throw new Exception(file + " exited with code " + p.ExitCode);
        }
    }

    static void Pause() {
        Console.WriteLine();
        Console.Write("  Press Enter to close...");
        try { Console.ReadLine(); } catch { }
    }
}
