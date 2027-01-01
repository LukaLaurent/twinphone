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
    internal sealed partial class MainForm : Form
    {
        private const int W = 600, H = 660, HeaderH = 64, PageCreate = 3, PagePhone = 4;
        private readonly TrayApp app;
        private float sc;
        private int tab;
        private Pane header, content;
        private Bitmap logo;
        private Label statusTitle, statusHint, jobTitle, jobDetail, storageHint;
        private Glyph glyph;
        private ProgressLine jobBar;
        private string signature = "";
        private readonly Dictionary<string, Label> rowDetails = new Dictionary<string, Label>();

        public MainForm(TrayApp app, int tab)
        {
            this.app = app;
            this.tab = tab;
            MonitorInfo m = Monitors.AtCursor();
            sc = Forced > 0 ? Forced : Monitors.Scale(m, H);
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

        public static float Forced;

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
                RECT r = (RECT)Marshal.PtrToStructure(m.LParam, typeof(RECT));
                MonitorInfo at = Monitors.AtCursor();
                float want = (m.WParam.ToInt32() & 0xFFFF) / 96f;
                sc = at == null ? want : Math.Max(0.75f, Math.Min(want, (at.Work.Height - 8) / (float)H));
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
                if (tab >= PageCreate) GoHome(); else Close();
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

        private void GoHome()
        {
            editing = null;
            SelectTab(0);
        }

        private void Build()
        {
            if (IsDisposed) return;
            SuspendLayout();
            Control[] old = new Control[Controls.Count];
            Controls.CopyTo(old, 0);
            Controls.Clear();
            foreach (Control c in old) c.Dispose();
            statusTitle = statusHint = jobTitle = jobDetail = storageHint = createHint = null;
            glyph = null;
            jobBar = null;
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
                TabPill t = new TabPill(sc, names[i], i == tab || (i == 0 && tab >= PageCreate));
                t.Location = new Point(x, (header.Height - t.Height) / 2);
                t.Click += delegate { editing = null; SelectTab(index); };
                header.Controls.Add(t);
                x = t.Right + D(2);
            }
            CloseButton close = new CloseButton(sc);
            close.Location = new Point(header.Width - D(15) - close.Width, (header.Height - close.Height) / 2);
            close.Click += delegate { Close(); };
            header.Controls.Add(close);
            MinimizeButton min = new MinimizeButton(sc);
            min.Location = new Point(close.Left - D(2) - min.Width, close.Top);
            min.Click += delegate { WindowState = FormWindowState.Minimized; };
            header.Controls.Add(min);

            content = new Pane();
            content.Bounds = new Rectangle(0, header.Bottom, ClientSize.Width, ClientSize.Height - header.Bottom);
            content.BackColor = p.Bg;
            content.MouseDown += Drag;

            signature = Signature();
            if (tab == 0) { if (ShowSteps) BuildSteps(); else BuildHome(); }
            else if (tab == 1) BuildSettings();
            else if (tab == 2) BuildAbout();
            else if (tab == PagePhone) BuildPhoneApp();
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
            SetupJob job = app.Job;
            if (job != null)
            {
                if (jobBar != null) jobBar.Value = job.Progress;
                if (jobTitle != null) jobTitle.Text = job.Title;
                if (jobDetail != null) jobDetail.Text = job.Detail;
            }
            if (storageHint != null && app.StorageProgress >= 0) storageHint.Text = L.F("storageMoving", Format.Percent(app.StorageProgress));
            Label step;
            VirtualPhone ready = rowDetails.TryGetValue("step", out step) ? FirstPhone() : null;
            if (ready != null) step.Text = ready.Name + ", " + DetailText(ready);
            foreach (VirtualPhone v in app.Dm.Snapshot())
            {
                Label l;
                if (rowDetails.TryGetValue(v.Id, out l)) l.Text = DetailText(v);
            }
        }

        public void RefreshState()
        {
            if (IsDisposed) return;
            if (tab < 2 && Signature() != signature) { Build(); return; }
            UpdateTexts();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing && logo != null) logo.Dispose();
            base.Dispose(disposing);
        }
    }
}
