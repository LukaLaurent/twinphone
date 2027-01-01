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

        public SetupJob Job;
        public bool FirewallReady = true;
        public string VirtProblem;
        public double StorageProgress = -1;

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
            if (!Cfg.SetupKnown)
            {
                Cfg.SetupKnown = true;
                Cfg.SetupDone = DeviceManager.HasAvds() || Phones.All().Count > 0;
                Cfg.Save();
            }
            if (Program.Packaged) { bool on = Startup.IsSet(); if (on != Cfg.StartWithWindows) { Cfg.StartWithWindows = on; Cfg.Save(); } }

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
            ThreadPool.QueueUserWorkItem(delegate { FirewallReady = Firewall.Ready(Cfg.Port); VirtProblem = Virt.Problem(); if (VirtProblem != null) Log.Warn("Virtualization: " + VirtProblem); Notify(); });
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
                it.Enabled = Dm.Checked && (v.State == DevState.Off || v.State == DevState.On || v.State == DevState.Starting);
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
            Program.CloseSplash();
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
            if (Program.Ready != null) { Action<Form> ready = Program.Ready; Program.Ready = null; ready(window); }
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
            else if (name == "allowPairing") Cfg.AllowPairing = on;
            else if (name == "softwareGraphics") Cfg.SoftwareGraphics = on;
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
                FirewallReady = Firewall.Ready(Cfg.Port);
                Notify();
            });
        }

        public string SetPort(int port)
        {
            if (port == Cfg.Port) return null;
            if (!Settings.ValidPort(port)) return L.T("portInvalid");
            if (!Bridge.PortFree(port)) return L.F("hintPortBusy", port);
            Cfg.Port = port;
            Cfg.Save();
            Br.Restart();
            ThreadPool.QueueUserWorkItem(delegate { FirewallReady = Firewall.Ready(port); Notify(); });
            return null;
        }

        public void FinishSetup()
        {
            Cfg.SetupKnown = true;
            Cfg.SetupDone = true;
            Cfg.Save();
            if (window != null) window.Rebuild();
        }

        public void LoadLicense(Action<string> done)
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                string text = null;
                try { Sdk.Resolve(new List<string> { "platform-tools" }, out text); }
                catch (Exception ex) { Log.Warn("License: " + ex.Message); }
                Post(delegate { done(text); });
            });
        }

        public void LoadSize(int api, bool playStore, Action<long> done)
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                long size = 0;
                try
                {
                    string text;
                    size = Sdk.Total(Sdk.Resolve(Sdk.Missing(api, playStore), out text));
                }
                catch (Exception ex) { Log.Warn("Download size: " + ex.Message); }
                Post(delegate { done(size); });
            });
        }

        public void CreatePhone(SetupJob job)
        {
            if (Job != null || StorageProgress >= 0) return;
            Job = job;
            job.Changed = Notify;
            VirtualPhone row = new VirtualPhone();
            row.Id = "new:" + Guid.NewGuid().ToString("N");
            row.Name = job.Name;
            row.Api = job.Api;
            row.PlayStore = job.PlayStore;
            job.Row = row;
            Dm.AddPending(row);
            RunJob(job);
        }

        public void RetryJob()
        {
            SetupJob job = Job;
            if (job == null || job.Phase != JobPhase.Failed) return;
            job.SetPhase(JobPhase.Prepare);
            RunJob(job);
        }

        public void CancelJob()
        {
            SetupJob job = Job;
            if (job == null) return;
            bool failed = job.Phase == JobPhase.Failed;
            job.Cancel();
            Job = null;
            Dm.RemovePending(job.Row);
            if (failed) ThreadPool.QueueUserWorkItem(delegate { lock (setupGate) if (Job == null) Sdk.Forget(); });
        }

        private readonly object setupGate = new object();

        private void RunJob(SetupJob job)
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                lock (setupGate)
                {
                    try
                    {
                        job.Check();
                        List<string> missing = Sdk.Missing(job.Api, job.PlayStore);
                        if (missing.Count > 0)
                        {
                            string text;
                            List<RemotePackage> pk = Sdk.Resolve(missing, out text);
                            job.Check();
                            if (!Sdk.LicenseAccepted) Sdk.AcceptLicense(text);
                            long need = Sdk.SpaceNeeded(Sdk.Total(pk)), free = Sdk.FreeSpace();
                            if (free < need) throw new SetupException("errSpace", "Needs " + need + " bytes, " + free + " free", Format.Size(need), Format.Size(free));
                            Sdk.Install(pk, job);
                        }
                        job.Check();
                        job.SetPhase(JobPhase.Create);
                        string id = DeviceManager.Create(job.Name, job.Api, job.PlayStore, job.RamMb, job.Cores, job.StorageGb);
                        Dm.RemovePending(job.Row);
                        Job = null;
                        Dm.Refresh();
                        VirtualPhone created = Dm.Find(id);
                        if (created != null && !exiting) Dm.StartAsync(created);
                    }
                    catch (Exception ex)
                    {
                        if (job.Cancelled)
                        {
                            Log.Info("Setup cancelled");
                            if (!exiting) Sdk.Forget();
                        }
                        else
                        {
                            Log.Error("Setup: " + ex);
                            job.Row.Error = SetupJob.Explain(ex);
                            job.Fail(ex);
                        }
                    }
                }
                Notify();
            });
        }

        public string StorageError(string target)
        {
            string full = Path.GetFullPath(target);
            if ((full + "\\").StartsWith(Sdk.Root + "\\", StringComparison.OrdinalIgnoreCase) || (full + "\\").StartsWith(Sdk.AvdHome + "\\", StringComparison.OrdinalIgnoreCase)) return L.T("wInside");
            if (Directory.Exists(Path.Combine(full, "avd")) || Directory.Exists(Path.Combine(full, "sdk"))) return L.T("wTaken");
            try
            {
                Directory.CreateDirectory(full);
                string probe = Path.Combine(full, ".write");
                File.WriteAllText(probe, "");
                File.Delete(probe);
            }
            catch (Exception ex) { Log.Warn("Storage folder: " + ex.Message); return L.T("storageDenied"); }
            if (!SameDrive(full))
            {
                long need = FolderSize(Sdk.Root) + FolderSize(Sdk.AvdHome) + (1L << 30), free = long.MaxValue;
                try { free = new DriveInfo(Path.GetPathRoot(full)).AvailableFreeSpace; } catch { }
                if (free < need) return L.F("errSpace", Format.Size(need), Format.Size(free));
            }
            return null;
        }

        private static bool SameDrive(string target) { return string.Equals(Path.GetPathRoot(target), Path.GetPathRoot(Path.GetFullPath(Sdk.Home)), StringComparison.OrdinalIgnoreCase); }

        public static long FolderSize(string dir)
        {
            long n = 0;
            if (Directory.Exists(dir)) foreach (string f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories)) try { n += new FileInfo(f).Length; } catch { }
            return n;
        }

        public void MoveStorage(string target, Action<string> done)
        {
            if (Job != null || StorageProgress >= 0) return;
            StorageProgress = 0;
            Notify();
            Thread t = new Thread(delegate()
            {
                string error = null;
                try
                {
                    Dm.Pause(true);
                    Storage.Move(Sdk.Home, Path.GetFullPath(target), SameDrive(Path.GetFullPath(target)), delegate(double f) { StorageProgress = f; Notify(); }, delegate { return exiting; },
                        delegate
                        {
                            Cfg.StorageFolder = Path.GetFullPath(target);
                            Sdk.Storage = Cfg.StorageFolder;
                            Cfg.Save();
                            Install.FixPaths(Sdk.AvdHome);
                        });
                }
                catch (Exception ex)
                {
                    Log.Error("Move phones: " + ex);
                    error = L.T("storageFailed");
                }
                StorageProgress = -1;
                Dm.Pause(false);
                Dm.Refresh();
                Notify();
                Post(delegate { done(error); });
            });
            t.IsBackground = true;
            t.Start();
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
            if (Job != null) Job.Cancel();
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
