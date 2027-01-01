using System;
using System.Drawing;
using System.Windows.Forms;

namespace Twinphone
{
    internal static class Dialogs
    {
        public static bool Confirm(IWin32Window owner, string title, string text, string action, bool danger)
        {
            using (Form f = Build(owner, title, text, action, L.T("cancel"), danger))
            {
                if (owner == null) { f.StartPosition = FormStartPosition.CenterScreen; f.ShowInTaskbar = true; }
                return f.ShowDialog(owner) == DialogResult.OK;
            }
        }

        public static void Info(IWin32Window owner, string title, string text)
        {
            using (Form f = Build(owner, title, text, "OK", null, false))
            {
                if (owner == null) { f.StartPosition = FormStartPosition.CenterScreen; f.ShowInTaskbar = true; }
                f.ShowDialog(owner);
            }
        }

        public static Form Build(IWin32Window owner, string title, string text, string action, string cancel, bool danger)
        {
            MonitorInfo m = Monitors.AtCursor();
            float sc = m == null ? 1f : m.Dpi / 96f;
            Func<float, int> D = delegate(float v) { return (int)Math.Round(v * sc); };
            Palette p = Theme.P;
            Form f = new DialogShell();
            f.Text = "Twinphone";
            f.BackColor = p.Bg;
            f.Icon = Icons.MakeIcon(Math.Max(32, D(32)), Mark.Ready);
            int w = D(440), pad = D(26);
            Label t = Ui.Text(title, Fonts.Head(19f * sc), p.Text, p.Bg);
            t.Location = new Point(pad, D(24));
            t.MaximumSize = new Size(w - 2 * pad, 0);
            f.Controls.Add(t);
            Label b = Ui.Text(text, Fonts.Body(14f * sc), p.Muted, p.Bg);
            b.Location = new Point(pad, t.Top + t.PreferredHeight + D(10));
            b.MaximumSize = new Size(w - 2 * pad, 0);
            f.Controls.Add(b);
            int y = b.Top + b.PreferredHeight + D(26);
            PillButton ok = new PillButton(sc, action, true, delegate { f.DialogResult = DialogResult.OK; f.Close(); });
            if (danger) ok.Danger = true;
            ok.Location = new Point(w - pad - ok.Width, y);
            f.Controls.Add(ok);
            if (cancel != null)
            {
                PillButton no = new PillButton(sc, cancel, false, delegate { f.DialogResult = DialogResult.Cancel; f.Close(); });
                no.Location = new Point(ok.Left - D(10) - no.Width, y);
                f.Controls.Add(no);
            }
            f.ClientSize = new Size(w, ok.Bottom + D(24));
            f.StartPosition = owner == null ? FormStartPosition.CenterScreen : FormStartPosition.CenterParent;
            f.ActiveControl = ok;
            return f;
        }
    }

    internal sealed class TextDialog : DialogShell
    {
        public readonly RichTextBox Box;

        public TextDialog(string title, string hint, string text, int height, string action, Action<TextDialog> run)
        {
            MonitorInfo m = Monitors.AtCursor();
            float sc = Monitors.Scale(m, height + 260);
            Func<float, int> D = delegate(float v) { return (int)Math.Round(v * sc); };
            Palette p = Theme.P;
            Text = "Twinphone";
            BackColor = p.Bg;
            Icon = Icons.MakeIcon(Math.Max(32, D(32)), Mark.Ready);
            int w = D(540), pad = D(26);
            Label t = Ui.Text(title, Fonts.Head(19f * sc), p.Text, p.Bg);
            t.Location = new Point(pad, D(24));
            Controls.Add(t);
            Label h = Ui.Text(hint, Fonts.Body(13.5f * sc), p.Muted, p.Bg);
            h.MaximumSize = new Size(w - 2 * pad, 0);
            h.Location = new Point(pad, t.Top + t.PreferredHeight + D(8));
            Controls.Add(h);
            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, h.Top + h.PreferredHeight + D(16), w - 2 * pad, D(height));
            Box = new RichTextBox();
            Box.BorderStyle = BorderStyle.None;
            Box.ReadOnly = true;
            Box.DetectUrls = false;
            Box.BackColor = p.Surface;
            Box.ForeColor = p.Text;
            Box.Font = Fonts.Body(13f * sc);
            Box.Text = text;
            Box.Bounds = new Rectangle(D(16), D(14), card.Width - D(26), card.Height - D(28));
            Box.HandleCreated += delegate { if (p.Dark) Frame.DarkScroll(Box.Handle); };
            card.Controls.Add(Box);
            Controls.Add(card);
            PillButton close = new PillButton(sc, L.T("close"), action == null, delegate { Close(); });
            int right = w - pad;
            if (action != null)
            {
                PillButton go = new PillButton(sc, action, true, delegate { run(this); });
                go.Location = new Point(right - go.Width, card.Bottom + D(20));
                Controls.Add(go);
                right = go.Left - D(10);
                ActiveControl = go;
            }
            close.Location = new Point(right - close.Width, card.Bottom + D(20));
            Controls.Add(close);
            if (action == null) ActiveControl = close;
            ClientSize = new Size(w, close.Bottom + D(24));
            StartPosition = FormStartPosition.CenterParent;
        }
    }

    internal class DialogShell : Form
    {
        public DialogShell()
        {
            FormBorderStyle = FormBorderStyle.None;
            AutoScaleMode = AutoScaleMode.None;
            ShowInTaskbar = false;
            KeyPreview = true;
            DoubleBuffered = true;
        }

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
            Frame.Apply(Handle);
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            if (keyData == Keys.Escape) { DialogResult = DialogResult.Cancel; Close(); return true; }
            return base.ProcessCmdKey(ref msg, keyData);
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            if (e.Button != MouseButtons.Left) return;
            Native.ReleaseCapture();
            Native.SendMessage(Handle, Native.WM_NCLBUTTONDOWN, new IntPtr(Native.HTCAPTION), IntPtr.Zero);
        }
    }

    internal static class Frame
    {
        [System.Runtime.InteropServices.DllImport("uxtheme.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
        private static extern int SetWindowTheme(IntPtr hwnd, string app, string id);

        public static void DarkScroll(IntPtr hwnd) { try { SetWindowTheme(hwnd, "DarkMode_Explorer", null); } catch { } }

        public static void Apply(IntPtr hwnd)
        {
            try
            {
                int round = 2;
                Native.DwmSetWindowAttribute(hwnd, 33, ref round, 4);
                Color c = Theme.P.Border;
                int colorRef = c.R | (c.G << 8) | (c.B << 16);
                Native.DwmSetWindowAttribute(hwnd, 34, ref colorRef, 4);
            }
            catch { }
        }
    }
}
