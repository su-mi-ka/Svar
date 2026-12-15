using System;
using System.Diagnostics;
using System.IO;
using System.Text;

// Console launcher for Windows. Only two generated paths cross the MSYS
// command-line boundary. Source, arguments, and standard input stay separate.
internal static class Svar {
    private static int Main(string[] args) {
        string argumentFile = null;
        try {
            string bin = AppDomain.CurrentDomain.BaseDirectory;
            string bridge = Path.Combine(bin, "svar-launch.sh");
            if (!File.Exists(bridge) || !File.Exists(Path.Combine(bin, "svar")))
                throw new FileNotFoundException("Keep svar.exe beside svar and svar-launch.sh.");
            string bash = Environment.GetEnvironmentVariable("SVAR_BASH");
            if (String.IsNullOrEmpty(bash)) {
                foreach (string root in new [] { Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
                        Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),
                        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs") }) {
                    string candidate = Path.Combine(root, @"Git\bin\bash.exe");
                    if (File.Exists(candidate)) { bash = candidate; break; }
                }
            }
            if (String.IsNullOrEmpty(bash) || !File.Exists(bash))
                throw new FileNotFoundException("Git Bash is required. Set SVAR_BASH to the full path to bash.exe.");
            argumentFile = Path.Combine(Path.GetTempPath(), "svar-" + Guid.NewGuid().ToString("N") + ".args");
            using (var output = new FileStream(argumentFile, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            using (var writer = new StreamWriter(output, new UTF8Encoding(false, true))) {
                foreach (string arg in args) { writer.Write(arg); writer.Write('\0'); }
            }
            var start = new ProcessStartInfo(bash, "--noprofile --norc " + QuotePath(bridge) + " " + QuotePath(argumentFile));
            start.UseShellExecute = false;
            using (Process child = Process.Start(start)) {
                child.WaitForExit();
                return child.ExitCode;
            }
        } catch (Exception error) {
            Console.Error.WriteLine("svar: " + error.Message);
            return 4;
        } finally {
            if (argumentFile != null && File.Exists(argumentFile)) File.Delete(argumentFile);
        }
    }

    // Windows filenames cannot contain double quotes. Forward slashes also
    // avoid the Windows trailing-backslash rule at the closing quote.
    private static string QuotePath(string path) {
        return "\"" + path.Replace('\\', '/') + "\"";
    }
}
