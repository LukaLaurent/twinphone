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
        public static void Render(string dir)
        {
            Directory.CreateDirectory(dir);
            try { Application.EnableVisualStyles(); } catch { }
            TrayApp app = new TrayApp(false, true);
            app.Dm.Refresh();
            string[] themes = { "light", "dark" };
            string[] langs = { "en", "fr" };
            string[] tabs = { "home", "settings", "about", "create" };
            foreach (string theme in themes)
            {
                Theme.Apply(theme);
                foreach (string lang in langs)
                {
                    L.Lang = lang;
                    for (int t = 0; t < tabs.Length; t++) Shot(app, t, Path.Combine(dir, theme + "-" + lang + "-" + tabs[t] + ".png"));
                }
            }
            foreach (string theme in themes)
                foreach (string lang in langs)
                    {
                        Theme.Apply(theme);
                        L.Lang = lang;
                        Settings c = new Settings();
                        c.Theme = theme;
                        c.Language = lang;
                        using (WelcomeForm f = new WelcomeForm(c, null))
                        {
                            f.Location = new Point(-30000, -30000);
                            f.Show();
                            Application.DoEvents();
                            using (Bitmap b = new Bitmap(f.Width, f.Height))
                            {
                                f.DrawToBitmap(b, new Rectangle(0, 0, f.Width, f.Height));
                                b.Save(Path.Combine(dir, theme + "-" + lang + "-welcome.png"), ImageFormat.Png);
                            }
                        }
                        foreach (string key in new[] { "uninstallAsk", "wDrive" })
                            using (Form f = Dialogs.Build(null, L.T(key == "wDrive" ? "installTitle" : "uninstallTitle"), L.F(key, "D:\\"), key == "wDrive" ? "OK" : L.T("uninstall"), key == "wDrive" ? null : L.T("cancel"), key != "wDrive"))
                            {
                                f.StartPosition = FormStartPosition.Manual;
                                f.Location = new Point(-30000, -30000);
                                f.Show();
                                Application.DoEvents();
                                using (Bitmap b = new Bitmap(f.Width, f.Height))
                                {
                                    f.DrawToBitmap(b, new Rectangle(0, 0, f.Width, f.Height));
                                    b.Save(Path.Combine(dir, theme + "-" + lang + "-" + key + ".png"), ImageFormat.Png);
                                }
                            }
                    }
            int[] sizes = { 16, 20, 24, 32, 48, 64, 128 };
            Mark[] marks = { Mark.Off, Mark.Ready, Mark.Live };
            using (Bitmap sheet = new Bitmap(360, 3 * 140))
            using (Graphics g = Graphics.FromImage(sheet))
            {
                g.Clear(Color.FromArgb(200, 200, 200));
                for (int m = 0; m < marks.Length; m++)
                {
                    int x = 4;
                    foreach (int s in sizes)
                    {
                        using (Bitmap b = Icons.App(s, marks[m])) g.DrawImage(b, x, m * 140 + 4, s, s);
                        x += s + 4;
                    }
                }
                sheet.Save(Path.Combine(dir, "icons.png"), ImageFormat.Png);
            }
            foreach (int s in new[] { 48, 72, 96, 144, 192, 512 })
                using (Bitmap b = Icons.App(s, Mark.Ready)) b.Save(Path.Combine(dir, "app-" + s + ".png"), ImageFormat.Png);
        }

        private static void Shot(TrayApp app, int tab, string path)
        {
            using (MainForm f = new MainForm(app, tab))
            {
                f.Location = new Point(-30000, -30000);
                f.Show();
                Application.DoEvents();
                using (Bitmap b = new Bitmap(f.Width, f.Height))
                {
                    f.DrawToBitmap(b, new Rectangle(0, 0, f.Width, f.Height));
                    b.Save(path, ImageFormat.Png);
                }
                f.Close();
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
            check("settings copied", File.Exists(Path.Combine(data, "settings.ini")));
            check("registered", Install.InstalledFolder == target);
            check("shortcuts", File.Exists(Install.DesktopPath) && File.Exists(Install.StartMenuPath));
            check("folder with phones refused", MakePhones() && Install.Problem(target) != null);
            Install.Uninstall();
            check("unregistered", Install.InstalledFolder == null && !File.Exists(Install.DesktopPath) && !File.Exists(Install.StartMenuPath));
            Console.WriteLine(bad == 0 ? "All good" : bad + " failed");
            return bad;
        }

        private static bool MakePhones()
        {
            Directory.CreateDirectory(Path.Combine(Sdk.AvdHome, "Test_2.avd"));
            return true;
        }

        public static int SelfTest(string name)
        {
            if (name == "install") return InstallTest();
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
