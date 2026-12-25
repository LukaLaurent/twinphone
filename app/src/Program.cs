using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Twinphone")]
[assembly: AssemblyVersion("1.2.0.0")]

namespace Twinphone
{
    public static class Program
    {
        private static string Id { get { return Test ? "Local\\Twinphone-test" : "Local\\Twinphone-6c1f2e88"; } }
        public const string ServerVersion = "5.0.1";
        internal static string Script;
        internal static string Root;
        internal static string AppDir;
        internal static string AppRoot { get { return Path.GetDirectoryName(AppDir); } }
        internal static bool Test { get { return !string.IsNullOrEmpty(Environment.GetEnvironmentVariable("TWINPHONE_HOME")); } }
        internal static readonly bool Demo = Environment.GetEnvironmentVariable("TWINPHONE_DEMO") == "1";

        internal static readonly bool PhoneKeyboard = Environment.GetEnvironmentVariable("TWINPHONE_PHONEKEYS") == "1";

        public static string Version
        {
            get { Version v = typeof(Program).Assembly.GetName().Version; return v.Major + "." + v.Minor + "." + v.Build; }
        }

        internal static string DataDir { get { return Path.Combine(Root, "data"); } }
        internal static string LogsDir { get { return Path.Combine(Root, "logs"); } }

        internal static string LauncherExe { get { return Path.Combine(Environment.SystemDirectory, "conhost.exe"); } }

        internal static string LauncherArgs { get { return ArgsFor(Script); } }

        internal static string ArgsFor(string script)
        {
            return "--headless \"" + Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe") +
                       "\" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\"";
        }

        internal static string LaunchCommand { get { return "\"" + LauncherExe + "\" " + LauncherArgs; } }

        public static int RunFromScript(string scriptPath, string[] args)
        {
            Script = scriptPath;
            AppDir = Path.GetDirectoryName(scriptPath);
            string home = Environment.GetEnvironmentVariable("TWINPHONE_HOME");
            Root = string.IsNullOrEmpty(home) ? Path.GetDirectoryName(AppDir) : home;
            try { Native.SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch { }

            List<string> a = new List<string>(args ?? new string[0]);
            if (a.Contains("--exit")) { Signal(Id + "-exit"); return 0; }
            int render = a.IndexOf("--render-ui");
            if (render >= 0 && render + 1 < a.Count) { DevTools.Render(a[render + 1]); return 0; }
            int assets = a.IndexOf("--write-assets");
            if (assets >= 0 && assets + 1 < a.Count) { Install.WriteAssets(a[assets + 1]); return 0; }
            int serve = a.IndexOf("--servetest");
            if (serve >= 0) Environment.Exit(DevTools.ServeTest(15));
            int test = a.IndexOf("--selftest");
            if (test >= 0) Environment.Exit(DevTools.SelfTest(test + 1 < a.Count ? a[test + 1] : null));
            bool autostart = a.Contains("--autostart");

            try { Application.EnableVisualStyles(); } catch { }
            try { Application.SetCompatibleTextRenderingDefault(false); } catch { }
            Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
            Application.ThreadException += delegate(object s, ThreadExceptionEventArgs e) { Log.Error("Unhandled: " + e.Exception); };
            AppDomain.CurrentDomain.UnhandledException += delegate(object s, UnhandledExceptionEventArgs e) { Log.Error("Fatal: " + e.ExceptionObject); };

            if (a.Contains("--uninstall"))
            {
                Prepare();
                if (!Dialogs.Confirm(null, L.T("uninstallTitle"), L.T("uninstallAsk"), L.T("uninstall"), true)) return 0;
                Signal(Id + "-exit");
                WaitGone(60000);
                Install.Uninstall();
                Dialogs.Info(null, L.T("uninstallTitle"), L.T("uninstallDone"));
                return 0;
            }

            if (a.Contains("--wait")) WaitGone(60000);

            if (!autostart && !IsRunning())
            {
                Settings cfg = Prepare();
                if (Install.NeedsWelcome(cfg))
                {
                    string installed;
                    if (WelcomeForm.Ask(cfg, out installed) != DialogResult.OK) return 0;
                    if (installed != null)
                    {
                        Install.Launch(installed);
                        return 0;
                    }
                }
            }

            bool created;
            using (Mutex mutex = new Mutex(true, Id, out created))
            {
                if (!created)
                {
                    if (!autostart) Signal(Id + "-show");
                    return 0;
                }
                using (EventWaitHandle show = new EventWaitHandle(false, EventResetMode.AutoReset, Id + "-show"))
                using (EventWaitHandle exit = new EventWaitHandle(false, EventResetMode.AutoReset, Id + "-exit"))
                {
                    TrayApp app = new TrayApp(!autostart, false);
                    Thread watcher = new Thread(delegate()
                    {
                        try
                        {
                            WaitHandle[] handles = { show, exit };
                            while (true)
                            {
                                int i = WaitHandle.WaitAny(handles);
                                if (i == 0) app.Post(app.OpenWindow);
                                else { app.Post(app.ExitApp); return; }
                            }
                        }
                        catch { }
                    });
                    watcher.IsBackground = true;
                    watcher.Start();
                    Application.Run(app);
                    Environment.Exit(0);
                }
            }
            return 0;
        }

        private static Settings Prepare()
        {
            Settings cfg = Settings.Load();
            L.Lang = cfg.Language;
            Theme.Apply(cfg.Theme);
            return cfg;
        }

        private static void WaitGone(int ms)
        {
            Stopwatch sw = Stopwatch.StartNew();
            while (IsRunning() && sw.ElapsedMilliseconds < ms) Thread.Sleep(150);
        }

        private static bool IsRunning()
        {
            try { using (Mutex.OpenExisting(Id)) return true; }
            catch { return false; }
        }

        private static void Signal(string name)
        {
            try { Native.AllowSetForegroundWindow(-1); } catch { }
            try
            {
                using (EventWaitHandle ev = EventWaitHandle.OpenExisting(name)) ev.Set();
            }
            catch { }
        }
    }

    internal static class Startup
    {
        private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
        private static string Name { get { return Program.Test ? "Twinphone-Test" : "Twinphone"; } }

        public static void Set(bool on)
        {
            try
            {
                using (RegistryKey k = Registry.CurrentUser.CreateSubKey(RunKey))
                {
                    if (on) k.SetValue(Name, Program.LaunchCommand + " --autostart");
                    else if (k.GetValue(Name) != null) k.DeleteValue(Name, false);
                }
                Log.Info(on ? "Start with Windows on" : "Start with Windows off");
            }
            catch (Exception ex) { Log.Error("Could not update start with Windows: " + ex.Message); }
        }

        public static bool IsSet()
        {
            try
            {
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(RunKey))
                {
                    string v = k == null ? null : k.GetValue(Name) as string;
                    return v != null && v.IndexOf(Program.Script, StringComparison.OrdinalIgnoreCase) >= 0;
                }
            }
            catch { return false; }
        }
    }

    internal static class Firewall
    {
        private const string Rule = "Twinphone";

        public static bool Ready()
        {
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo("netsh", "advfirewall firewall show rule name=" + Rule);
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                psi.RedirectStandardOutput = true;
                using (Process p = Process.Start(psi))
                {
                    p.StandardOutput.ReadToEnd();
                    p.WaitForExit(8000);
                    return p.ExitCode == 0;
                }
            }
            catch { return false; }
        }

        public static void Remove()
        {
            if (!Ready()) return;
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo("netsh.exe", "advfirewall firewall delete rule name=" + Rule);
                psi.UseShellExecute = true;
                psi.Verb = "runas";
                psi.WindowStyle = ProcessWindowStyle.Hidden;
                using (Process p = Process.Start(psi)) p.WaitForExit(30000);
                Log.Info("Firewall rule removed");
            }
            catch (Exception ex) { Log.Warn("Firewall rule: " + ex.Message); }
        }

        public static void Allow(int port)
        {
            string remote = "remoteip=localsubnet,100.64.0.0/10";
            string cmd = "/c netsh advfirewall firewall delete rule name=" + Rule + " >nul 2>&1 & " +
                         "netsh advfirewall firewall add rule name=" + Rule + " dir=in action=allow protocol=TCP localport=" + port + " profile=any " + remote + " & " +
                         "netsh advfirewall firewall add rule name=" + Rule + " dir=in action=allow protocol=UDP localport=" + (port + 1) + " profile=any " + remote;
            ProcessStartInfo psi = new ProcessStartInfo("cmd.exe", cmd);
            psi.UseShellExecute = true;
            psi.Verb = "runas";
            psi.WindowStyle = ProcessWindowStyle.Hidden;
            using (Process p = Process.Start(psi)) p.WaitForExit(30000);
            Log.Info("Firewall rule added for port " + port);
        }
    }
}
