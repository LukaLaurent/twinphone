using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace Twinphone
{
    internal sealed class TrayApp : ApplicationContext
    {
        public readonly Settings Cfg;
        public readonly DeviceManager Dm;
        public readonly Bridge Br;
        private readonly bool preview;
        private readonly Control invoker;
        private NotifyIcon tray;
        private ContextMenuStrip menu;
        private Icon trayIcon;
        private Mark trayMark = (Mark)(-1);
        private MainForm window;
        private bool exiting;
        private int pendingRefresh;

        public bool SetupBusy { get; private set; }
        public double SetupProgress { get; private set; }
        public string SetupError { get; private set; }
        public bool FirewallReady { get; private set; }

        public TrayApp(bool showWindow, bool preview)
        {
            this.preview = preview;
            invoker = new Control();
            invoker.CreateControl();
            Cfg = Settings.Load();
            L.Lang = Cfg.Language;
            Theme.Apply(Cfg.Theme);
            Dm = new DeviceManager(Cfg);
            Br = new Bridge(Cfg, Dm);
            if (preview) return;

            Dm.Changed += Notify;
            Br.Changed += Notify;
            menu = new ContextMenuStrip();
            menu.ShowImageMargin = false;
            menu.Padding = new Padding(2, 4, 2, 4);
            menu.Opening += delegate { BuildMenu(); };
            BuildMenu();
            tray = new NotifyIcon();
            tray.ContextMenuStrip = menu;
            tray.MouseClick += delegate(object s, MouseEventArgs e) { if (e.Button == MouseButtons.Left) OpenWindow(); };
            UpdateTray();
            tray.Visible = true;

            if (Cfg.StartWithWindows != Startup.IsSet()) Startup.Set(Cfg.StartWithWindows);
            SystemEvents.UserPreferenceChanged += OnUserPreference;
            Install.FixPaths(Sdk.AvdHome);
            Install.RefreshShortcuts();
            Br.Begin();
            Dm.Begin();
            ThreadPool.QueueUserWorkItem(delegate { FirewallReady = Firewall.Ready(); Notify(); });
            if (Cfg.StartLast && Sdk.ToolsReady)
            {
                ThreadPool.QueueUserWorkItem(delegate
                {
                    Thread.Sleep(1500);
                    Dm.Refresh();
                    VirtualPhone p = Dm.Find(Cfg.LastDevice);
                    if (p != null && p.State == DevState.Off) Dm.StartAsync(p);
                });
            }
            Log.Info("Started, version " + Program.Version);
            if (showWindow) Post(OpenWindow);
        }

        public void Post(Action a)
        {
            try { if (!invoker.IsDisposed) invoker.BeginInvoke(a); }
            catch { }
        }

        public Mark CurrentMark
        {
            get
            {
                if (Br.Sessions().Count > 0) return Mark.Live;
                foreach (VirtualPhone p in Dm.Snapshot()) if (!p.External && p.State == DevState.On) return Mark.Ready;
                return Mark.Off;
            }
        }

        private void Notify()
        {
            if (Interlocked.Exchange(ref pendingRefresh, 1) == 1) return;
            Post(delegate
            {
                Interlocked.Exchange(ref pendingRefresh, 0);
                UpdateTray();
                if (window != null && !window.IsDisposed) window.RefreshState();
            });
        }

        private void UpdateTray()
        {
            if (tray == null) return;
            Mark m = CurrentMark;
            if (m != trayMark)
            {
                trayMark = m;
                Icon old = trayIcon;
                trayIcon = Icons.MakeIcon(Math.Max(16, SystemInformation.SmallIconSize.Width), m);
                tray.Icon = trayIcon;
                if (old != null) old.Dispose();
            }
            string tip = "Twinphone\n" + StatusTitle();
            tray.Text = tip.Length > 63 ? tip.Substring(0, 63) : tip;
        }

        public string StatusTitle()
        {
            if (Br.ListenError != null) return L.T("stPortBusy");
            List<Session> live = Br.Sessions();
            if (live.Count > 0) return L.F("stLive", live[0].Phone.Name);
            if (!Sdk.ToolsReady) return L.T("stSetup");
            bool any = false;
            foreach (VirtualPhone p in Dm.Snapshot()) if (p.Avd != null || p.External) any = true;
            if (!any) return L.T("stEmpty");
            return L.T("stReady");
        }

        public string StatusHint()
        {
            if (Br.ListenError != null) return L.F("hintPortBusy", Cfg.Port);
            List<Session> live = Br.Sessions();
            if (live.Count > 1) return L.F("hintLiveMany", live.Count);
            if (live.Count == 1) return L.F("hintLive", live[0].Device.Name);
            if (!Sdk.ToolsReady) return L.T("hintSetup");
            bool any = false;
            foreach (VirtualPhone p in Dm.Snapshot()) if (p.Avd != null || p.External) any = true;
            if (!any) return L.T("hintEmpty");
            return L.F("hintReady", Bridge.PcName);
        }

        private void BuildMenu()
        {
            Palette p = Theme.P;
            MonitorInfo mon = Monitors.AtCursor();
            float px = 14f * (mon == null ? 1f : mon.Dpi / 96f);
            menu.Items.Clear();
            menu.Font = Fonts.Body(px);
            menu.Renderer = new MenuRenderer();
            menu.BackColor = p.Surface;
            ToolStripMenuItem title = new ToolStripMenuItem("Twinphone");
            title.Enabled = false;
            title.Font = Fonts.Strong(px);
            menu.Items.Add(title);
            menu.Items.Add(new ToolStripSeparator());
            int count = 0;
            foreach (VirtualPhone v in Dm.Snapshot())
            {
                if (v.External || v.Avd == null) continue;
                VirtualPhone x = v;
                bool on = v.State == DevState.On || v.State == DevState.Starting;
                ToolStripMenuItem it = new ToolStripMenuItem(L.F(on ? "menuStop" : "menuStart", v.Name), null, delegate
                {
                    if (x.State == DevState.Off) Dm.StartAsync(x); else Dm.StopAsync(x);
                });
                it.Enabled = Dm.Checked && (v.State == DevState.Off || v.State == DevState.On || v.State == DevState.Starting) && v.Task == null;
                menu.Items.Add(it);
                count++;
            }
            if (count > 0) menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(new ToolStripMenuItem(L.T("menuOpen"), null, delegate { OpenWindow(); }));
            menu.Items.Add(new ToolStripMenuItem(L.T("menuQuit"), null, delegate { ExitApp(); }));
        }

        public void OpenWindow()
        {
            if (exiting) return;
            if (window != null && !window.IsDisposed)
            {
                if (window.WindowState == FormWindowState.Minimized) window.WindowState = FormWindowState.Normal;
                window.Activate();
                return;
            }
            window = new MainForm(this, 0);
            window.FormClosed += delegate { window = null; };
            window.Show();
            window.Activate();
            ThreadPool.QueueUserWorkItem(delegate { Dm.Refresh(); });
        }

        public void SetLanguage(string lang)
        {
            Cfg.Language = lang;
            L.Lang = lang;
            Cfg.Save();
            if (window != null) window.Rebuild();
            UpdateTray();
        }

        public void SetTheme(string mode)
        {
            Cfg.Theme = mode;
            Theme.Apply(mode);
            Cfg.Save();
            if (window != null) window.Rebuild();
        }

        public void SetStartup(bool on)
        {
            Cfg.StartWithWindows = on;
            Cfg.Save();
            Startup.Set(on);
        }

        public void SetFlag(string name, bool on)
        {
            if (name == "startLast") Cfg.StartLast = on;
            else if (name == "stopOnQuit") Cfg.StopOnQuit = on;
            else if (name == "showWindow") Cfg.ShowWindow = on;
            else if (name == "findOthers") Cfg.FindOthers = on;
            Cfg.Save();
            Log.Info("Setting " + name + " = " + on);
            if (name == "findOthers") ThreadPool.QueueUserWorkItem(delegate { Dm.Refresh(); });
        }

        public void AllowFirewall()
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                try { Firewall.Allow(Cfg.Port); }
                catch (Exception ex) { Log.Warn("Firewall: " + ex.Message); }
                FirewallReady = Firewall.Ready();
                Notify();
            });
        }

        public void ShowLicense()
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    string text;
                    Sdk.Resolve(new List<string> { "platform-tools" }, out text);
                    string file = Path.Combine(Path.GetTempPath(), "Android SDK License.txt");
                    File.WriteAllText(file, (text ?? "").Replace("\r\n", "\n").Replace("\n", "\r\n"), Encoding.UTF8);
                    Process.Start("notepad.exe", "\"" + file + "\"");
                }
                catch (Exception ex) { Log.Warn("License: " + ex.Message); }
            });
        }

        public void InstallTools()
        {
            if (SetupBusy) return;
            SetupBusy = true;
            SetupError = null;
            SetupProgress = 0;
            Notify();
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    string text;
                    List<RemotePackage> pk = Sdk.Resolve(new List<string> { "platform-tools", "emulator" }, out text);
                    Sdk.AcceptLicense(text);
                    Sdk.Install(pk, delegate(long d, long t) { SetupProgress = t > 0 ? (double)d / t : 0; Notify(); }, delegate { return exiting; });
                    Log.Info("Android tools installed");
                }
                catch (Exception ex)
                {
                    SetupError = L.F("errDownload", ex.Message);
                    Log.Error("Install tools: " + ex);
                }
                SetupBusy = false;
                Dm.Refresh();
                Notify();
            });
        }

        public void CreatePhone(string name, int api, bool playStore, int ramMb, int cores, int storageGb)
        {
            VirtualPhone pending = new VirtualPhone();
            pending.Id = "new:" + Guid.NewGuid().ToString("N");
            pending.Name = name;
            pending.Api = api;
            pending.PlayStore = playStore;
            pending.Task = L.T("stateInstall");
            Dm.AddPending(pending);
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    if (!Sdk.ImageReady(api, playStore))
                    {
                        string text;
                        List<RemotePackage> pk = Sdk.Resolve(new List<string> { Sdk.ImagePath(api, playStore) }, out text);
                        if (!Sdk.LicenseAccepted) Sdk.AcceptLicense(text);
                        int last = -1;
                        Sdk.Install(pk, delegate(long d, long t)
                        {
                            int pct = t > 0 ? (int)(d * 100 / t) : 0;
                            if (pct == last) return;
                            last = pct;
                            Dm.SetTask(pending, pct >= 100 ? L.T("stateInstall") : L.F("stateDownload", pct));
                        }, delegate { return exiting; });
                    }
                    string id = DeviceManager.Create(name, api, playStore, ramMb, cores, storageGb);
                    Dm.RemovePending(pending);
                    Dm.Refresh();
                    VirtualPhone created = Dm.Find(id);
                    if (created != null) Dm.StartAsync(created);
                }
                catch (Exception ex)
                {
                    Log.Error("Create phone: " + ex);
                    Dm.RemovePending(pending);
                    Post(delegate { MessageBox.Show(L.F("errDownload", ex.Message), "Twinphone", MessageBoxButtons.OK, MessageBoxIcon.Warning); });
                }
            });
        }

        private void OnUserPreference(object sender, UserPreferenceChangedEventArgs e)
        {
            Post(delegate
            {
                if (Cfg.Theme != "system") return;
                bool was = Theme.P.Dark;
                Theme.Apply("system");
                if (was != Theme.P.Dark && window != null) window.Rebuild();
            });
        }

        public void StopEverything()
        {
            Br.End();
            Dm.Shutdown(true);
        }

        public void ExitApp()
        {
            if (exiting) return;
            exiting = true;
            if (window != null && !window.IsDisposed) window.Close();
            if (tray != null)
            {
                tray.Text = "Twinphone\n" + L.T("quitting");
            }
            SystemEvents.UserPreferenceChanged -= OnUserPreference;
            Thread t = new Thread(delegate()
            {
                try
                {
                    Br.End();
                    Dm.Shutdown(Cfg.StopOnQuit);
                }
                catch (Exception ex) { Log.Error("Quit: " + ex.Message); }
                Log.Info("Stopped");
                Post(delegate
                {
                    if (tray != null)
                    {
                        tray.Visible = false;
                        tray.Dispose();
                    }
                    ExitThread();
                });
            });
            t.IsBackground = true;
            t.Start();
        }
    }

    internal sealed class MenuRenderer : ToolStripProfessionalRenderer
    {
        public MenuRenderer() : base(new MenuColors()) { RoundedEdges = false; }

        protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e)
        {
            Palette p = Theme.P;
            e.TextColor = e.Item.Enabled ? p.Text : p.Muted;
            base.OnRenderItemText(e);
        }
    }

    internal sealed class MenuColors : ProfessionalColorTable
    {
        private static Palette P { get { return Theme.P; } }
        public override Color MenuItemSelected { get { return P.HoverFill; } }
        public override Color MenuItemBorder { get { return P.HoverFill; } }
        public override Color MenuBorder { get { return P.Border; } }
        public override Color ToolStripDropDownBackground { get { return P.Surface; } }
        public override Color ImageMarginGradientBegin { get { return P.Surface; } }
        public override Color ImageMarginGradientMiddle { get { return P.Surface; } }
        public override Color ImageMarginGradientEnd { get { return P.Surface; } }
        public override Color SeparatorDark { get { return P.Border; } }
        public override Color SeparatorLight { get { return P.Surface; } }
    }
}
