using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

namespace Twinphone
{
    internal sealed class TextField : Painted
    {
        private readonly TextBox box;
        public event EventHandler Changed;

        public TextField(float sc, string value, int width) : base(sc)
        {
            Cursor = Cursors.IBeam;
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Size = new Size(width, D(40));
            box = new TextBox();
            box.BorderStyle = BorderStyle.None;
            box.Font = Fonts.Body(14f * sc);
            box.Text = value;
            box.MaxLength = 40;
            box.BackColor = Theme.P.Surface2;
            box.ForeColor = Theme.P.Text;
            box.Bounds = new Rectangle(D(14), (Height - box.PreferredHeight) / 2, Width - D(28), box.PreferredHeight);
            box.TextChanged += delegate { EventHandler h = Changed; if (h != null) h(this, EventArgs.Empty); };
            box.GotFocus += delegate { Invalidate(); };
            box.LostFocus += delegate { Invalidate(); };
            Controls.Add(box);
        }

        public string Value { get { return box.Text; } }

        public void DigitsOnly(int max)
        {
            box.MaxLength = max;
            box.KeyPress += delegate(object s, KeyPressEventArgs e) { if (!char.IsDigit(e.KeyChar) && !char.IsControl(e.KeyChar)) e.Handled = true; };
        }

        public void OnEnter(Action action)
        {
            box.KeyDown += delegate(object s, KeyEventArgs e) { if (e.KeyCode == Keys.Enter) { e.SuppressKeyPress = true; action(); } };
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            box.Focus();
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            bool on = box.Focused;
            RectangleF r = new RectangleF(Sc, Sc, Width - 2 * Sc - 1, Height - 2 * Sc - 1);
            using (GraphicsPath path = Icons.Rounded(r, 10 * Sc))
            using (SolidBrush br = new SolidBrush(p.Surface2))
            using (Pen pen = new Pen(on ? p.Orange : p.Border, on ? 1.6f * Sc : Math.Max(1f, Sc)))
            {
                g.FillPath(br, path);
                g.DrawPath(pen, path);
            }
        }
    }

    internal sealed class MoreButton : Painted
    {
        public MoreButton(float sc) : base(sc)
        {
            Size = new Size(D(34), D(34));
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            RectangleF r = new RectangleF(0, 0, Width - 1, Height - 1);
            if (Hover)
                using (GraphicsPath path = Icons.Rounded(r, 9 * Sc))
                using (SolidBrush br = new SolidBrush(p.HoverFill))
                    g.FillPath(br, path);
            float d = 3.6f * Sc, cy = Height / 2f - d / 2f, cx = Width / 2f;
            using (SolidBrush br = new SolidBrush(Hover ? p.Text : p.Muted))
                for (int i = -1; i <= 1; i++) g.FillEllipse(br, cx + i * 6.5f * Sc - d / 2f, cy, d, d);
        }
    }

    internal sealed class Glyph : Painted
    {
        private Mark mark;

        public Glyph(float sc, int size, Mark mark) : base(sc)
        {
            this.mark = mark;
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Cursor = Cursors.Default;
            Size = new Size(D(size), D(size));
        }

        public Mark Mark
        {
            get { return mark; }
            set { if (mark != value) { mark = value; Invalidate(); } }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            Color circle = mark == Mark.Live ? p.Orange : mark == Mark.Ready ? p.OrangeSoft : p.HoverFill;
            Color fg = mark == Mark.Live ? p.OnOrange : mark == Mark.Ready ? p.Orange : p.Faint;
            using (SolidBrush br = new SolidBrush(circle)) g.FillEllipse(br, 0, 0, Width - 1, Height - 1);
            float h = Height * 0.5f, w = h * 0.56f;
            Icons.DrawPhone(g, new RectangleF((Width - w) / 2f, (Height - h) / 2f, w, h), fg, circle, Math.Max(1.4f, Height * 0.055f));
        }
    }

    internal sealed class ProgressLine : Painted
    {
        private double value;

        public ProgressLine(float sc, int width) : base(sc)
        {
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Cursor = Cursors.Default;
            Size = new Size(width, D(6));
        }

        public double Value
        {
            get { return value; }
            set { this.value = Math.Max(0, Math.Min(1, value)); Invalidate(); }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            RectangleF r = new RectangleF(0, 0, Width - 1, Height - 1);
            using (GraphicsPath path = Icons.Rounded(r, r.Height / 2f))
            using (SolidBrush br = new SolidBrush(p.Track))
                g.FillPath(br, path);
            if (value > 0)
            {
                RectangleF f = new RectangleF(0, 0, Math.Max(r.Height, (float)(r.Width * value)), r.Height);
                using (GraphicsPath path = Icons.Rounded(f, r.Height / 2f))
                using (SolidBrush br = new SolidBrush(p.Orange))
                    g.FillPath(br, path);
            }
        }
    }
}
