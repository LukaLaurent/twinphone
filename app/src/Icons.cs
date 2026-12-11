using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;

namespace Twinphone
{
    internal enum Mark { Off, Ready, Live }

    internal static class Icons
    {
        public static readonly Color Teal = Color.FromArgb(255, 0x52, 0x7C, 0x82);

        public static GraphicsPath Rounded(RectangleF r, float radius)
        {
            GraphicsPath p = new GraphicsPath();
            float d = Math.Min(radius * 2, Math.Min(r.Width, r.Height));
            if (d <= 0.5f) { p.AddRectangle(r); return p; }
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }

        public static void Smooth(Graphics g)
        {
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.PixelOffsetMode = PixelOffsetMode.HighQuality;
        }

        public static Bitmap App(int size, Mark mark)
        {
            Bitmap b = new Bitmap(size, size, PixelFormat.Format32bppArgb);
            using (Graphics g = Graphics.FromImage(b))
            {
                Smooth(g);
                g.Clear(Color.Transparent);
                float s = size;
                using (GraphicsPath bg = Rounded(new RectangleF(0, 0, s, s), s * 0.22f))
                using (SolidBrush br = new SolidBrush(Theme.Charcoal))
                    g.FillPath(br, bg);

                Color back = mark == Mark.Off ? Theme.Grey : Teal;
                Color front = mark == Mark.Off ? Theme.Grey : Theme.Orange;
                float stroke = Math.Max(1.2f, s * 0.065f);
                RectangleF br1 = new RectangleF(s * 0.19f + stroke / 2f, s * 0.15f + stroke / 2f, s * 0.36f - stroke, s * 0.58f - stroke);
                using (GraphicsPath p = Rounded(br1, s * 0.07f))
                using (Pen pen = new Pen(back, stroke))
                    g.DrawPath(pen, p);

                RectangleF f = new RectangleF(s * 0.42f, s * 0.27f, s * 0.38f, s * 0.58f);
                using (GraphicsPath p = Rounded(RectangleF.Inflate(f, s * 0.05f, s * 0.05f), s * 0.12f))
                using (SolidBrush brc = new SolidBrush(Theme.Charcoal))
                    g.FillPath(brc, p);
                using (GraphicsPath p = Rounded(f, s * 0.08f))
                using (SolidBrush brf = new SolidBrush(front))
                    g.FillPath(brf, p);
                if (s >= 20)
                {
                    RectangleF slot = new RectangleF(f.X + f.Width * 0.32f, f.Y + f.Height * 0.09f, f.Width * 0.36f, Math.Max(1f, s * 0.04f));
                    using (GraphicsPath p = Rounded(slot, slot.Height / 2f))
                    using (SolidBrush brs = new SolidBrush(Theme.Charcoal))
                        g.FillPath(brs, p);
                }
                if (mark == Mark.Live)
                {
                    float d = s * 0.3f;
                    RectangleF dot = new RectangleF(s - d - s * 0.04f, s - d - s * 0.04f, d, d);
                    using (SolidBrush brc = new SolidBrush(Theme.Charcoal)) g.FillEllipse(brc, RectangleF.Inflate(dot, s * 0.04f, s * 0.04f));
                    using (SolidBrush brd = new SolidBrush(Theme.OffWhite)) g.FillEllipse(brd, dot);
                    using (SolidBrush brt = new SolidBrush(Teal)) g.FillEllipse(brt, RectangleF.Inflate(dot, -d * 0.25f, -d * 0.25f));
                }
            }
            return b;
        }

        public static Icon MakeIcon(int size, Mark mark)
        {
            using (Bitmap bmp = App(size, mark))
            {
                IntPtr h = bmp.GetHicon();
                try
                {
                    using (Icon tmp = Icon.FromHandle(h)) return (Icon)tmp.Clone();
                }
                finally { Native.DestroyIcon(h); }
            }
        }

        public static void DrawPhone(Graphics g, RectangleF r, Color c, Color hole, float stroke)
        {
            RectangleF body = RectangleF.Inflate(r, -stroke / 2f, -stroke / 2f);
            using (GraphicsPath p = Rounded(body, r.Width * 0.22f))
            using (Pen pen = new Pen(c, stroke))
                g.DrawPath(pen, p);
            float w = r.Width * 0.34f, h = Math.Max(1f, stroke * 0.9f);
            RectangleF slot = new RectangleF(r.X + (r.Width - w) / 2f, r.Y + stroke * 1.9f, w, h);
            using (GraphicsPath p = Rounded(slot, h / 2f))
            using (SolidBrush br = new SolidBrush(c))
                g.FillPath(br, p);
        }

        public static void DrawClose(Graphics g, RectangleF r, Color c, float width)
        {
            float d = r.Width * 0.22f;
            float cx = r.X + r.Width / 2f, cy = r.Y + r.Height / 2f;
            using (Pen pen = new Pen(c, width))
            {
                pen.StartCap = LineCap.Round;
                pen.EndCap = LineCap.Round;
                g.DrawLine(pen, cx - d, cy - d, cx + d, cy + d);
                g.DrawLine(pen, cx + d, cy - d, cx - d, cy + d);
            }
        }
    }
}
