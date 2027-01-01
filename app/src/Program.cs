using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Twinphone")]
[assembly: AssemblyVersion("1.3.0.0")]

namespace Twinphone
{
    public static class Program
    {
        private static string Id { get { return Test ? "Local\\Twinphone-test" : "Local\\Twinphone-6c1f2e88"; } }
        public const string ServerVersion = "5.0.1";
        internal static string Script;
        internal static string Root;
        internal static string AppDir;
        internal static bool IsExe;
        internal static string PackageFamily;
        internal static Form Splash;
        internal static Action<Form> Ready;
        internal static bool Packaged { get { return PackageFamily != null; } }
        internal static string AppRoot { get { return IsExe ? AppDir : Path.GetDirectoryName(AppDir); } }
        internal static string AssetsDir { get { return Path.Combine(AppRoot, "assets"); } }
        internal const string PhonePage = "https://novafox.fr/apps/twinphone/#phone";

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] private static extern int GetCurrentPackageFamilyName(ref uint length, StringBuilder name);

        private static string FindPackage()
        {
            try
            {
                uint len = 256;
                StringBuilder sb = new StringBuilder((int)len);
                return GetCurrentPackageFamilyName(ref len, sb) == 0 && sb.Length > 0 ? sb.ToString() : null;
            }
            catch { return null; }
        }

        internal static bool Test { get { return !string.IsNullOrEmpty(Environment.GetEnvironmentVariable("TWINPHONE_HOME")); } }
        internal static bool Demo = Environment.GetEnvironmentVariable("TWINPHONE_DEMO") == "1";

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

        public static int RunFromExe(string exe, string[] args)
        {
            IsExe = true;
            PackageFamily = FindPackage();
            List<string> a = new List<string>(args ?? new string[0]);
            string home = null;
            if (Packaged)
            {
                home = Path.Combine(Path.Combine(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Packages"), PackageFamily), "LocalState");
                if (Startup.LaunchedByTask()) a.Add("--autostart");
            }
            return Run(exe, a.ToArray(), null, home);
        }

        public static int RunFromScript(string scriptPath, string[] args, object splash)
        {
            return Run(scriptPath, args, splash, null);
        }

        internal static void CloseSplash()
        {
            Form s = Splash;
            Splash = null;
            if (s == null) return;
            try { s.Close(); s.Dispose(); } catch { }
        }

        internal static void OpenPath(string path)
        {
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo(path);
                psi.UseShellExecute = true;
                using (Process.Start(psi)) { }
            }
            catch (Exception ex) { Log.Warn("Open " + path + ": " + ex.Message); }
        }

        private static int Run(string scriptPath, string[] args, object splash, string fixedRoot)
        {
            Splash = splash as Form;
            Script = scriptPath;
            AppDir = Path.GetDirectoryName(scriptPath);
            string home = Environment.GetEnvironmentVariable("TWINPHONE_HOME");
            Root = fixedRoot ?? (string.IsNullOrEmpty(home) ? AppRoot : home);
            try { Native.SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch { }

            List<string> a = new List<string>(args ?? new string[0]);
            if (a.Contains("--exit")) { Signal(Id + "-exit"); return 0; }
            int render = a.IndexOf("--render-ui");
            if (render >= 0 && render + 1 < a.Count) { DevTools.Render(a[render + 1]); return 0; }
            int assets = a.IndexOf("--write-assets");
            if (assets >= 0 && assets + 1 < a.Count) { Install.WriteAssets(a[assets + 1]); return 0; }
            int tiles = a.IndexOf("--store-images");
            if (tiles >= 0 && tiles + 1 < a.Count) { Install.WriteStoreImages(a[tiles + 1]); return 0; }
            int shots = a.IndexOf("--store-shots");
            if (shots >= 0 && shots + 1 < a.Count) { DevTools.StoreShots(a[shots + 1]); return 0; }
            int serve = a.IndexOf("--servetest");
            if (serve >= 0) Environment.Exit(DevTools.ServeTest(15));
            int test = a.IndexOf("--selftest");
            if (test >= 0) Environment.Exit(DevTools.SelfTest(test + 1 < a.Count ? a[test + 1] : null));
            bool autostart = a.Contains("--autostart");

            try { Application.EnableVisualStyles(); } catch { }
            try { Application.SetCompatibleTextRenderingDefault(false); } catch { }
            try { Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException); } catch { }
            Application.ThreadException += delegate(object s, ThreadExceptionEventArgs e) { Log.Error("Unhandled: " + e.Exception); };
            AppDomain.CurrentDomain.UnhandledException += delegate(object s, UnhandledExceptionEventArgs e) { Log.Error("Fatal: " + e.ExceptionObject); };

            if (a.Contains("--uninstall") && !Packaged)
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
                    CloseSplash();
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
                    CloseSplash();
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

        private static object StoreCall(string name, object arg)
        {
            try
            {
                Type t = typeof(Program).Assembly.GetType("Twinphone.StoreTask");
                if (t == null) return null;
                MethodInfo m = t.GetMethod(name);
                return m.Invoke(null, m.GetParameters().Length == 0 ? null : new[] { arg });
            }
            catch (Exception ex) { Log.Warn("Startup task: " + (ex.InnerException ?? ex).Message); return null; }
        }

        public static bool LaunchedByTask() { object r = StoreCall("AtStartup", null); return r is bool && (bool)r; }

        public static void Set(bool on)
        {
            if (Program.Packaged) { StoreCall("Set", on); return; }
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
            if (Program.Packaged) { object r = StoreCall("IsSet", null); return r is bool && (bool)r; }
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

        private static string Show()
        {
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo("netsh", "advfirewall firewall show rule name=" + Rule);
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                psi.RedirectStandardOutput = true;
                using (Process p = Process.Start(psi))
                {
                    string text = p.StandardOutput.ReadToEnd();
                    p.WaitForExit(8000);
                    return p.ExitCode == 0 ? text : null;
                }
            }
            catch { return null; }
        }

        public static bool Ready(int port)
        {
            if (Program.Packaged) return true;
            string text = Show();
            return text != null && Regex.IsMatch(text, @"(?<!\d)" + port + @"(?!\d)") && Regex.IsMatch(text, @"(?<!\d)" + Bridge.DiscoveryPort + @"(?!\d)");
        }

        public static string Command(int port)
        {
            return "Remove-NetFirewallRule -DisplayName " + Rule + " -ErrorAction SilentlyContinue\r\n" +
                   "New-NetFirewallRule -DisplayName " + Rule + " -Direction Inbound -Action Allow -Protocol TCP -LocalPort " + port + " -RemoteAddress LocalSubnet,100.64.0.0/10\r\n" +
                   "New-NetFirewallRule -DisplayName " + Rule + " -Direction Inbound -Action Allow -Protocol UDP -LocalPort " + Bridge.DiscoveryPort + " -RemoteAddress LocalSubnet,100.64.0.0/10";
        }

#if STORE
        public static void Remove() { }

        public static void Allow(int port) { }
#else
        public static void Remove()
        {
            if (Show() == null) return;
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
                         "netsh advfirewall firewall add rule name=" + Rule + " dir=in action=allow protocol=UDP localport=" + Bridge.DiscoveryPort + " profile=any " + remote;
            ProcessStartInfo psi = new ProcessStartInfo("cmd.exe", cmd);
            psi.UseShellExecute = true;
            psi.Verb = "runas";
            psi.WindowStyle = ProcessWindowStyle.Hidden;
            using (Process p = Process.Start(psi)) p.WaitForExit(30000);
            Log.Info("Firewall rule added for port " + port);
        }
#endif
    }
}
