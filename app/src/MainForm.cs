using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

namespace Twinphone
{
    internal sealed class MainForm : Form
    {
        private const int W = 600, H = 660, HeaderH = 64, PageCreate = 3;
        private readonly TrayApp app;
        private float sc;
        private int tab;
        private Pane header, content;
        private Bitmap logo;
        private Label statusTitle, statusHint, setupError;
        private Glyph glyph;
        private ProgressLine setupBar;
        private string signature = "";
        private readonly Dictionary<string, Label> rowDetails = new Dictionary<string, Label>();
        private Label createHint;
        private TextField createName;
        private Segmented createVersion, createPower, createStorage;
        private Toggle createPlay;
        private PillButton createButton;

        public MainForm(TrayApp app, int tab)
        {
            this.app = app;
            this.tab = tab;
            MonitorInfo m = Monitors.AtCursor();
            sc = m == null ? 1f : m.Dpi / 96f;
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.Manual;
            AutoScaleMode = AutoScaleMode.None;
            DoubleBuffered = true;
            KeyPreview = true;
            ShowInTaskbar = true;
            Text = "Twinphone";
            Icon = Icons.MakeIcon(Math.Max(32, D(32)), Mark.Ready);
            Size = new Size(D(W), D(H));
            if (m != null) Location = new Point(m.Work.Left + (m.Work.Width - Width) / 2, m.Work.Top + (m.Work.Height - Height) / 2);
            Build();
        }

        private int D(float v) { return (int)Math.Round(v * sc); }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                cp.ClassStyle |= 0x20000;
                cp.Style |= 0x20000 | 0x80000;
                return cp;
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            ApplyFrame();
        }

        private void ApplyFrame()
        {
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

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == Native.WM_DPICHANGED)
            {
                sc = (m.WParam.ToInt32() & 0xFFFF) / 96f;
                RECT r = (RECT)Marshal.PtrToStructure(m.LParam, typeof(RECT));
                Bounds = new Rectangle(r.Left, r.Top, D(W), D(H));
                Build();
                m.Result = IntPtr.Zero;
                return;
            }
            base.WndProc(ref m);
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            if (keyData == Keys.Escape)
            {
                if (tab == PageCreate) SelectTab(0); else Close();
                return true;
            }
            return base.ProcessCmdKey(ref msg, keyData);
        }

        public void Rebuild()
        {
            if (IsDisposed) return;
            if (IsHandleCreated) BeginInvoke((Action)Build); else Build();
        }

        private void SelectTab(int i)
        {
            if (i == tab) return;
            tab = i;
            Rebuild();
        }

        private void Build()
        {
            if (IsDisposed) return;
            SuspendLayout();
            Control[] old = new Control[Controls.Count];
            Controls.CopyTo(old, 0);
            Controls.Clear();
            foreach (Control c in old) c.Dispose();
            statusTitle = statusHint = setupError = createHint = null;
            glyph = null;
            setupBar = null;
            createName = null;
            rowDetails.Clear();

            Palette p = Theme.P;
            BackColor = p.Bg;
            if (logo != null) logo.Dispose();
            logo = Icons.App(D(30), Mark.Ready);

            header = new Pane();
            header.Bounds = new Rectangle(0, 0, ClientSize.Width, D(HeaderH));
            header.BackColor = p.Bg;
            header.Paint += PaintHeader;
            header.MouseDown += Drag;

            Font hf = Fonts.Head(18f * sc);
            int x = D(60) + TextRenderer.MeasureText("Twinphone", hf, Size.Empty, TextFormatFlags.NoPadding).Width + D(12);
            string[] names = { L.T("tabHome"), L.T("tabSettings"), L.T("tabAbout") };
            for (int i = 0; i < names.Length; i++)
            {
                int index = i;
                TabPill t = new TabPill(sc, names[i], i == tab || (i == 0 && tab == PageCreate));
                t.Location = new Point(x, (header.Height - t.Height) / 2);
                t.Click += delegate { SelectTab(index); };
                header.Controls.Add(t);
                x = t.Right + D(2);
            }
            CloseButton close = new CloseButton(sc);
            close.Location = new Point(header.Width - D(15) - close.Width, (header.Height - close.Height) / 2);
            close.Click += delegate { Close(); };
            header.Controls.Add(close);

            content = new Pane();
            content.Bounds = new Rectangle(0, header.Bottom, ClientSize.Width, ClientSize.Height - header.Bottom);
            content.BackColor = p.Bg;
            content.MouseDown += Drag;

            if (tab == 0) BuildHome();
            else if (tab == 1) BuildSettings();
            else if (tab == 2) BuildAbout();
            else BuildCreate();

            Controls.Add(content);
            Controls.Add(header);
            ResumeLayout();
            if (IsHandleCreated) ApplyFrame();
            UpdateTexts();
            ActiveControl = null;
        }

        private void PaintHeader(object sender, PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            Palette p = Theme.P;
            Icons.Smooth(g);
            g.DrawImage(logo, D(20), (header.Height - logo.Height) / 2);
            TextRenderer.DrawText(g, "Twinphone", Fonts.Head(18f * sc), new Rectangle(D(60), 0, D(200), header.Height), p.Text,
                TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine);
            using (Pen pen = new Pen(p.Border, Math.Max(1f, (float)Math.Floor(sc))))
                g.DrawLine(pen, 0, header.Height - 1, header.Width, header.Height - 1);
        }

        private void Drag(object sender, MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left) return;
            Native.ReleaseCapture();
            Native.SendMessage(Handle, Native.WM_NCLBUTTONDOWN, new IntPtr(Native.HTCAPTION), IntPtr.Zero);
        }

        private void AddRow(Control card, int top, int height, string title, string hint, Control control)
        {
            Palette p = Theme.P;
            control.Location = new Point(card.Width - D(20) - control.Width, top + (height - control.Height) / 2);
            Label t = Ui.Text(title, Fonts.Strong(14.5f * sc), p.Text, p.Surface);
            card.Controls.Add(t);
            card.Controls.Add(control);
            if (hint == null)
            {
                t.Location = new Point(D(20), top + (height - t.PreferredHeight) / 2);
                return;
            }
            Label h = Ui.Text(hint, Fonts.Body(13f * sc), p.Muted, p.Surface);
            h.MaximumSize = new Size(control.Left - D(36), 0);
            int block = t.PreferredHeight + D(3) + h.PreferredHeight;
            t.Location = new Point(D(20), top + (height - block) / 2);
            h.Location = new Point(D(20), t.Top + t.PreferredHeight + D(3));
            card.Controls.Add(h);
        }

        private string Signature()
        {
            StringBuilder sb = new StringBuilder();
            sb.Append(Sdk.ToolsReady).Append(app.Dm.Checked).Append(app.SetupBusy).Append(app.SetupError).Append(app.FirewallReady).Append(app.Br.PairCode).Append(L.Lang);
            foreach (VirtualPhone v in app.Dm.Snapshot())
                sb.Append('|').Append(v.Id).Append(v.Name).Append(v.State).Append(v.InUse).Append(v.Task == null).Append(v.Error);
            foreach (Session s in app.Br.Sessions()) sb.Append('#').Append(s.Sid);
            return sb.ToString();
        }

        private void BuildHome()
        {
            Palette p = Theme.P;
            signature = Signature();
            int pad = D(24), cw = content.Width - 2 * pad;

            Card status = new Card(sc);
            status.Bounds = new Rectangle(pad, pad, cw, D(104));
            glyph = new Glyph(sc, 56, app.CurrentMark);
            glyph.Location = new Point(D(22), (status.Height - glyph.Height) / 2);
            statusTitle = Ui.Text("", Fonts.Head(18.5f * sc), p.Text, p.Surface);
            statusTitle.Location = new Point(D(96), D(24));
            statusTitle.MaximumSize = new Size(cw - D(116), 0);
            statusHint = Ui.Text("", Fonts.Body(13.5f * sc), p.Muted, p.Surface);
            statusHint.Location = new Point(D(96), D(56));
            statusHint.MaximumSize = new Size(cw - D(116), 0);
            status.Controls.Add(glyph);
            status.Controls.Add(statusTitle);
            status.Controls.Add(statusHint);
            content.Controls.Add(status);

            Card pair = new Card(sc);
            pair.Bounds = new Rectangle(pad, status.Bottom + D(14), cw, D(app.FirewallReady ? 96 : 108));
            Label pl = Ui.Text(L.T("pairCode"), Fonts.Body(13f * sc), p.Muted, p.Surface);
            pl.Location = new Point(D(20), D(14));
            pair.Controls.Add(pl);
            string code = app.Br.PairCode;
            Label pc = Ui.Text(code.Substring(0, 3) + " " + code.Substring(3), Fonts.Head(24f * sc), p.Text, p.Surface);
            pc.Location = new Point(D(18), D(32));
            pair.Controls.Add(pc);
            List<string> ips = Bridge.Addresses();
            Label ip = Ui.Text(ips.Count > 0 ? L.F("thisPc", string.Join(", ", ips.ToArray())) : L.T("noNetwork"), Fonts.Body(13f * sc), p.Muted, p.Surface);
            ip.Location = new Point(D(20), D(68));
            pair.Controls.Add(ip);
            PillButton newCode = new PillButton(sc, L.T("newCode"), false, delegate { app.Br.NewCode(); }, 34);
            newCode.Location = new Point(pair.Width - D(20) - newCode.Width, D(16));
            pair.Controls.Add(newCode);
            if (!app.FirewallReady)
            {
                PillButton fw = new PillButton(sc, L.T("firewall"), true, delegate { app.AllowFirewall(); }, 34);
                fw.Location = new Point(pair.Width - D(20) - fw.Width, newCode.Bottom + D(8));
                pair.Controls.Add(fw);
            }
            ip.MaximumSize = new Size(pair.Width - D(40) - newCode.Width - D(160), 0);
            content.Controls.Add(pair);

            int top = pair.Bottom + D(20);
            if (!Sdk.ToolsReady) { BuildSetup(top); return; }

            Label head = Ui.Text(L.T("phones"), Fonts.Head(16f * sc), p.Text, p.Bg);
            PillButton add = new PillButton(sc, L.T("new"), true, delegate { SelectTab(PageCreate); }, 34);
            add.Location = new Point(pad + cw - add.Width, top);
            head.Location = new Point(pad + D(2), top + (add.Height - head.PreferredHeight) / 2);
            content.Controls.Add(head);
            content.Controls.Add(add);

            Card list = new Card(sc);
            list.Bounds = new Rectangle(pad, add.Bottom + D(12), cw, content.Height - add.Bottom - D(12) - pad);
            content.Controls.Add(list);
            List<VirtualPhone> phones = app.Dm.Snapshot();
            if (phones.Count == 0)
            {
                Label e = Ui.Centered(L.T("empty"), Fonts.Body(14f * sc), p.Muted, p.Surface, list.Width - D(8), 0);
                e.Left = D(4);
                e.Top = (list.Height - e.Height) / 2;
                list.Controls.Add(e);
                return;
            }
            Pane host = new Pane();
            host.BackColor = p.Surface;
            host.Bounds = new Rectangle(D(5), D(5), list.Width - D(10), list.Height - D(10));
            host.AutoScroll = true;
            list.Controls.Add(host);
            int rowH = D(68), y = 0;
            int inner = phones.Count * rowH > host.Height ? host.Width - SystemInformation.VerticalScrollBarWidth : host.Width;
            for (int i = 0; i < phones.Count; i++)
            {
                AddPhoneRow(host, phones[i], y, inner, rowH, i > 0);
                y += rowH;
            }
        }

        private void AddPhoneRow(Pane host, VirtualPhone v, int y, int width, int h, bool divider)
        {
            Palette p = Theme.P;
            Pane row = new Pane();
            row.BackColor = p.Surface;
            row.Bounds = new Rectangle(0, y, width, h);
            if (divider)
                row.Paint += delegate(object s, PaintEventArgs e)
                {
                    using (Pen pen = new Pen(p.Border, Math.Max(1f, (float)Math.Floor(sc))))
                        e.Graphics.DrawLine(pen, D(18), 0, row.Width - D(18), 0);
                };
            host.Controls.Add(row);

            Mark mk = v.InUse ? Mark.Live : v.State == DevState.On ? Mark.Ready : Mark.Off;
            Glyph g = new Glyph(sc, 40, mk);
            g.Location = new Point(D(16), (h - g.Height) / 2);
            row.Controls.Add(g);

            int right = width - D(14);
            if (v.Task == null && !v.External)
            {
                MoreButton more = new MoreButton(sc);
                more.Location = new Point(right - more.Width, (h - more.Height) / 2);
                more.Click += delegate { ShowRowMenu(v, more); };
                row.Controls.Add(more);
                right = more.Left - D(6);
                bool on = v.State == DevState.On || v.State == DevState.Starting;
                PillButton act = new PillButton(sc, on ? L.T("stop") : L.T("start"), !on, delegate
                {
                    if (v.State == DevState.Off) app.Dm.StartAsync(v);
                    else if (v.State == DevState.On || v.State == DevState.Starting) app.Dm.StopAsync(v);
                }, 34);
                act.Enabled = app.Dm.Checked && (v.State == DevState.Off || v.State == DevState.On);
                act.Location = new Point(right - act.Width, (h - act.Height) / 2);
                row.Controls.Add(act);
                right = act.Left - D(10);
            }

            Label name = Ui.Text(v.Name, Fonts.Strong(14.5f * sc), p.Text, p.Surface);
            name.AutoEllipsis = true;
            name.AutoSize = false;
            int tx = g.Right + D(14);
            name.Size = new Size(Math.Max(D(40), right - tx), name.PreferredHeight);
            Label detail = Ui.Text(DetailText(v), Fonts.Body(13f * sc), v.Error != null && v.State == DevState.Off ? p.Danger : p.Muted, p.Surface);
            detail.AutoEllipsis = true;
            detail.AutoSize = false;
            detail.Size = new Size(Math.Max(D(40), right - tx), detail.PreferredHeight);
            int block = name.Height + D(2) + detail.Height;
            name.Location = new Point(tx, (h - block) / 2);
            detail.Location = new Point(tx, name.Bottom + D(2));
            row.Controls.Add(name);
            row.Controls.Add(detail);
            rowDetails[v.Id] = detail;
        }

        private string DetailText(VirtualPhone v)
        {
            if (v.Task != null) return v.Detail() + ", " + v.Task;
            if (v.InUse) return v.Detail() + ", " + L.T("stateInUse");
            if (v.External) return v.Detail();
            string st = v.State == DevState.On ? L.T("stateOn") : v.State == DevState.Starting ? L.T("stateStarting") : v.State == DevState.Stopping ? L.T("stateStopping") : L.T("stateOff");
            if (v.State == DevState.Off && v.Error != null) return v.Error;
            if (v.State == DevState.Off && !app.Dm.Checked) st = L.T("stateChecking");
            return v.Detail() + ", " + st;
        }

        private void ShowRowMenu(VirtualPhone v, Control anchor)
        {
            ContextMenuStrip m = new ContextMenuStrip();
            m.ShowImageMargin = false;
            m.Renderer = new MenuRenderer();
            m.BackColor = Theme.P.Surface;
            m.Font = Fonts.Body(14f * sc);
            m.Padding = new Padding(2, 4, 2, 4);
            m.Items.Add(new ToolStripMenuItem(L.T("openFolder"), null, delegate
            {
                try { Process.Start("explorer.exe", "\"" + Path.Combine(Sdk.AvdHome, v.Avd + ".avd") + "\""); } catch { }
            }));
            ToolStripMenuItem del = new ToolStripMenuItem(L.T("delete"), null, delegate
            {
                if (MessageBox.Show(this, L.F("confirmDelete", v.Name), "Twinphone", MessageBoxButtons.OKCancel, MessageBoxIcon.Warning) == DialogResult.OK)
                    app.Dm.Delete(v);
            });
            del.Enabled = v.State == DevState.Off;
            m.Items.Add(del);
            m.Closed += delegate { BeginInvoke((Action)delegate { m.Dispose(); }); };
            m.Show(anchor, new Point(anchor.Width - m.PreferredSize.Width, anchor.Height));
        }

        private void BuildSetup(int top)
        {
            Palette p = Theme.P;
            int pad = D(24), cw = content.Width - 2 * pad;
            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, top, cw, D(190));
            Label t = Ui.Text(L.T("setupTitle"), Fonts.Head(17f * sc), p.Text, p.Surface);
            t.Location = new Point(D(22), D(20));
            card.Controls.Add(t);
            Label h = Ui.Text(L.T("setupHint"), Fonts.Body(13.5f * sc), p.Muted, p.Surface);
            h.MaximumSize = new Size(cw - D(44), 0);
            h.Location = new Point(D(22), t.Bottom + D(6));
            card.Controls.Add(h);
            int y = h.Bottom + D(16);
            if (app.SetupBusy)
            {
                setupBar = new ProgressLine(sc, cw - D(44));
                setupBar.Location = new Point(D(22), y + D(14));
                setupBar.Value = app.SetupProgress;
                card.Controls.Add(setupBar);
            }
            else
            {
                PillButton install = new PillButton(sc, L.T("install"), true, delegate { app.InstallTools(); });
                install.Location = new Point(D(22), y);
                card.Controls.Add(install);
                PillButton lic = new PillButton(sc, L.T("readLicense"), false, delegate { app.ShowLicense(); });
                lic.Location = new Point(install.Right + D(10), y);
                card.Controls.Add(lic);
                y = install.Bottom;
                if (app.SetupError != null)
                {
                    setupError = Ui.Text(app.SetupError, Fonts.Body(13f * sc), p.Danger, p.Surface);
                    setupError.MaximumSize = new Size(cw - D(44), 0);
                    setupError.Location = new Point(D(22), y + D(10));
                    card.Controls.Add(setupError);
                    y = setupError.Bottom;
                }
            }
            card.Height = Math.Max(card.Height, y + D(24));
            content.Controls.Add(card);
        }

        private static readonly double[,] Sizes = { { 1.8, 1.8 }, { 1.7, 1.7 }, { 1.4, 1.5 } };

        private void BuildCreate()
        {
            Palette p = Theme.P;
            int pad = D(24), cw = content.Width - 2 * pad, row = D(62);
            Label title = Ui.Text(L.T("createTitle"), Fonts.Head(19f * sc), p.Text, p.Bg);
            title.Location = new Point(pad + D(2), pad - D(4));
            content.Controls.Add(title);

            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, title.Bottom + D(14), cw, row * 4 + D(74));
            int y = 0;
            int n = 1;
            foreach (VirtualPhone v in app.Dm.Snapshot()) if (v.Name.StartsWith("Twinphone")) n++;
            createName = new TextField(sc, n == 1 ? "Twinphone" : "Twinphone " + n, D(220));
            AddRow(card, y, row, L.T("name"), null, createName);
            y += row; card.Dividers.Add(y);
            string[] versions = new string[Sdk.Apis.Length];
            for (int i = 0; i < versions.Length; i++) versions[i] = Sdk.AndroidName(Sdk.Apis[i]);
            createVersion = new Segmented(sc, versions, 0);
            AddRow(card, y, row, L.T("version"), null, createVersion);
            y += row; card.Dividers.Add(y);
            createPlay = new Toggle(sc, true);
            AddRow(card, y, D(74), L.T("withPlay"), L.T("withPlayHint"), createPlay);
            y += D(74); card.Dividers.Add(y);
            createPower = new Segmented(sc, new[] { L.T("light"), L.T("balanced"), L.T("strong") }, 1);
            AddRow(card, y, row, L.T("power"), null, createPower);
            y += row; card.Dividers.Add(y);
            createStorage = new Segmented(sc, L.Lang == "fr" ? new[] { "8 Go", "16 Go", "32 Go" } : new[] { "8 GB", "16 GB", "32 GB" }, 1);
            AddRow(card, y, row, L.T("storage"), null, createStorage);
            content.Controls.Add(card);

            createButton = new PillButton(sc, L.T("create"), true, delegate { DoCreate(); });
            createButton.Location = new Point(pad + cw - createButton.Width, card.Bottom + D(18));
            PillButton cancel = new PillButton(sc, L.T("cancel"), false, delegate { SelectTab(0); });
            cancel.Location = new Point(createButton.Left - D(10) - cancel.Width, createButton.Top);
            content.Controls.Add(createButton);
            content.Controls.Add(cancel);
            createHint = Ui.Text("", Fonts.Body(13f * sc), p.Muted, p.Bg);
            createHint.MaximumSize = new Size(cancel.Left - pad - D(16), 0);
            createHint.Location = new Point(pad + D(2), createButton.Top + D(10));
            content.Controls.Add(createHint);
            EventHandler upd = delegate { UpdateCreateHint(); };
            createVersion.Changed += upd;
            createPlay.Changed += upd;
            createName.Changed += upd;
            UpdateCreateHint();
        }

        private void UpdateCreateHint()
        {
            if (createHint == null) return;
            int vi = createVersion.SelectedIndex;
            int api = Sdk.Apis[vi];
            bool ps = createPlay.Checked;
            if (Sdk.ImageReady(api, ps)) createHint.Text = L.T("noDownload");
            else
            {
                string size = Sizes[vi, ps ? 0 : 1].ToString("0.0", L.Lang == "fr" ? new System.Globalization.CultureInfo("fr-FR") : System.Globalization.CultureInfo.InvariantCulture) + (L.Lang == "fr" ? " Go" : " GB");
                createHint.Text = L.F("download", size);
            }
            createHint.Top = createButton.Top + (createButton.Height - createHint.PreferredHeight) / 2;
            createButton.Enabled = createName.Value.Trim().Length > 0;
        }

        private void DoCreate()
        {
            string name = createName.Value.Trim();
            if (name.Length == 0) return;
            int api = Sdk.Apis[createVersion.SelectedIndex];
            int cpus = Math.Max(2, Environment.ProcessorCount);
            int[] ram = { 2048, 3072, 4096 };
            int[] cores = { 2, Math.Min(4, cpus), Math.Min(6, cpus) };
            int[] storage = { 8, 16, 32 };
            int pi = createPower.SelectedIndex;
            app.CreatePhone(name, api, createPlay.Checked, ram[pi], cores[pi], storage[createStorage.SelectedIndex]);
            SelectTab(0);
        }

        private void BuildSettings()
        {
            int pad = D(24), cw = content.Width - 2 * pad, row = D(56);
            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, pad, cw, row * 8);
            for (int i = 1; i < 8; i++) card.Dividers.Add(row * i);

            Segmented lang = new Segmented(sc, new[] { "English", "Français" }, app.Cfg.Language == "fr" ? 1 : 0);
            lang.Changed += delegate { string v = lang.SelectedIndex == 1 ? "fr" : "en"; BeginInvoke((Action)delegate { app.SetLanguage(v); }); };
            AddRow(card, 0, row, L.T("language"), null, lang);

            string[] modes = { "light", "system", "dark" };
            Segmented theme = new Segmented(sc, new[] { L.T("themeLight"), L.T("themeSystem"), L.T("themeDark") }, Array.IndexOf(modes, app.Cfg.Theme));
            theme.Changed += delegate { string v = modes[theme.SelectedIndex]; BeginInvoke((Action)delegate { app.SetTheme(v); }); };
            AddRow(card, row, row, L.T("theme"), null, theme);

            Toggle startup = new Toggle(sc, app.Cfg.StartWithWindows);
            startup.Changed += delegate { app.SetStartup(startup.Checked); };
            AddRow(card, row * 2, row, L.T("startup"), null, startup);

            string[] flags = { "startLast", "stopOnQuit", "showWindow", "findOthers" };
            bool[] values = { app.Cfg.StartLast, app.Cfg.StopOnQuit, app.Cfg.ShowWindow, app.Cfg.FindOthers };
            for (int i = 0; i < flags.Length; i++)
            {
                string f = flags[i];
                Toggle t = new Toggle(sc, values[i]);
                t.Changed += delegate { app.SetFlag(f, t.Checked); };
                AddRow(card, row * (3 + i), row, L.T(f), null, t);
            }
            if (Install.IsInstalledCopy)
                AddRow(card, row * 7, row, L.T("uninstallTitle"), L.T("uninstallHint"), new PillButton(sc, L.T("uninstall"), false, delegate { Uninstall(); }, 34));
            else
                AddRow(card, row * 7, row, L.T("installTitle"), L.T("installHint"), new PillButton(sc, L.T("install"), true, delegate { InstallNow(); }, 34));
            content.Controls.Add(card);

            int x = pad;
            PillButton logs = new PillButton(sc, L.T("logs"), false, delegate { OpenLogs(); });
            logs.Location = new Point(x, card.Bottom + D(16));
            content.Controls.Add(logs);
            int count = Phones.All().Count;
            PillButton forget = new PillButton(sc, L.F("forget", count), false, delegate { Phones.Forget(null); Rebuild(); });
            forget.Enabled = count > 0;
            forget.Location = new Point(logs.Right + D(10), logs.Top);
            content.Controls.Add(forget);
            PillButton fw = new PillButton(sc, app.FirewallReady ? L.T("firewallOk") : L.T("firewall"), !app.FirewallReady, delegate { app.AllowFirewall(); });
            fw.Enabled = !app.FirewallReady;
            fw.Location = new Point(forget.Right + D(10), logs.Top);
            if (fw.Right > pad + cw) fw.Location = new Point(pad, logs.Bottom + D(10));
            content.Controls.Add(fw);
        }

        private void Uninstall()
        {
            if (!Dialogs.Confirm(this, L.T("uninstallTitle"), L.T("uninstallAsk"), L.T("uninstall"), true)) return;
            app.Cfg.StopOnQuit = true;
            Install.Uninstall();
            Dialogs.Info(this, L.T("uninstallTitle"), L.T("uninstallDone"));
            app.ExitApp();
        }

        private void InstallNow()
        {
            string installed;
            bool stopped;
            DialogResult r;
            using (WelcomeForm w = new WelcomeForm(app.Cfg, app.StopEverything))
            {
                w.StartPosition = FormStartPosition.CenterParent;
                r = w.ShowDialog(this);
                installed = w.InstalledScript;
                stopped = w.Prepared;
            }
            if (installed == null && !stopped)
            {
                if (r == DialogResult.OK) { app.SetStartup(app.Cfg.StartWithWindows); Rebuild(); }
                return;
            }
            Install.Launch(installed ?? Program.Script);
            app.ExitApp();
        }

        private void BuildAbout()
        {
            Palette p = Theme.P;
            int width = content.Width;
            ImageBox icon = new ImageBox(sc, Icons.App(D(88), Mark.Ready));
            icon.Location = new Point((width - icon.Width) / 2, D(48));
            content.Controls.Add(icon);
            Label name = Ui.Centered("Twinphone", Fonts.Head(24f * sc), p.Text, p.Bg, width, icon.Bottom + D(14));
            content.Controls.Add(name);
            Label version = Ui.Centered(L.F("versionLabel", Program.Version), Fonts.Body(13.5f * sc), p.Muted, p.Bg, width, name.Bottom + D(2));
            content.Controls.Add(version);
            int inner = width - D(120);
            Label about = Ui.Centered(L.T("about"), Fonts.Body(15f * sc), p.Text, p.Bg, inner, version.Bottom + D(18));
            about.Left = (width - inner) / 2;
            content.Controls.Add(about);
            Label by = Ui.Centered(L.T("createdBy"), Fonts.Body(13f * sc), p.Muted, p.Bg, width, 0);
            by.Top = content.Height - D(28) - by.Height;
            content.Controls.Add(by);
        }

        private static void OpenLogs()
        {
            try
            {
                Directory.CreateDirectory(Program.LogsDir);
                Process.Start("explorer.exe", "\"" + Program.LogsDir + "\"");
            }
            catch (Exception ex) { Log.Error("Could not open logs folder: " + ex.Message); }
        }

        private void UpdateTexts()
        {
            if (statusTitle != null)
            {
                statusTitle.Text = app.StatusTitle();
                statusHint.Text = app.StatusHint();
                glyph.Mark = app.CurrentMark;
                int block = statusTitle.PreferredHeight + D(4) + statusHint.PreferredHeight;
                int top = (statusTitle.Parent.Height - block) / 2;
                statusTitle.Top = top;
                statusHint.Top = top + statusTitle.PreferredHeight + D(4);
            }
            if (setupBar != null) setupBar.Value = app.SetupProgress;
            foreach (VirtualPhone v in app.Dm.Snapshot())
            {
                Label l;
                if (rowDetails.TryGetValue(v.Id, out l)) l.Text = DetailText(v);
            }
        }

        public void RefreshState()
        {
            if (IsDisposed) return;
            if (tab == 0 && Signature() != signature) { Build(); return; }
            UpdateTexts();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing && logo != null) logo.Dispose();
            base.Dispose(disposing);
        }
    }
}
