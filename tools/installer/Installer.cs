using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Runtime.InteropServices;
using System.Security.Cryptography;

class Installer {
    const string RepoOwner = "andrewherubin";
    const string RepoName = "Janus";
    const string GodotVersion = "4.8";
    const string GodotUrl = "https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_win64.exe.zip";
    const string GodotExeName = "Godot_v4.8-stable_win64.exe";

    static int Main(string[] args) {
        string defaultDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Janus", "game");
        Console.WriteLine();
        Console.WriteLine("  Janus Setup");
        Console.WriteLine("  ====================");
        Console.WriteLine();
        Console.WriteLine("  This will install Janus on this PC.");
        Console.WriteLine("  It downloads the game files from GitHub and Godot 4.8 (if needed).");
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
            Console.WriteLine("  1. Download https://github.com/andrewherubin/Janus");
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
                Console.WriteLine("  Existing install found. Updating via git pull...");
                Run("git", "-C \"" + target + "\" pull --ff-only", false);
                return;
            }
            Console.WriteLine();
            Console.WriteLine("  Existing install found. Downloading latest version...");
            DownloadAndExtractRepo(target);
            return;
        }

        if (hasGit && !Directory.Exists(target)) {
            Console.WriteLine();
            Console.WriteLine("  Cloning Janus (git)...");
            Run("git", "clone https://github.com/" + RepoOwner + "/" + RepoName + ".git \"" + target + "\"", false);
            if (Directory.Exists(Path.Combine(target, ".git"))) return;
            Console.WriteLine("  Git clone failed, falling back to zip download...");
        }

        Console.WriteLine();
        Console.WriteLine("  Downloading Janus...");
        DownloadAndExtractRepo(target);
    }

    static void DownloadAndExtractRepo(string target) {
        string url = "https://github.com/" + RepoOwner + "/" + RepoName + "/archive/refs/heads/main.zip";
        string tempZip = Path.Combine(Path.GetTempPath(), RepoName + "-setup-" + Guid.NewGuid().ToString("N") + ".zip");
        string tempExtract = Path.Combine(Path.GetTempPath(), RepoName + "-extract-" + Guid.NewGuid().ToString("N"));

        try {
            DownloadFile(url, tempZip);
            Console.WriteLine("  Download complete. Extracting...");

            if (Directory.Exists(tempExtract)) Directory.Delete(tempExtract, true);
            ZipFile.ExtractToDirectory(tempZip, tempExtract);

            string[] dirs = Directory.GetDirectories(tempExtract);
            string source = dirs.Length == 1 ? dirs[0] : tempExtract;

            if (Directory.Exists(target)) {
                CopyDirectory(source, target);
            } else {
                DirectoryInfo parent = Directory.GetParent(target);
                if (parent != null && !parent.Exists) parent.Create();
                Directory.Move(source, target);
            }
            Console.WriteLine("  Extracted to: " + target);
        } finally {
            try { if (File.Exists(tempZip)) File.Delete(tempZip); } catch { }
            try { if (Directory.Exists(tempExtract)) Directory.Delete(tempExtract, true); } catch { }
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
            // Try to find exe in extracted folder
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

    static void CopyDirectory(string source, string dest) {
        Directory.CreateDirectory(dest);
        foreach (string file in Directory.GetFiles(source)) {
            string destFile = Path.Combine(dest, Path.GetFileName(file));
            File.Copy(file, destFile, true);
        }
        foreach (string dir in Directory.GetDirectories(source)) {
            string name = Path.GetFileName(dir);
            if (name.Equals(".venv", StringComparison.OrdinalIgnoreCase)) continue;
            if (name.Equals(".git", StringComparison.OrdinalIgnoreCase)) continue;
            if (name.Equals(".godot", StringComparison.OrdinalIgnoreCase)) continue;
            CopyDirectory(dir, Path.Combine(dest, name));
        }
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
