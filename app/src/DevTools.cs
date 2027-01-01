using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace Twinphone
{
    internal static class DevTools
    {
        public static bool NoPhones, Paired, Steps, StoreLook;

        [System.Runtime.InteropServices.DllImport("user32.dll")] private static extern bool PrintWindow(IntPtr hwnd, IntPtr dc, uint flags);

        private static void Save(Form f, string path)
        {
            f.StartPosition = FormStartPosition.Manual;
            f.Location = new Point(-30000, -30000);
            f.Show();
            Application.DoEvents();
            using (Bitmap b = new Bitmap(f.Width, f.Height))
            {
                if (f is TextDialog)
                {
                    Thread.Sleep(150);
                    Application.DoEvents();
                    using (Graphics g = Graphics.FromImage(b))
                    {
                        IntPtr dc = g.GetHdc();
                        PrintWindow(f.Handle, dc, 2);
                        g.ReleaseHdc(dc);
                    }
                }
                else f.DrawToBitmap(b, new Rectangle(0, 0, f.Width, f.Height));
                b.Save(path, ImageFormat.Png);
            }
            f.Close();
        }

        private static void Shot(TrayApp app, int tab, string path)
        {
            using (MainForm f = new MainForm(app, tab)) Save(f, path);
        }

        private static void SetJob(TrayApp app, SetupJob job)
        {
            if (app.Job != null) app.Dm.RemovePending(app.Job.Row);
            app.Job = job;
            if (job == null) return;
            VirtualPhone v = new VirtualPhone();
            v.Id = "new:sample";
            v.Name = job.Name;
            v.Api = job.Api;
            v.PlayStore = true;
            if (job.Error != null) v.Error = job.Error;
            job.Row = v;
            app.Dm.AddPending(v);
        }

        private static void Look(TrayApp app, bool steps, bool noPhones, bool paired)
        {
            Steps = steps;
            NoPhones = noPhones;
            Paired = paired;
            SetJob(app, null);
            app.VirtProblem = null;
            app.FirewallReady = true;
            app.Dm.Refresh();
        }

        public static void Render(string dir)
        {
            Directory.CreateDirectory(dir);
            try { Application.EnableVisualStyles(); } catch { }
            TrayApp app = new TrayApp(false, true);
            string small = Environment.GetEnvironmentVariable("TWINPHONE_SCALE");
            if (!string.IsNullOrEmpty(small)) MainForm.Forced = float.Parse(small, System.Globalization.CultureInfo.InvariantCulture);
            Painted.AllHover = Environment.GetEnvironmentVariable("TWINPHONE_HOVER") == "1";
            string shots = Environment.GetEnvironmentVariable("TWINPHONE_SHOTS");
            foreach (string theme in new[] { "light", "dark" })
                foreach (string lang in new[] { "en", "fr" })
                {
                    Theme.Apply(theme);
                    L.Lang = lang;
                    app.Cfg.Theme = theme;
                    app.Cfg.Language = lang;
                    string at = Path.Combine(dir, theme + "-" + lang + "-");
                    Look(app, true, true, false);
                    Shot(app, 0, at + "steps1.png");
                    app.FirewallReady = false;
                    SetJob(app, SetupJob.Sample(JobPhase.Download));
                    Shot(app, 0, at + "steps2.png");
                    SetJob(app, SetupJob.Sample(JobPhase.Failed));
                    Shot(app, 0, at + "steps3.png");
                    SetJob(app, null);
                    app.FirewallReady = true;
                    app.VirtProblem = "off";
                    Shot(app, 0, at + "steps4.png");
                    app.VirtProblem = "arm";
                    Shot(app, 0, at + "steps5.png");
                    Look(app, true, false, false);
                    Shot(app, 0, at + "steps6.png");
                    Look(app, true, false, true);
                    Shot(app, 0, at + "steps7.png");
                    Look(app, false, false, true);
                    Shot(app, 0, at + "home.png");
                    Shot(app, 3, at + "create.png");
                    Shot(app, 4, at + "phone.png");
                    Shot(app, 2, at + "about.png");
                    for (int g = 0; g < 3; g++)
                    {
                        MainForm.Group = g;
                        Shot(app, 1, at + "settings" + g + ".png");
                    }
                    StoreLook = true;
                    MainForm.Group = 2;
                    Shot(app, 1, at + "settings2store.png");
                    MainForm.Group = 0;
                    Shot(app, 1, at + "settings0store.png");
                    StoreLook = false;
                    if (shots != null) continue;
                    app.FirewallReady = false;
                    SetJob(app, SetupJob.Sample(JobPhase.Download));
                    Shot(app, 0, at + "home2.png");
                    SetJob(app, SetupJob.Sample(JobPhase.Failed));
                    Shot(app, 0, at + "home3.png");
                    Look(app, false, true, true);
                    app.Cfg.AllowPairing = false;
                    Shot(app, 0, at + "home4.png");
                    app.Cfg.AllowPairing = true;
                    using (MainForm f = new MainForm(app, 3)) Save(f, at + "create2.png");
                    using (WelcomeForm f = new WelcomeForm(app.Cfg, null)) Save(f, at + "welcome.png");
                    using (Form f = MainForm.FirewallHelp(app.Cfg.Port)) Save(f, at + "dialog-firewall.png");
                    using (Form f = new TextDialog(L.T("virtTitle"), L.T("virtOff"), L.T("virtSteps"), 170, L.T("virtOpen"), delegate { })) Save(f, at + "dialog-virt.png");
                    using (Form f = new TextDialog(L.T("licenseTitle"), L.T("licenseHint"), new string('x', 30) + "\n" + L.T("virtSteps"), 340, null, null)) Save(f, at + "dialog-license.png");
                    using (Form f = Dialogs.Build(null, L.T("deleteTitle"), L.F("confirmDelete", "Twinphone 1"), L.T("delete"), L.T("cancel"), true)) Save(f, at + "dialog-delete.png");
                    using (Form f = Dialogs.Build(null, L.T("uninstallTitle"), L.T("uninstallAsk"), L.T("uninstall"), L.T("cancel"), true)) Save(f, at + "dialog-uninstall.png");
                    using (Form f = Dialogs.Build(null, L.T("port"), L.T("portInvalid"), "OK", null, false)) Save(f, at + "dialog-port.png");
                    using (Form f = Dialogs.Build(null, L.T("updateTitle"), L.T("updateText"), L.T("updateNow"), L.T("later"), false)) Save(f, at + "dialog-update.png");
                }
            foreach (int s in new[] { 48, 72, 96, 144, 192, 512 })
                using (Bitmap b = Icons.App(s, Mark.Ready)) b.Save(Path.Combine(dir, "app-" + s + ".png"), ImageFormat.Png);
            using (Bitmap b = new Bitmap(600, 600))
            using (Graphics g = Graphics.FromImage(b))
            {
                g.Clear(Color.White);
                Qr.Draw(g, new Rectangle(40, 40, 520, 520), Program.PhonePage);
                b.Save(Path.Combine(dir, "qr.png"), ImageFormat.Png);
            }
        }

        public static void StoreShots(string dir)
        {
            Directory.CreateDirectory(dir);
            try { Application.EnableVisualStyles(); } catch { }
            Program.Demo = true;
            StoreLook = true;
            TrayApp app = new TrayApp(false, true);
            MainForm.Forced = 1.2f;
            string tmp = Path.Combine(dir, "window.png");
            string[][] text =
            {
                new[] { "A second phone\nin three steps", "Twinphone downloads Android and guides you to the end.", "Un second téléphone\nen trois étapes", "Twinphone télécharge Android et te guide jusqu'au bout." },
                new[] { "Scan a code,\nget the phone app", "No account and no cable. Just the same Wi-Fi.", "Scanne un code,\ninstalle l'appli", "Sans compte ni câble. Juste le même Wi-Fi." },
                new[] { "Your phones,\nready when you are", "Start them here, or straight from your real phone.", "Tes téléphones,\nprêts quand tu veux", "Démarre-les ici, ou depuis ton vrai téléphone." },
                new[] { "Made to fit\nyour PC", "Android version, power and storage, in one screen.", "À la mesure\nde ton PC", "Version d'Android, puissance et stockage, sur un écran." }
            };
            for (int l = 0; l < 2; l++)
            {
                L.Lang = l == 0 ? "en" : "fr";
                app.Cfg.Language = L.Lang;
                for (int i = 0; i < text.Length; i++)
                {
                    Theme.Apply(i % 2 == 0 ? "light" : "dark");
                    Look(app, i == 0, i == 0, i > 1);
                    if (i == 0) SetJob(app, SetupJob.Sample(JobPhase.Download));
                    Shot(app, i == 1 ? 4 : i == 3 ? 3 : 0, tmp);
                    using (Bitmap sheet = new Bitmap(1600, 900))
                    using (Graphics g = Graphics.FromImage(sheet))
                    using (Image win = Image.FromFile(tmp))
                    {
                        Palette p = Theme.P;
                        Icons.Smooth(g);
                        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAlias;
                        g.Clear(p.Dark ? Theme.Charcoal : Color.FromArgb(229, 231, 235));
                        using (Bitmap icon = Icons.App(84, Mark.Ready)) g.DrawImage(icon, 110, 210, 84, 84);
                        using (SolidBrush a = new SolidBrush(p.Text)) g.DrawString(text[i][l * 2], Fonts.Head(58f), a, new RectangleF(100, 330, 700, 180));
                        using (SolidBrush a = new SolidBrush(p.Muted)) g.DrawString(text[i][l * 2 + 1], Fonts.Body(25f), a, new RectangleF(104, 530, 600, 120));
                        Rectangle r = new Rectangle(800, (900 - win.Height) / 2, win.Width, win.Height);
                        for (int k = 24; k > 0; k -= 2)
                            using (System.Drawing.Drawing2D.GraphicsPath path = Icons.Rounded(new RectangleF(r.X - k, r.Y - k + 8, r.Width + 2 * k, r.Height + 2 * k), 14 + k))
                            using (SolidBrush a = new SolidBrush(Color.FromArgb(5, 0, 0, 0))) g.FillPath(a, path);
                        using (System.Drawing.Drawing2D.GraphicsPath path = Icons.Rounded(r, 14))
                        using (TextureBrush a = new TextureBrush(win))
                        {
                            a.TranslateTransform(r.X, r.Y);
                            g.FillPath(a, path);
                        }
                        sheet.Save(Path.Combine(dir, "screenshot-" + (l == 0 ? "" : "fr-") + (i + 1) + ".png"), ImageFormat.Png);
                    }
                }
            }
            File.Delete(tmp);
            using (Bitmap b = new Bitmap(300, 300))
            using (Graphics g = Graphics.FromImage(b))
            using (Bitmap icon = Icons.App(300, Mark.Ready))
            {
                g.DrawImage(icon, 0, 0, 300, 300);
                b.Save(Path.Combine(dir, "store-logo-300.png"), ImageFormat.Png);
            }
        }

        private static void Say(string s)
        {
            Console.WriteLine(DateTime.Now.ToString("HH:mm:ss.fff") + " " + s);
            Log.Info("selftest: " + s);
        }

        private static void Send(NetworkStream s, JObj o)
        {
            byte[] b = Encoding.UTF8.GetBytes(Json.Write(o) + "\n");
            s.Write(b, 0, b.Length);
        }

        private static byte[] Read(Stream s, int n)
        {
            byte[] b = new byte[n];
            int o = 0;
            while (o < n)
            {
                int r = s.Read(b, o, n - o);
                if (r <= 0) throw new IOException("closed after " + o);
                o += r;
            }
            return b;
        }

        private static long BE(byte[] b, int off, int len)
        {
            long v = 0;
            for (int i = 0; i < len; i++) v = (v << 8) | b[off + i];
            return v;
        }

        public static int ServeTest(int minutes)
        {
            Settings cfg = Settings.Load();
            cfg.Port = 27290;
            cfg.Temporary = true;
            L.Lang = "en";
            DeviceManager dm = new DeviceManager(cfg);
            Bridge br = new Bridge(cfg, dm);
            br.Begin();
            dm.Refresh();
            Say("Test server on " + cfg.Port + " code " + br.PairCode);
            File.WriteAllText(Path.Combine(Program.Root, @"logs\servetest-code.txt"), br.PairCode);
            Thread.Sleep(minutes * 60000);
            br.End();
            return 0;
        }

        private static int InstallTest()
        {
            if (!Program.Test) { Console.WriteLine("Set TWINPHONE_HOME first"); return 2; }
            int bad = 0;
            Action<string, bool> check = delegate(string what, bool ok) { Console.WriteLine((ok ? "ok   " : "FAIL ") + what); if (!ok) bad++; };
            string avd = Path.Combine(Sdk.AvdHome, "Test_1.avd");
            Directory.CreateDirectory(avd);
            Directory.CreateDirectory(Sdk.Root);
            File.WriteAllText(Path.Combine(avd, "userdata.img"), "phone");
            File.WriteAllText(Path.Combine(Sdk.Root, "tool.txt"), "sdk");
            File.WriteAllText(Path.Combine(Sdk.AvdHome, "Test_1.ini"), "avd.ini.encoding=UTF-8\npath=" + avd + "\ntarget=android-36\n");
            Settings cfg = Settings.Load();
            cfg.Save();
            string oldAvd = Sdk.AvdHome, target = Install.DefaultTarget, data = Path.Combine(target, "data");
            check("existing phones skip the welcome", !Install.NeedsWelcome(cfg));
            check("other drive refused", Install.Problem((Program.DataDir[0] == 'Q' ? "R" : "Q") + ":\\Twinphone") != null);
            check("inside data refused", Install.Problem(Path.Combine(Program.DataDir, "x")) != null);
            check("target accepted", Install.Problem(target) == null);
            using (FileStream held = new FileStream(Path.Combine(Sdk.Root, "tool.txt"), FileMode.Open, FileAccess.Read, FileShare.None))
            {
                bool failed = false;
                try { Install.CopyTo(target); } catch (Exception ex) { failed = true; Console.WriteLine("     " + ex.Message); }
                check("locked file stops the install", failed);
            }
            check("phones back in place", File.Exists(Path.Combine(avd, "userdata.img")) && File.Exists(Path.Combine(Sdk.Root, "tool.txt")) && !Directory.Exists(Path.Combine(data, "avd")));
            string script = Install.CopyTo(target);
            Install.Register(target, script);
            Install.Shortcuts(true, true, script, target);
            check("app files", File.Exists(script) && File.Exists(Path.Combine(target, @"app\server\twin-server.jar")) && File.Exists(Path.Combine(target, @"assets\icon.ico")) && File.Exists(Path.Combine(target, "Twinphone.cmd")));
            check("phones moved", File.Exists(Path.Combine(data, @"avd\Test_1.avd\userdata.img")) && File.Exists(Path.Combine(data, @"sdk\tool.txt")) && !Directory.Exists(oldAvd));
            check("phone path updated", File.ReadAllText(Path.Combine(data, @"avd\Test_1.ini")).Contains("path=" + Path.Combine(data, @"avd\Test_1.avd") + "\n"));
            check("settings copied", File.Exists(Path.Combine(data, "settings.json")));
            check("registered", Install.InstalledFolder == target);
            check("shortcuts", File.Exists(Install.DesktopPath) && File.Exists(Install.StartMenuPath));
            check("folder with phones refused", MakePhones() && Install.Problem(target) != null);
            Install.Uninstall();
            check("unregistered", Install.InstalledFolder == null && !File.Exists(Install.DesktopPath) && !File.Exists(Install.StartMenuPath));
            Console.WriteLine(bad == 0 ? "All good" : bad + " failed");
            return bad;
        }

        private static SetupJob TestJob()
        {
            SetupJob j = new SetupJob();
            j.Name = "Test";
            j.Api = 36;
            j.PlayStore = true;
            return j;
        }

        private static Exception TryInstall(SetupJob job)
        {
            try
            {
                string text;
                Sdk.Install(Sdk.Resolve(Sdk.Missing(36, true), out text), job);
                return null;
            }
            catch (Exception ex) { job.Fail(ex); return ex; }
        }

        private static void Mode(string mode)
        {
            using (System.Net.WebClient wc = new System.Net.WebClient()) wc.DownloadString(Environment.GetEnvironmentVariable("TWINPHONE_REPO") + "mode/" + mode);
        }

        private static int SetupTest()
        {
            if (!Program.Test || string.IsNullOrEmpty(Environment.GetEnvironmentVariable("TWINPHONE_REPO"))) { Console.WriteLine("Set TWINPHONE_HOME and TWINPHONE_REPO first"); return 2; }
            int bad = 0;
            Action<string, bool> check = delegate(string what, bool ok) { Console.WriteLine((ok ? "ok   " : "FAIL ") + what); if (!ok) bad++; };
            Directory.CreateDirectory(Program.DataDir);
            File.WriteAllText(Path.Combine(Program.DataDir, "settings.ini"), "language=fr\ntheme=dark\nport=27444\nstoponquit=0\nwelcomed=1\n");
            Settings cfg = Settings.Load();
            check("old settings read", cfg.Language == "fr" && cfg.Theme == "dark" && cfg.Port == 27444 && !cfg.StopOnQuit && cfg.Welcomed);
            cfg.SoftwareGraphics = true;
            cfg.Save();
            check("old file replaced", !File.Exists(Path.Combine(Program.DataDir, "settings.ini")) && File.Exists(Path.Combine(Program.DataDir, "settings.json")));
            cfg = Settings.Load();
            check("settings kept", cfg.Language == "fr" && cfg.Port == 27444 && !cfg.StopOnQuit && cfg.SoftwareGraphics && cfg.AllowPairing);
            check("only nearby addresses", Bridge.Nearby(System.Net.IPAddress.Parse("192.168.1.9")) && Bridge.Nearby(System.Net.IPAddress.Parse("100.91.2.3")) && !Bridge.Nearby(System.Net.IPAddress.Parse("8.8.8.8")) && !Bridge.Nearby(System.Net.IPAddress.Parse("172.32.0.1")));
            check("port limits", !Settings.ValidPort(80) && !Settings.ValidPort(27191) && !Settings.ValidPort(5556) && !Settings.ValidPort(27305) && !Settings.ValidPort(65500) && Settings.ValidPort(27190));
            string dl = Path.Combine(Sdk.Root, ".dl");
            L.Lang = "en";

            Mode("cut");
            SetupJob job = TestJob();
            check("cut connection is a network error", TryInstall(job) != null && job.Error == L.T("errNetwork"));
            check("partial file kept", Directory.Exists(dl) && Directory.GetFiles(dl, "*.part").Length == 1);
            Mode("bad");
            job = TestJob();
            TryInstall(job);
            check("damaged file found: " + job.Error, job.Error == L.T("errDamaged"));
            Mode("down");
            job = TestJob();
            TryInstall(job);
            check("server error: " + job.Error, job.Error == L.T("errNetwork"));
            Mode("slow");
            job = TestJob();
            SetupJob c = job;
            ThreadPool.QueueUserWorkItem(delegate { Thread.Sleep(1200); c.Cancel(); });
            System.Diagnostics.Stopwatch sw = System.Diagnostics.Stopwatch.StartNew();
            TryInstall(job);
            check("cancel in " + sw.ElapsedMilliseconds + " ms", job.Cancelled && sw.ElapsedMilliseconds < 3000);
            Mode("cut");
            TryInstall(TestJob());
            Mode("ok");
            job = TestJob();
            Exception ex = TryInstall(job);
            check("resumed and installed" + (ex == null ? "" : ": " + ex), ex == null);
            check("files in place", Sdk.ToolsReady && Sdk.ImageReady(36, true));
            check("downloads cleaned", !Directory.Exists(dl) && Directory.GetDirectories(Sdk.Root, ".tmp-*").Length == 0);
            check("nothing missing", Sdk.Missing(36, true).Count == 0);

            DeviceManager.Create("Mon téléphone", 36, true, 3072, 4, 16);
            string avd = null;
            foreach (string d in Directory.GetDirectories(Sdk.AvdHome, "*.avd")) avd = Path.GetFileName(d);
            string other = Environment.GetEnvironmentVariable("TWINPHONE_MOVE") ?? Path.Combine(Program.Root, "moved");
            bool same = string.Equals(Path.GetPathRoot(other), Path.GetPathRoot(Program.Root), StringComparison.OrdinalIgnoreCase);
            string from = Sdk.Home;
            bool stopped = false;
            if (!same)
            {
                try { Storage.Move(from, other, false, delegate { }, delegate { return true; }, delegate { }); } catch { stopped = true; }
                check("stopped copy leaves phones", stopped && Directory.Exists(Path.Combine(Sdk.AvdHome, avd)) && !Directory.Exists(Path.Combine(other, "avd")));
            }
            Storage.Move(from, other, same, delegate { }, delegate { return false; }, delegate { cfg.StorageFolder = other; Sdk.Storage = other; cfg.Save(); Install.FixPaths(Sdk.AvdHome); });
            check("phones moved " + (same ? "on the same drive" : "to another drive"), Directory.Exists(Path.Combine(other, "avd", avd)) && Sdk.ToolsReady && !Directory.Exists(Path.Combine(from, "avd")) && !Directory.Exists(Path.Combine(from, "sdk")));
            check("phone path updated", File.ReadAllText(Path.Combine(Sdk.AvdHome, Path.GetFileNameWithoutExtension(avd) + ".ini")).Contains(Path.Combine(other, "avd", avd)));
            check("folder remembered", Settings.Load().StorageFolder == other);

            Settings net = new Settings();
            net.Port = 27290;
            net.Temporary = true;
            DeviceManager dm = new DeviceManager(net);
            Bridge br = new Bridge(net, dm);
            br.Begin();
            Thread.Sleep(300);
            check("listens on the first port", CanConnect(27290));
            net.Port = 27390;
            br.Restart();
            Thread.Sleep(500);
            check("moves to the new port", CanConnect(27390) && !CanConnect(27290));
            net.AllowPairing = false;
            using (TcpClient t = new TcpClient("127.0.0.1", 27390))
            {
                NetworkStream s = t.GetStream();
                s.ReadTimeout = 5000;
                Send(s, new JObj().Put("t", "pair").Put("code", br.PairCode).Put("name", "Blocked"));
                string answer = Bridge.ReadLine(s, 65536);
                check("pairing off refuses: " + answer, answer != null && !answer.Contains("token"));
            }
            br.End();
            Console.WriteLine(bad == 0 ? "All good" : bad + " failed");
            return bad;
        }

        private static int CreateTest()
        {
            if (!Program.Test || (!Sdk.LicenseAccepted && Sdk.Missing(36, true).Count > 0)) { Console.WriteLine("Set TWINPHONE_HOME with an accepted license first"); return 2; }
            TrayApp app = new TrayApp(false, true);
            SetupJob job = TestJob();
            job.Name = "Lab phone";
            job.RamMb = 2048;
            job.Cores = 4;
            job.StorageGb = 8;
            app.CreatePhone(job);
            string last = "";
            DateTime start = DateTime.Now, shown = DateTime.MinValue;
            while (app.Job != null && job.Phase != JobPhase.Failed)
            {
                if (job.Title != last || (DateTime.Now - shown).TotalSeconds > 20) { last = job.Title; shown = DateTime.Now; Say(job.Title + ", " + job.Detail + ", " + Format.Percent(job.Progress)); }
                Thread.Sleep(200);
            }
            if (job.Phase == JobPhase.Failed) { Say("FAILED: " + job.Error); return 1; }
            Say("Created after " + (int)(DateTime.Now - start).TotalSeconds + " s");
            while ((DateTime.Now - start).TotalMinutes < 30)
            {
                foreach (VirtualPhone v in app.Dm.Snapshot())
                {
                    if (v.External) continue;
                    if (v.State == DevState.On) { Say("Running after " + (int)(DateTime.Now - start).TotalSeconds + " s, " + v.Serial); return 0; }
                    if (v.Error != null) { Say("FAILED: " + v.Error); return 1; }
                }
                Thread.Sleep(1000);
            }
            return 1;
        }

        private static bool CanConnect(int port)
        {
            try { using (new TcpClient("127.0.0.1", port)) return true; } catch { return false; }
        }

        private static bool MakePhones()
        {
            Directory.CreateDirectory(Path.Combine(Sdk.AvdHome, "Test_2.avd"));
            return true;
        }

        public static int SelfTest(string name)
        {
            if (name == "install") return InstallTest();
            if (name == "setup") return SetupTest();
            if (name == "create") return CreateTest();
            Settings cfg = Settings.Load();
            cfg.Port = 27290;
            cfg.Temporary = true;
            L.Lang = "en";
            DeviceManager dm = new DeviceManager(cfg);
            Bridge br = new Bridge(cfg, dm);
            br.Begin();
            dm.Refresh();
            VirtualPhone target = null;
            foreach (VirtualPhone v in dm.Snapshot())
                if (name == null || v.Name == name || v.Avd == name || v.Id == name) { target = v; break; }
            if (target == null) { Say("No virtual phone found"); return 2; }
            Say("Target " + target.Id + " state " + target.State);
            string token = null;
            int code = 1;
            try
            {
                using (TcpClient c = new TcpClient("127.0.0.1", cfg.Port))
                {
                    NetworkStream s = c.GetStream();
                    s.ReadTimeout = 400000;
                    Send(s, new JObj().Put("t", "pair").Put("code", "000000").Put("name", "Wrong"));
                    Say("Wrong code answer: " + Bridge.ReadLine(s, 65536));
                }
                using (TcpClient c = new TcpClient("127.0.0.1", cfg.Port))
                {
                    NetworkStream s = c.GetStream();
                    s.ReadTimeout = 400000;
                    Send(s, new JObj().Put("t", "pair").Put("code", br.PairCode).Put("name", "Selftest phone"));
                    JObj w = Json.Parse(Bridge.ReadLine(s, 65536));
                    token = w.Str("token");
                    Say("Paired: " + w.Str("t") + " pc " + w.Str("pc"));
                }
                using (TcpClient c = new TcpClient("127.0.0.1", cfg.Port))
                {
                    NetworkStream s = c.GetStream();
                    s.ReadTimeout = 400000;
                    Send(s, new JObj().Put("t", "hello").Put("token", token).Put("name", "Selftest phone"));
                    Say("Hello: " + Bridge.ReadLine(s, 65536));
                    Say("Devices: " + Bridge.ReadLine(s, 65536));
                    Thread pinger = new Thread(delegate() { try { while (true) { Thread.Sleep(4000); lock (s) Send(s, new JObj().Put("t", "ping")); } } catch { } });
                    pinger.IsBackground = true;
                    pinger.Start();
                    lock (s) Send(s, new JObj().Put("t", "start").Put("id", target.Id).Put("w", 1080).Put("h", 2340).Put("dpi", 440).Put("audio", true).Put("quality", "balanced"));
                    JObj ready = null;
                    while (ready == null)
                    {
                        JObj m = Json.Parse(Bridge.ReadLine(s, 65536));
                        string t = m.Str("t");
                        if (t == "ready") ready = m;
                        else if (t == "error") throw new Exception("Server error: " + m.Str("message"));
                        else if (t == "pong") { }
                        else if (t == "status") Say("Status " + m.Str("s"));
                    }
                    string sid = ready.Str("sid");
                    Say("Ready sid " + sid + " model " + ready.Str("model"));
                    TcpClient v = Open(cfg.Port, sid, "video");
                    TcpClient a = Open(cfg.Port, sid, "audio");
                    TcpClient k = Open(cfg.Port, sid, "control");
                    Stream vs = v.GetStream();
                    vs.ReadTimeout = 30000;
                    Say("Video codec " + Encoding.ASCII.GetString(Read(vs, 4)));
                    byte[] sess = Read(vs, 12);
                    int w = (int)BE(sess, 4, 4), h = (int)BE(sess, 8, 4);
                    Say("Session " + w + "x" + h + " flag " + sess[0].ToString("x2"));
                    for (int i = 0; i < 4; i++)
                    {
                        byte[] hd = Read(vs, 12);
                        int len = (int)BE(hd, 8, 4);
                        Read(vs, len);
                        Say("Video packet flags " + hd[0].ToString("x2") + " size " + len);
                    }
                    Stream au = a.GetStream();
                    au.ReadTimeout = 10000;
                    byte[] ac = Read(au, 4);
                    Say("Audio codec " + Encoding.ASCII.GetString(ac).Trim('\0'));
                    NetworkStream ks = k.GetStream();
                    ks.Write(Touch(0, w / 2, h / 2, w, h), 0, 32);
                    ks.Write(Touch(1, w / 2, h / 2, w, h), 0, 32);
                    ks.Write(new byte[] { 0, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0, 0 }, 0, 14);
                    ks.Write(new byte[] { 0, 1, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0, 0 }, 0, 14);
                    Say("Sent a tap and the Home key");
                    lock (s) Send(s, new JObj().Put("t", "rotate").Put("r", 1));
                    DateTime until = DateTime.Now.AddSeconds(8);
                    string moveSerial = target.Serial;
                    Thread mover = new Thread(delegate() { DateTime stopAt = DateTime.Now.AddSeconds(9); while (DateTime.Now < stopAt) { Adb.Shell(moveSerial, "input swipe 500 1500 500 300 200", 8000); Thread.Sleep(400); } });
                    mover.IsBackground = true;
                    mover.Start();
                    bool rotated = false;
                    while (DateTime.Now < until && !rotated)
                    {
                        byte[] hd = Read(vs, 12);
                        if ((hd[0] & 0x80) != 0)
                        {
                            Say("New session " + BE(hd, 4, 4) + "x" + BE(hd, 8, 4) + " after rotation");
                            rotated = true;
                        }
                        else Read(vs, (int)BE(hd, 8, 4));
                    }
                    if (!rotated) Say("No rotation seen");
                    lock (s) Send(s, new JObj().Put("t", "rotate").Put("r", 0));
                    Thread.Sleep(800);
                    int asks = 0;
                    Thread listen = new Thread(delegate()
                    {
                        try
                        {
                            while (true)
                            {
                                string line = Bridge.ReadLine(s, 65536);
                                if (line == null) break;
                                if (Json.Parse(line).Str("t") == "keyframe")
                                {
                                    Interlocked.Increment(ref asks);
                                    lock (ks) ks.Write(new byte[] { 17 }, 0, 1);
                                }
                            }
                        }
                        catch { }
                    });
                    listen.IsBackground = true;
                    listen.Start();
                    string serial = target.Serial;
                    Say("Stalling the phone side for 20 s while the screen changes");
                    DateTime stallEnd = DateTime.Now.AddSeconds(20);
                    int swipe = 0;
                    while (DateTime.Now < stallEnd)
                    {
                        Adb.Shell(serial, swipe++ % 2 == 0 ? "input swipe 500 1500 500 300 300" : "input keyevent KEYCODE_HOME", 8000);
                        Thread.Sleep(300);
                    }
                    Say("Resuming, keyframe requests so far " + asks);
                    DateTime keyBy = DateTime.Now.AddSeconds(10);
                    int read = 0;
                    bool gotKey = false;
                    while (DateTime.Now < keyBy && !gotKey)
                    {
                        byte[] hd = Read(vs, 12);
                        if ((hd[0] & 0x80) != 0) continue;
                        int len = (int)BE(hd, 8, 4);
                        if (len < 0 || len > (64 << 20)) throw new Exception("Broken video stream after stall, size " + len);
                        Read(vs, len);
                        read++;
                        if ((hd[0] & 0x20) != 0 && read > 1) gotKey = true;
                    }
                    Say("After stall: " + read + " packets, keyframe " + (gotKey ? "yes" : "no") + ", requests " + asks);
                    DateTime liveUntil = DateTime.Now.AddSeconds(5);
                    int more = 0;
                    while (DateTime.Now < liveUntil)
                    {
                        Adb.Shell(serial, "input swipe 500 1500 500 300 200", 8000);
                        byte[] hd = Read(vs, 12);
                        if ((hd[0] & 0x80) == 0) Read(vs, (int)BE(hd, 8, 4));
                        more++;
                    }
                    Say("Still streaming: " + more + " packets in 5 s");
                    if (!gotKey) throw new Exception("No keyframe after the stall");
                    string soak = Environment.GetEnvironmentVariable("TWINPHONE_SOAK");
                    if (!string.IsNullOrEmpty(soak))
                    {
                        bool soakDone = false;
                        long soakBytes = 0;
                        Thread slow = new Thread(delegate()
                        {
                            try
                            {
                                byte[] chunk = new byte[16384];
                                while (!soakDone)
                                {
                                    int n = vs.Read(chunk, 0, chunk.Length);
                                    if (n <= 0) break;
                                    soakBytes += n;
                                    if (Environment.GetEnvironmentVariable("TWINPHONE_FAST") == null) Thread.Sleep(20);
                                }
                            }
                            catch { }
                        });
                        slow.IsBackground = true;
                        Thread audioRead = new Thread(delegate() { try { byte[] ab = new byte[8192]; while (!soakDone && au.Read(ab, 0, ab.Length) > 0) { } } catch { } });
                        audioRead.IsBackground = true;
                        audioRead.Start();
                        slow.Start();
                        DateTime soakEnd = DateTime.Now.AddSeconds(int.Parse(soak));
                        int step = 0, rot = 0;
                        while (DateTime.Now < soakEnd)
                        {
                            if (step % 30 == 29) { rot = (rot + 1) % 2; lock (s) Send(s, new JObj().Put("t", "rotate").Put("r", rot)); }
                            Adb.Shell(serial, step % 3 == 2 ? "input keyevent KEYCODE_HOME" : "input swipe 500 1500 500 300 150", 8000);
                            step++;
                            Thread.Sleep(150);
                        }
                        soakDone = true;
                        Say("Soak done: " + step + " actions, " + (soakBytes >> 10) + " KB read slowly, keyframe requests " + asks);
                    }
                    lock (s) Send(s, new JObj().Put("t", "bye"));
                    v.Close(); a.Close(); k.Close();
                    code = 0;
                }
            }
            catch (Exception ex) { Say("FAILED: " + ex.Message); }
            finally
            {
                foreach (PairedPhone p in Phones.All()) if (p.Name == "Selftest phone") Phones.Forget(p.Id);
                Thread.Sleep(500);
                br.End();
            }
            Say(code == 0 ? "PASS" : "FAIL");
            return code;
        }

        private static TcpClient Open(int port, string sid, string kind)
        {
            TcpClient c = new TcpClient("127.0.0.1", port);
            c.NoDelay = true;
            byte[] b = Encoding.UTF8.GetBytes("TWIN1 STREAM " + sid + " " + kind + "\n");
            c.GetStream().Write(b, 0, b.Length);
            return c;
        }

        private static byte[] Touch(int action, int x, int y, int w, int h)
        {
            byte[] b = new byte[32];
            b[0] = 2;
            b[1] = (byte)action;
            long pid = -2;
            for (int i = 0; i < 8; i++) b[2 + i] = (byte)(pid >> (56 - 8 * i));
            Put(b, 10, x); Put(b, 14, y);
            b[18] = (byte)(w >> 8); b[19] = (byte)w;
            b[20] = (byte)(h >> 8); b[21] = (byte)h;
            b[22] = 0xff; b[23] = 0xff;
            Put(b, 24, 0); Put(b, 28, 0);
            return b;
        }

        private static void Put(byte[] b, int o, int v)
        {
            b[o] = (byte)(v >> 24); b[o + 1] = (byte)(v >> 16); b[o + 2] = (byte)(v >> 8); b[o + 3] = (byte)v;
        }
    }
}
