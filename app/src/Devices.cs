using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace Twinphone
{
    internal enum DevState { Off, Starting, On, Stopping, Busy }

    internal sealed class VirtualPhone
    {
        public string Id, Name, Avd, Serial;
        public int Api;
        public bool PlayStore, External;
        public int RamMb, Cores;
        public DevState State;
        public string Error;
        public Process Proc;
        public bool InUse, Pending;
        public StringBuilder Output;

        public string Detail()
        {
            if (External) return L.T("otherEmulator");
            string s = Sdk.AndroidName(Api);
            if (PlayStore) s += ", " + L.T("playStore");
            return s;
        }
    }

    internal static class Adb
    {
        public static int ServerPort { get { return Program.Test ? 5138 : 5137; } }

        public static string Run(string args, int timeoutMs)
        {
            int code;
            return Run(args, timeoutMs, out code);
        }

        public static string Run(string args, int timeoutMs, out int code)
        {
            code = -1;
            if (!File.Exists(Sdk.Adb)) return "";
            ProcessStartInfo psi = new ProcessStartInfo(Sdk.Adb, "-P " + ServerPort + " " + args);
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.RedirectStandardOutput = true;
            psi.RedirectStandardError = true;
            psi.StandardOutputEncoding = Encoding.UTF8;
            using (Process p = Process.Start(psi))
            {
                StringBuilder sb = new StringBuilder();
                p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e) { if (e.Data != null) lock (sb) sb.AppendLine(e.Data); };
                p.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e) { if (e.Data != null) lock (sb) sb.AppendLine(e.Data); };
                p.BeginOutputReadLine();
                p.BeginErrorReadLine();
                if (!p.WaitForExit(timeoutMs))
                {
                    try { p.Kill(); } catch { }
                    return "";
                }
                p.WaitForExit();
                code = p.ExitCode;
                lock (sb) return sb.ToString();
            }
        }

        public static string Shell(string serial, string command, int timeoutMs)
        {
            return Run("-s " + serial + " shell " + command, timeoutMs).Trim();
        }

        public static Process Start(string args)
        {
            ProcessStartInfo psi = new ProcessStartInfo(Sdk.Adb, "-P " + ServerPort + " " + args);
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.RedirectStandardOutput = true;
            psi.RedirectStandardError = true;
            Process p = Process.Start(psi);
            p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e) { if (!string.IsNullOrEmpty(e.Data)) Log.Info("server: " + e.Data); };
            p.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e) { if (!string.IsNullOrEmpty(e.Data)) Log.Info("server: " + e.Data); };
            p.BeginOutputReadLine();
            p.BeginErrorReadLine();
            return p;
        }

        public static Dictionary<string, string> Devices()
        {
            Dictionary<string, string> d = new Dictionary<string, string>();
            foreach (string line in Run("devices", 15000).Split('\n'))
            {
                string[] f = line.Trim().Split('\t');
                if (f.Length == 2 && !f[0].StartsWith("*") && f[0] != "List of devices attached") d[f[0]] = f[1];
            }
            return d;
        }

        public const int NetBase = 27300;

        public static bool IsNetSerial(string serial)
        {
            if (!serial.StartsWith("127.0.0.1:")) return false;
            int port;
            return int.TryParse(serial.Substring(10), out port) && port >= NetBase && port < NetBase + 16;
        }

        public static string NetSerial(string serial)
        {
            int emu;
            if (serial == null || !serial.StartsWith("emulator-") || !int.TryParse(serial.Substring(9), out emu)) return null;
            return "127.0.0.1:" + (NetBase + (emu - 5554) / 2);
        }

        public static string EnsureNet(string serial)
        {
            string net = NetSerial(serial);
            if (net == null) return serial;
            try
            {
                string state;
                if (Devices().TryGetValue(net, out state) && state == "device") return net;
                if (Shell(serial, "getprop service.adb.tcp.port", 8000) != "5555")
                {
                    Run("-s " + serial + " tcpip 5555", 10000);
                    DateTime back = DateTime.Now.AddSeconds(20);
                    Thread.Sleep(1500);
                    while (DateTime.Now < back && Shell(serial, "getprop service.adb.tcp.port", 5000) != "5555") Thread.Sleep(500);
                }
                Run("-s " + serial + " emu redir del tcp:" + net.Substring(10), 8000);
                Run("-s " + serial + " emu redir add tcp:" + net.Substring(10) + ":5555", 8000);
                Run("disconnect " + net, 5000);
                DateTime until = DateTime.Now.AddSeconds(15);
                while (DateTime.Now < until)
                {
                    Run("connect " + net, 6000);
                    if (Devices().TryGetValue(net, out state) && state == "device")
                    {
                        Log.Info("Network link ready for " + serial + " on " + net);
                        return net;
                    }
                    Thread.Sleep(700);
                }
            }
            catch (Exception ex) { Log.Warn("Network link for " + serial + ": " + ex.Message); }
            Log.Warn("Network link for " + serial + " failed, using the emulator link");
            return serial;
        }

        public static void DropNet(string serial)
        {
            string net = NetSerial(serial);
            if (net != null) Run("disconnect " + net, 5000);
        }
    }

    internal sealed class DeviceManager
    {
        private static readonly int[] OtherPorts = { 16384, 16416, 16448, 16480, 16512, 62001, 62025, 21503, 21513 };
        private readonly object gate = new object();
        private readonly List<VirtualPhone> list = new List<VirtualPhone>();
        private readonly Dictionary<string, string> serialNames = new Dictionary<string, string>();
        private readonly Settings cfg;
        private Timer timer;
        private int refreshing;
        public bool Checked { get; private set; }
        public event Action Changed;

        public DeviceManager(Settings cfg)
        {
            this.cfg = cfg;
        }

        public void Begin()
        {
            if (!Program.Demo)
            {
                try
                {
                    List<VirtualPhone> saved = ReadAvds();
                    lock (gate) { list.Clear(); list.AddRange(saved); }
                }
                catch (Exception ex) { Log.Error("Read phones: " + ex.Message); }
            }
            timer = new Timer(delegate { Refresh(); }, null, 300, 5000);
        }

        public List<VirtualPhone> Snapshot()
        {
            lock (gate) return new List<VirtualPhone>(list);
        }

        public VirtualPhone Find(string id)
        {
            lock (gate) foreach (VirtualPhone p in list) if (p.Id == id) return p;
            return null;
        }

        private void Raise()
        {
            Action h = Changed;
            if (h != null) h();
        }

        private volatile bool paused;

        public void Pause(bool on)
        {
            if (!on) { paused = false; return; }
            paused = true;
            while (Thread.VolatileRead(ref refreshing) != 0) Thread.Sleep(50);
            StopAll();
            if (Sdk.ToolsReady) Adb.Run("kill-server", 5000);
            Thread.Sleep(500);
        }

        public void Refresh()
        {
            if (paused) return;
            if (Interlocked.Exchange(ref refreshing, 1) == 1) return;
            try { RefreshNow(); }
            catch (Exception ex) { Log.Error("Refresh: " + ex.Message); }
            finally { Interlocked.Exchange(ref refreshing, 0); }
        }

        private void RefreshNow()
        {
            if (Program.Demo)
            {
                Checked = true;
                lock (gate)
                {
                    list.Clear();
                    if (DevTools.NoPhones) return;
                    list.Add(DemoPhone("Twinphone 1", 36, true, DevState.On));
                    list.Add(DemoPhone("Work phone", 35, false, DevState.Off));
                }
                Raise();
                return;
            }
            List<VirtualPhone> avds = ReadAvds();
            Dictionary<string, string> adb = Sdk.ToolsReady ? Adb.Devices() : new Dictionary<string, string>();
            HashSet<int> open = ListeningPorts();
            if (Sdk.ToolsReady && cfg.FindOthers) FindOthers(adb, open);
            Dictionary<string, string> running = new Dictionary<string, string>();
            List<VirtualPhone> others = new List<VirtualPhone>();
            foreach (KeyValuePair<string, string> d in adb)
            {
                if (d.Key.StartsWith("emulator-"))
                {
                    if (d.Value != "device") continue;
                    string name;
                    int console;
                    if (!int.TryParse(d.Key.Substring(9), out console) || !open.Contains(console)) continue;
                    if (!serialNames.TryGetValue(d.Key, out name))
                    {
                        string o = Adb.Run("-s " + d.Key + " emu avd name", 8000);
                        name = o.Split('\n')[0].Trim();
                        if (name.Length > 0 && name != "OK") serialNames[d.Key] = name;
                    }
                    if (!string.IsNullOrEmpty(name)) running[name] = d.Key;
                }
                else if (d.Value == "device" && !Adb.IsNetSerial(d.Key))
                {
                    string name;
                    if (!serialNames.TryGetValue(d.Key, out name))
                    {
                        name = Adb.Shell(d.Key, "getprop ro.product.model", 8000);
                        if (name.Length == 0) name = d.Key;
                        if (d.Key.Contains(":16")) name = "MuMu Player " + name;
                        serialNames[d.Key] = name;
                    }
                    VirtualPhone o = new VirtualPhone();
                    o.Id = "adb:" + d.Key;
                    o.Name = name;
                    o.Serial = d.Key;
                    o.External = true;
                    o.State = DevState.On;
                    others.Add(o);
                }
            }
            lock (gate)
            {
                List<VirtualPhone> next = new List<VirtualPhone>();
                foreach (VirtualPhone a in avds)
                {
                    VirtualPhone cur = null;
                    foreach (VirtualPhone p in list) if (p.Id == a.Id) cur = p;
                    if (cur == null) cur = a;
                    else
                    {
                        cur.Name = a.Name; cur.Api = a.Api; cur.PlayStore = a.PlayStore; cur.RamMb = a.RamMb; cur.Cores = a.Cores;
                    }
                    string serial;
                    bool up = running.TryGetValue(cur.Avd, out serial);
                    if (cur.State == DevState.Off && up) { cur.State = DevState.On; cur.Serial = serial; }
                    else if (cur.State == DevState.On && !up && cur.Proc == null) { cur.State = DevState.Off; cur.Serial = null; }
                    else if (cur.State == DevState.On && up) cur.Serial = serial;
                    next.Add(cur);
                }
                foreach (VirtualPhone o in others)
                {
                    VirtualPhone cur = null;
                    foreach (VirtualPhone p in list) if (p.Id == o.Id) cur = p;
                    next.Add(cur ?? o);
                }
                foreach (VirtualPhone p in list) if (p.Pending && !next.Contains(p)) next.Add(p);
                list.Clear();
                list.AddRange(next);
                Checked = true;
            }
            Raise();
        }

        private static VirtualPhone DemoPhone(string name, int api, bool play, DevState state)
        {
            VirtualPhone p = new VirtualPhone();
            p.Avd = name.Replace(' ', '_');
            p.Id = "avd:" + p.Avd;
            p.Name = name;
            p.Api = api;
            p.PlayStore = play;
            p.RamMb = 3072;
            p.Cores = 4;
            p.State = state;
            if (state == DevState.On) p.Serial = "emulator-5556";
            return p;
        }

        private void FindOthers(Dictionary<string, string> adb, HashSet<int> open)
        {
            foreach (KeyValuePair<string, string> d in new List<KeyValuePair<string, string>>(adb))
            {
                if (d.Key.StartsWith("127.0.0.1:") && d.Value != "device")
                {
                    Adb.Run("disconnect " + d.Key, 5000);
                    adb.Remove(d.Key);
                    serialNames.Remove(d.Key);
                }
            }
            foreach (int port in OtherPorts)
            {
                string serial = "127.0.0.1:" + port;
                if (adb.ContainsKey(serial) || !open.Contains(port)) continue;
                string o = Adb.Run("connect " + serial, 6000);
                if (o.Contains("connected")) { Log.Info("Found another emulator at " + serial); adb[serial] = "device"; }
            }
            foreach (KeyValuePair<string, string> d in new List<KeyValuePair<string, string>>(Adb.Devices()))
                adb[d.Key] = d.Value;
        }

        private static HashSet<int> ListeningPorts()
        {
            HashSet<int> ports = new HashSet<int>();
            foreach (IPEndPoint e in System.Net.NetworkInformation.IPGlobalProperties.GetIPGlobalProperties().GetActiveTcpListeners()) ports.Add(e.Port);
            return ports;
        }

        private static List<VirtualPhone> ReadAvds()
        {
            List<VirtualPhone> result = new List<VirtualPhone>();
            if (!Directory.Exists(Sdk.AvdHome)) return result;
            foreach (string ini in Directory.GetFiles(Sdk.AvdHome, "*.ini"))
            {
                string avd = Path.GetFileNameWithoutExtension(ini);
                string config = Path.Combine(Sdk.AvdHome, avd + ".avd", "config.ini");
                if (!File.Exists(config)) continue;
                Dictionary<string, string> c = ReadIni(config);
                VirtualPhone p = new VirtualPhone();
                p.Id = "avd:" + avd;
                p.Avd = avd;
                p.Name = Get(c, "avd.ini.displayname", avd);
                p.PlayStore = Get(c, "PlayStore.enabled", "false") == "true" || Get(c, "tag.id", "").Contains("playstore");
                Match m = Regex.Match(Get(c, "image.sysdir.1", ""), @"android-(\d+)");
                p.Api = m.Success ? int.Parse(m.Groups[1].Value) : 0;
                int.TryParse(Get(c, "hw.ramSize", "0").TrimEnd('M', 'm'), out p.RamMb);
                int.TryParse(Get(c, "hw.cpu.ncore", "0"), out p.Cores);
                result.Add(p);
            }
            result.Sort(delegate(VirtualPhone a, VirtualPhone b) { return string.Compare(a.Name, b.Name, StringComparison.CurrentCultureIgnoreCase); });
            return result;
        }

        private static Dictionary<string, string> ReadIni(string path)
        {
            Dictionary<string, string> d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (string line in File.ReadAllLines(path))
            {
                int i = line.IndexOf('=');
                if (i > 0) d[line.Substring(0, i).Trim()] = line.Substring(i + 1).Trim();
            }
            return d;
        }

        private static string Get(Dictionary<string, string> d, string key, string fallback)
        {
            string v;
            return d.TryGetValue(key, out v) && v.Length > 0 ? v : fallback;
        }

        public static string SafeId(string name)
        {
            string s = Regex.Replace(name ?? "", @"[^A-Za-z0-9._-]+", "_").Trim('_');
            if (s.Length == 0) s = "Phone";
            if (s.Length > 40) s = s.Substring(0, 40);
            string id = s;
            for (int i = 2; Directory.Exists(Path.Combine(Sdk.AvdHome, id + ".avd")) || File.Exists(Path.Combine(Sdk.AvdHome, id + ".ini")); i++) id = s + "_" + i;
            return id;
        }

        public static string Create(string name, int api, bool playStore, int ramMb, int cores, int storageGb)
        {
            string id = SafeId(name);
            string dir = Path.Combine(Sdk.AvdHome, id + ".avd");
            Directory.CreateDirectory(dir);
            File.WriteAllText(Path.Combine(Sdk.AvdHome, id + ".ini"),
                "avd.ini.encoding=UTF-8\npath=" + dir + "\npath.rel=avd\\" + id + ".avd\ntarget=android-" + api + "\n", new UTF8Encoding(false));
            string[] lines =
            {
                "AvdId=" + id,
                "avd.ini.displayname=" + name.Trim(),
                "avd.ini.encoding=UTF-8",
                "PlayStore.enabled=" + (playStore ? "true" : "false"),
                "abi.type=x86_64",
                "hw.cpu.arch=x86_64",
                "hw.cpu.ncore=" + cores,
                "hw.ramSize=" + ramMb,
                "vm.heapSize=512",
                "disk.dataPartition.size=" + storageGb + "G",
                "image.sysdir.1=system-images\\android-" + api + "\\" + Sdk.Tag(playStore) + "\\x86_64\\",
                "tag.id=" + Sdk.Tag(playStore),
                "tag.display=" + (playStore ? "Google Play" : "Google APIs"),
                "hw.lcd.width=1080",
                "hw.lcd.height=2400",
                "hw.lcd.density=420",
                "hw.keyboard=no",
                "hw.mainKeys=no",
                "hw.gpu.enabled=yes",
                "hw.gpu.mode=host",
                "hw.sdCard=no",
                "hw.audioInput=no",
                "hw.camera.back=none",
                "hw.camera.front=none",
                "hw.gps=yes",
                "hw.sensors.orientation=yes",
                "hw.initialOrientation=portrait",
                "showDeviceFrame=no",
                "fastboot.forceColdBoot=no"
            };
            File.WriteAllText(Path.Combine(dir, "config.ini"), string.Join("\n", lines) + "\n", new UTF8Encoding(false));
            Log.Info("Created virtual phone " + id + " (" + Sdk.AndroidName(api) + (playStore ? ", Play Store" : "") + ", " + ramMb + " MB, " + cores + " cores, " + storageGb + " GB)");
            return "avd:" + id;
        }

        public void Delete(VirtualPhone p)
        {
            if (p.External || p.State != DevState.Off) return;
            try
            {
                string dir = Path.Combine(Sdk.AvdHome, p.Avd + ".avd");
                if (Directory.Exists(dir)) Directory.Delete(dir, true);
                string ini = Path.Combine(Sdk.AvdHome, p.Avd + ".ini");
                if (File.Exists(ini)) File.Delete(ini);
                Log.Info("Deleted virtual phone " + p.Avd);
            }
            catch (Exception ex) { Log.Error("Delete " + p.Avd + ": " + ex.Message); }
            lock (gate) list.Remove(p);
            Raise();
            ThreadPool.QueueUserWorkItem(delegate { Refresh(); });
        }

        public static void Change(VirtualPhone p, string name, int ramMb, int cores)
        {
            string config = Path.Combine(Sdk.AvdHome, p.Avd + ".avd", "config.ini");
            Dictionary<string, string> set = new Dictionary<string, string>();
            set["avd.ini.displayname"] = name.Trim();
            set["hw.ramSize"] = ramMb.ToString();
            set["hw.cpu.ncore"] = cores.ToString();
            List<string> lines = new List<string>(File.ReadAllLines(config));
            for (int i = 0; i < lines.Count; i++)
            {
                int eq = lines[i].IndexOf('=');
                string key = eq > 0 ? lines[i].Substring(0, eq).Trim() : "";
                string v;
                if (!set.TryGetValue(key, out v)) continue;
                lines[i] = key + "=" + v;
                set.Remove(key);
            }
            foreach (KeyValuePair<string, string> e in set) lines.Add(e.Key + "=" + e.Value);
            File.WriteAllText(config, string.Join("\n", lines.ToArray()) + "\n", new UTF8Encoding(false));
            Log.Info("Changed virtual phone " + p.Avd + " (" + ramMb + " MB, " + cores + " cores)");
        }

        public static bool HasAvds() { try { return ReadAvds().Count > 0; } catch { return false; } }

        public void AddPending(VirtualPhone p)
        {
            p.Pending = true;
            lock (gate) list.Add(p);
            Raise();
        }

        public void RemovePending(VirtualPhone p)
        {
            lock (gate) list.Remove(p);
            Raise();
        }

        private static int FreePort(Dictionary<string, string> adb)
        {
            HashSet<int> used = ListeningPorts();
            for (int port = 5554; port <= 5584; port += 2)
            {
                if (adb.ContainsKey("emulator-" + port)) continue;
                if (used.Contains(port) || used.Contains(port + 1)) continue;
                return port;
            }
            throw new Exception("No free emulator port");
        }

        public void StartAsync(VirtualPhone p)
        {
            ThreadPool.QueueUserWorkItem(delegate { try { Start(p, null); } catch { } });
        }

        public void Start(VirtualPhone p, Action<string> status)
        {
            lock (p)
            {
                if (p.External || p.State == DevState.On || paused) return;
                if (p.State == DevState.Stopping) WaitState(p, DevState.Off, 30000);
                if (p.State == DevState.Starting) { WaitState(p, DevState.On, 360000); if (p.State != DevState.On) throw new Exception(p.Error ?? "Start failed"); return; }
                p.State = DevState.Starting;
                p.Error = null;
            }
            Raise();
            try
            {
                if (!Sdk.ToolsReady) throw new Exception(L.T("errNoTools"));
                if (!Sdk.ImageReady(p.Api, p.PlayStore)) throw new Exception(L.T("errNoImage"));
                int port = FreePort(Adb.Devices());
                string serial = "emulator-" + port;
                string args = "-avd " + p.Avd + " -port " + port + " -no-boot-anim -gpu " + (cfg.SoftwareGraphics ? "swiftshader_indirect" : "host") + " -no-metrics" + (cfg.ShowWindow ? "" : " -no-window");
                ProcessStartInfo psi = new ProcessStartInfo(Sdk.Emulator, args);
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                psi.RedirectStandardOutput = true;
                psi.RedirectStandardError = true;
                psi.WorkingDirectory = Path.GetDirectoryName(Sdk.Emulator);
                psi.EnvironmentVariables["ANDROID_SDK_ROOT"] = Sdk.Root;
                psi.EnvironmentVariables["ANDROID_HOME"] = Sdk.Root;
                psi.EnvironmentVariables["ANDROID_AVD_HOME"] = Sdk.AvdHome;
                psi.EnvironmentVariables["ANDROID_ADB_SERVER_PORT"] = Adb.ServerPort.ToString();
                Log.Info("Starting " + p.Avd + ": emulator " + args);
                Process proc = Process.Start(psi);
                StringBuilder tail = new StringBuilder();
                p.Output = tail;
                DataReceivedEventHandler h = delegate(object s, DataReceivedEventArgs e)
                {
                    if (string.IsNullOrEmpty(e.Data)) return;
                    if (e.Data.StartsWith("ERROR") || e.Data.StartsWith("FATAL") || e.Data.StartsWith("PANIC") || e.Data.Contains("Boot completed"))
                        Log.Info("emulator " + p.Avd + ": " + e.Data);
                    lock (tail) { tail.AppendLine(e.Data); if (tail.Length > 4000) tail.Remove(0, tail.Length - 4000); }
                };
                proc.OutputDataReceived += h;
                proc.ErrorDataReceived += h;
                proc.BeginOutputReadLine();
                proc.BeginErrorReadLine();
                proc.EnableRaisingEvents = true;
                proc.Exited += delegate
                {
                    Log.Info("Emulator " + p.Avd + " closed (code " + SafeExit(proc) + ")");
                    p.Proc = null;
                    p.Serial = null;
                    p.State = DevState.Off;
                    serialNames.Remove(serial);
                    Raise();
                };
                p.Proc = proc;
                p.Serial = serial;
                DateTime until = DateTime.Now.AddMinutes(6);
                if (status != null) status("booting");
                while (true)
                {
                    if (proc.HasExited)
                    {
                        string t;
                        lock (tail) t = tail.ToString();
                        Log.Error("Emulator ended early:\n" + t);
                        throw new Exception(L.T("errEmulator"));
                    }
                    if (DateTime.Now > until) throw new Exception(L.T("errTimeout"));
                    string b = Adb.Shell(serial, "getprop sys.boot_completed", 5000);
                    if (b == "1") break;
                    Thread.Sleep(1500);
                }
                serialNames[serial] = p.Avd;
                FirstSetup(p, serial);
                p.State = DevState.On;
                Log.Info(p.Avd + " is ready on " + serial);
                cfg.LastDevice = p.Id;
                cfg.Save();
            }
            catch (Exception ex)
            {
                p.Error = ex.Message;
                Log.Error("Could not start " + p.Avd + ": " + ex.Message);
                if (p.Proc != null && !p.Proc.HasExited) { try { p.Proc.Kill(); } catch { } }
                p.State = DevState.Off;
                Raise();
                throw;
            }
            Raise();
        }

        private static int SafeExit(Process p)
        {
            try { return p.ExitCode; } catch { return -1; }
        }

        private static void WaitState(VirtualPhone p, DevState s, int ms)
        {
            DateTime until = DateTime.Now.AddMilliseconds(ms);
            while (p.State != s && DateTime.Now < until && !(s == DevState.On && p.State == DevState.Off)) Thread.Sleep(300);
        }

        private static void FirstSetup(VirtualPhone p, string serial)
        {
            Adb.Shell(serial, "svc power stayon true", 8000);
            Adb.Shell(serial, "settings put system screen_off_timeout 2147483647", 8000);
            Adb.Shell(serial, "input keyevent KEYCODE_WAKEUP", 8000);
            string mark = Path.Combine(Sdk.AvdHome, p.Avd + ".avd", "twinphone.ready");
            if (File.Exists(mark)) return;
            Adb.Shell(serial, "cmd overlay enable-exclusive --category com.android.internal.systemui.navbar.threebutton", 15000);
            Adb.Shell(serial, "settings put secure show_ime_with_hard_keyboard 1", 8000);
            try { File.WriteAllText(mark, DateTime.Now.ToString("s")); } catch { }
            Log.Info("First setup done for " + p.Avd);
        }

        public void StopAsync(VirtualPhone p)
        {
            ThreadPool.QueueUserWorkItem(delegate { Stop(p); });
        }

        public void Stop(VirtualPhone p)
        {
            if (p.External || p.State == DevState.Off) return;
            string serial = p.Serial;
            p.State = DevState.Stopping;
            Raise();
            Log.Info("Stopping " + p.Avd);
            if (serial != null) { Adb.DropNet(serial); Adb.Run("-s " + serial + " emu kill", 15000); }
            DateTime until = DateTime.Now.AddSeconds(25);
            while (DateTime.Now < until)
            {
                if (p.Proc == null || p.Proc.HasExited) break;
                Thread.Sleep(300);
            }
            if (p.Proc != null && !p.Proc.HasExited)
            {
                try { p.Proc.Kill(); } catch { }
            }
            if (p.Proc == null && serial != null)
            {
                DateTime gone = DateTime.Now.AddSeconds(20);
                while (DateTime.Now < gone && Adb.Devices().ContainsKey(serial)) Thread.Sleep(500);
            }
            p.Proc = null;
            p.Serial = null;
            p.State = DevState.Off;
            Raise();
        }

        public void StopAll()
        {
            List<Thread> threads = new List<Thread>();
            foreach (VirtualPhone p in Snapshot())
            {
                if (p.External || p.State == DevState.Off) continue;
                VirtualPhone x = p;
                Thread t = new Thread(delegate() { Stop(x); });
                t.IsBackground = true;
                t.Start();
                threads.Add(t);
            }
            foreach (Thread t in threads) t.Join(30000);
        }

        public void Shutdown(bool stopPhones)
        {
            if (timer != null) timer.Dispose();
            if (stopPhones)
            {
                StopAll();
                if (Sdk.ToolsReady) Adb.Run("kill-server", 5000);
            }
        }
    }
}
