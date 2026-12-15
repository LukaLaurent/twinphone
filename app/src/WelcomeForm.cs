using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace Twinphone
{
    internal enum WelcomeChoice { None, Launch, Open, Stop }

    internal sealed class WelcomeForm : Form
    {
        private const int W = 520;
        private readonly bool running;
        private readonly float sc;
        private readonly Settings cfg;
        private readonly Timer fade = new Timer();
        private Toggle desktop, startMenu, startup;
        private Bitmap logo;
        private bool leaving;

        public WelcomeChoice Choice { get; private set; }

        public static WelcomeChoice Ask(bool running)
        {
            using (WelcomeForm f = new WelcomeForm(running, Settings.Load()))
            {
                f.Opacity = 0;
                Application.Run(f);
                return f.Choice;
            }
        }

        public WelcomeForm(bool running, Settings cfg)
        {
            this.running = running;
            this.cfg = cfg;
            L.Lang = cfg.Language;
            Theme.Apply(cfg.Theme);
            MonitorInfo m = Monitors.AtCursor();
            sc = m == null ? 1f : m.Dpi / 96f;
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.Manual;
            AutoScaleMode = AutoScaleMode.None;
            DoubleBuffered = true;
            KeyPreview = true;
            Text = "Twinphone";
            Icon = Icons.MakeIcon(Math.Max(32, D(32)), Mark.Ready);
            BackColor = Theme.P.Bg;
            ClientSize = new Size(D(W), D(400));
            Build();
            if (m != null) Location = new Point(m.Work.Left + (m.Work.Width - Width) / 2, m.Work.Top + (m.Work.Height - Height) / 2);
            fade.Interval = 15;
            fade.Tick += OnFade;
            MouseDown += Drag;
        }

        private int D(float v) { return (int)Math.Round(v * sc); }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                cp.ClassStyle |= 0x20000;
                return cp;
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            try
            {
                int round = 2;
                Native.DwmSetWindowAttribute(Handle, 33, ref round, 4);
                Color c = Theme.P.Border;
                int colorRef = c.R | (c.G << 8) | (c.B << 16);
                Native.DwmSetWindowAttribute(Handle, 34, ref colorRef, 4);
            }
            catch { }
        }

        private void Build()
        {
            Palette p = Theme.P;
            int pad = D(28), cw = ClientSize.Width - 2 * pad;
            logo = Icons.App(D(56), Mark.Ready);
            ImageBox icon = new ImageBox(sc, logo);
            icon.Location = new Point(pad, D(30));
            icon.MouseDown += Drag;
            Controls.Add(icon);

            CloseButton close = new CloseButton(sc);
            close.Location = new Point(ClientSize.Width - D(15) - close.Width, D(15));
            close.Click += delegate { Finish(WelcomeChoice.None); };
            Controls.Add(close);

            int tx = icon.Right + D(16);
            Label title = Ui.Text("Twinphone", Fonts.Head(24f * sc), p.Text, p.Bg);
            Label sub = Ui.Text(L.T(running ? "wRunning" : "wReady"), Fonts.Body(13.5f * sc), p.Muted, p.Bg);
            sub.MaximumSize = new Size(ClientSize.Width - tx - pad, 0);
            int block = title.PreferredHeight + D(2) + sub.PreferredHeight;
            title.Location = new Point(tx, icon.Top + (icon.Height - block) / 2);
            sub.Location = new Point(tx + D(1), title.Top + title.PreferredHeight + D(2));
            title.MouseDown += Drag;
            Controls.Add(title);
            Controls.Add(sub);

            bool hasDesktop = File.Exists(Shortcuts.DesktopPath), hasMenu = File.Exists(Shortcuts.StartMenuPath);
            bool first = !hasDesktop && !hasMenu && !cfg.Welcomed;
            desktop = new Toggle(sc, first || hasDesktop);
            startMenu = new Toggle(sc, first || hasMenu);
            startup = new Toggle(sc, Startup.IsSet());
            List<KeyValuePair<string, Toggle>> rows = new List<KeyValuePair<string, Toggle>>();
            rows.Add(new KeyValuePair<string, Toggle>("wDesktop", desktop));
            rows.Add(new KeyValuePair<string, Toggle>("wStartMenu", startMenu));
            if (!running) rows.Add(new KeyValuePair<string, Toggle>("startup", startup));

            int row = D(58);
            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, icon.Bottom + D(26), cw, row * rows.Count);
            for (int i = 0; i < rows.Count; i++)
            {
                if (i > 0) card.Dividers.Add(row * i);
                Label t = Ui.Text(L.T(rows[i].Key), Fonts.Strong(14.5f * sc), p.Text, p.Surface);
                t.Location = new Point(D(20), row * i + (row - t.PreferredHeight) / 2);
                Toggle g = rows[i].Value;
                g.Location = new Point(cw - D(20) - g.Width, row * i + (row - g.Height) / 2);
                card.Controls.Add(t);
                card.Controls.Add(g);
            }
            Controls.Add(card);

            Label hint = Ui.Text(L.T("wHint"), Fonts.Body(13f * sc), p.Muted, p.Bg);
            hint.MaximumSize = new Size(cw, 0);
            hint.Location = new Point(pad + D(2), card.Bottom + D(14));
            Controls.Add(hint);

            PillButton main = new PillButton(sc, L.T(running ? "menuOpen" : "wLaunch"), true, delegate
            {
                Save();
                Finish(running ? WelcomeChoice.Open : WelcomeChoice.Launch);
            });
            PillButton other = new PillButton(sc, L.T(running ? "wStop" : "wSave"), false, delegate
            {
                Save();
                Finish(running ? WelcomeChoice.Stop : WelcomeChoice.None);
            });
            main.Location = new Point(pad + cw - main.Width, hint.Top + hint.PreferredHeight + D(24));
            other.Location = new Point(main.Left - D(10) - other.Width, main.Top);
            Label version = Ui.Text(L.F("versionLabel", Program.Version), Fonts.Body(13f * sc), p.Muted, p.Bg);
            version.Location = new Point(pad + D(2), main.Top + (main.Height - version.PreferredHeight) / 2);
            Controls.Add(version);
            Controls.Add(main);
            Controls.Add(other);
            ClientSize = new Size(ClientSize.Width, main.Bottom + D(26));
            ActiveControl = main;
        }

        private void Save()
        {
            try { Shortcuts.Apply(startMenu.Checked, desktop.Checked); }
            catch (Exception ex)
            {
                Log.Error("Shortcuts: " + ex.Message);
                MessageBox.Show(this, L.F("wError", ex.Message), "Twinphone", MessageBoxButtons.OK, MessageBoxIcon.Warning);
            }
            if (running) return;
            cfg.Welcomed = true;
            cfg.StartWithWindows = startup.Checked;
            cfg.Save();
            if (startup.Checked != Startup.IsSet()) Startup.Set(startup.Checked);
        }

        private void Finish(WelcomeChoice c)
        {
            if (leaving) return;
            Choice = c;
            leaving = true;
            fade.Start();
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            if (keyData == Keys.Escape) { Finish(WelcomeChoice.None); return true; }
            return base.ProcessCmdKey(ref msg, keyData);
        }

        protected override void OnShown(EventArgs e)
        {
            base.OnShown(e);
            Activate();
            fade.Start();
        }

        private void OnFade(object sender, EventArgs e)
        {
            if (leaving)
            {
                if (Opacity <= 0.15) { fade.Stop(); Close(); }
                else Opacity -= 0.15;
            }
            else if (Opacity >= 0.85) { Opacity = 1; fade.Stop(); }
            else Opacity += 0.15;
        }

        private void Drag(object sender, MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left) return;
            Native.ReleaseCapture();
            Native.SendMessage(Handle, Native.WM_NCLBUTTONDOWN, new IntPtr(Native.HTCAPTION), IntPtr.Zero);
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) fade.Dispose();
            base.Dispose(disposing);
        }
    }

    internal static class Shortcuts
    {
        private static string Folder(Environment.SpecialFolder f, string test)
        {
            if (string.IsNullOrEmpty(Environment.GetEnvironmentVariable("TWINPHONE_HOME"))) return Environment.GetFolderPath(f);
            string dir = Path.Combine(Program.DataDir, test);
            Directory.CreateDirectory(dir);
            return dir;
        }

        public static string IconPath { get { return Path.Combine(Program.DataDir, "Twinphone.ico"); } }
        public static string StartMenuPath { get { return Path.Combine(Folder(Environment.SpecialFolder.Programs, "test-menu"), "Twinphone.lnk"); } }
        public static string DesktopPath { get { return Path.Combine(Folder(Environment.SpecialFolder.DesktopDirectory, "test-desktop"), "Twinphone.lnk"); } }

        public static void Apply(bool startMenu, bool desktop)
        {
            if (startMenu || desktop) WriteIcon(IconPath);
            Set(StartMenuPath, startMenu);
            Set(DesktopPath, desktop);
        }

        private static void Set(string lnk, bool on)
        {
            if (on) { Create(lnk); Log.Info("Shortcut saved: " + lnk); }
            else if (File.Exists(lnk)) { File.Delete(lnk); Log.Info("Shortcut removed: " + lnk); }
        }

        private static void Create(string lnk)
        {
            Type t = Type.GetTypeFromProgID("WScript.Shell");
            object shell = Activator.CreateInstance(t);
            try
            {
                object s = t.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { lnk });
                string[,] values =
                {
                    { "TargetPath", Program.LauncherExe }, { "Arguments", Program.LauncherArgs },
                    { "WorkingDirectory", Program.AppDir }, { "Description", "Twinphone" }, { "IconLocation", IconPath + ",0" }
                };
                for (int i = 0; i < values.GetLength(0); i++)
                    s.GetType().InvokeMember(values[i, 0], BindingFlags.SetProperty, null, s, new object[] { values[i, 1] });
                s.GetType().InvokeMember("WindowStyle", BindingFlags.SetProperty, null, s, new object[] { 7 });
                s.GetType().InvokeMember("Save", BindingFlags.InvokeMethod, null, s, null);
                Marshal.FinalReleaseComObject(s);
            }
            finally { Marshal.FinalReleaseComObject(shell); }
        }

        private static void WriteIcon(string path)
        {
            int[] sizes = { 16, 20, 24, 32, 48, 64, 256 };
            List<byte[]> images = new List<byte[]>();
            foreach (int size in sizes)
                using (Bitmap b = Icons.App(size, Mark.Ready))
                using (MemoryStream ms = new MemoryStream())
                {
                    b.Save(ms, ImageFormat.Png);
                    images.Add(ms.ToArray());
                }
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            using (BinaryWriter w = new BinaryWriter(File.Create(path)))
            {
                w.Write((short)0);
                w.Write((short)1);
                w.Write((short)sizes.Length);
                int offset = 6 + 16 * sizes.Length;
                for (int i = 0; i < sizes.Length; i++)
                {
                    byte dim = (byte)(sizes[i] == 256 ? 0 : sizes[i]);
                    w.Write(dim);
                    w.Write(dim);
                    w.Write((short)0);
                    w.Write((short)1);
                    w.Write((short)32);
                    w.Write(images[i].Length);
                    w.Write(offset);
                    offset += images[i].Length;
                }
                foreach (byte[] img in images) w.Write(img);
            }
        }
    }
}
