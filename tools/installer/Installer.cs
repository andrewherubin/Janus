using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Net;

class Installer {
    static int Main(string[] args) {
        string exeName = Path.GetFileNameWithoutExtension(Environment.GetCommandLineArgs()[0]).ToLower();
        string repoName;
        string displayName;
        string folderName;

        if (exeName.Contains("iron") && exeName.Contains("charter")) {
            repoName = "iron-charter";
            displayName = "Iron Charter";
            folderName = "IronCharter";
        } else if (exeName.Contains("janus")) {
            repoName = "Janus";
            displayName = "Janus";
            folderName = "Janus";
        } else if (args.Length >= 2) {
            repoName = args[0];
            displayName = args.Length > 2 ? args[2] : args[0];
            folderName = repoName.Replace("-", "");
        } else {
            // Default: Janus
            repoName = "Janus";
            displayName = "Janus";
            folderName = "Janus";
        }

        string repoOwner = "andrewherubin";
        string defaultDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile), folderName);

        Console.WriteLine();
        Console.WriteLine("  " + displayName + " Setup");
        Console.WriteLine("  " + new string('=', displayName.Length + 6));
        Console.WriteLine();
        Console.WriteLine("  This will download and install " + displayName + " from");
        Console.WriteLine("  https://github.com/" + repoOwner + "/" + repoName);
        Console.WriteLine();
        Console.Write("  Install location [" + defaultDir + "]: ");
        string input = null;
        try { input = Console.ReadLine(); } catch { }
        string target = string.IsNullOrWhiteSpace(input) ? defaultDir : input.Trim().Trim('"');

        try {
            bool hasGit = HasCommand("git");
            if (Directory.Exists(target) && Directory.Exists(Path.Combine(target, ".git"))) {
                if (hasGit) {
                    Console.WriteLine();
                    Console.WriteLine("  Existing install found. Updating via git pull...");
                    Run("git", "-C \"" + target + "\" pull --ff-only", false);
                } else {
                    Console.WriteLine();
                    Console.WriteLine("  Existing install found. Downloading latest version...");
                    DownloadAndExtract(repoOwner, repoName, target);
                }
            } else if (hasGit && !Directory.Exists(target)) {
                Console.WriteLine();
                Console.WriteLine("  Cloning " + displayName + " (git)...");
                Run("git", "clone https://github.com/" + repoOwner + "/" + repoName + ".git \"" + target + "\"", true);
            } else {
                Console.WriteLine();
                Console.WriteLine("  Downloading " + displayName + "...");
                DownloadAndExtract(repoOwner, repoName, target);
            }

            string installCmd = Path.Combine(target, "install.cmd");
            if (!File.Exists(installCmd)) {
                Console.WriteLine();
                Console.WriteLine("  ERROR: install.cmd not found in " + target);
                Console.WriteLine("  The download may have failed or the repository layout changed.");
                Pause();
                return 1;
            }

            Console.WriteLine();
            Console.WriteLine("  Running installer...");
            Console.WriteLine();
            Process p = Process.Start(new ProcessStartInfo {
                FileName = "cmd.exe",
                Arguments = "/c \"" + installCmd + "\"",
                WorkingDirectory = target,
                UseShellExecute = false
            });
            if (p != null) { p.WaitForExit(); }

            Console.WriteLine();
            Console.WriteLine("  Setup complete.");
            Pause();
            return 0;
        } catch (Exception ex) {
            Console.WriteLine();
            Console.WriteLine("  ERROR: " + ex.Message);
            Console.WriteLine();
            Console.WriteLine("  You can also install manually:");
            Console.WriteLine("  1. Download https://github.com/" + repoOwner + "/" + repoName);
            Console.WriteLine("  2. Run install.cmd from the repo folder.");
            Pause();
            return 1;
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

    static void DownloadAndExtract(string owner, string repo, string target) {
        string url = "https://github.com/" + owner + "/" + repo + "/archive/refs/heads/main.zip";
        string tempZip = Path.Combine(Path.GetTempPath(), repo + "-setup-" + Guid.NewGuid().ToString("N") + ".zip");
        string tempExtract = Path.Combine(Path.GetTempPath(), repo + "-extract-" + Guid.NewGuid().ToString("N"));

        try {
            try {
                ServicePointManager.SecurityProtocol = (SecurityProtocolType)3072 | (SecurityProtocolType)768 | (SecurityProtocolType)192 | (SecurityProtocolType)48;
            } catch { }

            using (WebClient wc = new WebClient()) {
                wc.Headers.Add("User-Agent", repo + "-Setup");
                wc.DownloadFile(url, tempZip);
            }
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
