using System;
using System.Collections.Generic;
using System.Globalization;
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

        public static void DrawCheck(Graphics g, RectangleF r, Color c, float width)
        {
            using (Pen pen = new Pen(c, width))
            {
                pen.StartCap = LineCap.Round;
                pen.EndCap = LineCap.Round;
                pen.LineJoin = LineJoin.Round;
                g.DrawLines(pen, new[] { new PointF(r.X + r.Width * 0.3f, r.Y + r.Height * 0.52f), new PointF(r.X + r.Width * 0.44f, r.Y + r.Height * 0.66f), new PointF(r.X + r.Width * 0.71f, r.Y + r.Height * 0.36f) });
            }
        }

        private static readonly string[] NovaPaths =
        {
            "F28C28|M52 92C44 60 46 34 58 22C72 30 88 50 96 70Z",
            "F28C28|M148 92C156 60 154 34 142 22C128 30 112 50 104 70Z",
            "20252B|M60 80C56 60 58 44 63 36C72 44 80 56 86 68Z",
            "20252B|M140 80C144 60 142 44 137 36C128 44 120 56 114 68Z",
            "F28C28|M100 58C140 58 172 80 170 112C168 136 130 160 100 174C70 160 32 136 30 112C28 80 60 58 100 58Z",
            "F5F3EF|clip|M100 180C82 168 50 150 36 124C58 128 80 122 100 136C120 122 142 128 164 124C150 150 118 168 100 180Z",
            "F5F3EF|M100 74C101 81 103 83 110 84C103 85 101 87 100 94C99 87 97 85 90 84C97 83 99 81 100 74Z",
        };

        private static GraphicsPath ParsePath(string d)
        {
            GraphicsPath p = new GraphicsPath();
            List<float> nums = new List<float>();
            char cmd = ' ';
            PointF cur = PointF.Empty;
            int i = 0;
            while (true)
            {
                bool end = i >= d.Length;
                char ch = end ? 'Z' : d[i];
                if (end || char.IsLetter(ch))
                {
                    if (cmd == 'M' && nums.Count >= 2) { cur = new PointF(nums[0], nums[1]); p.StartFigure(); }
                    else if (cmd == 'C')
                    {
                        for (int k = 0; k + 5 < nums.Count; k += 6)
                        {
                            PointF c1 = new PointF(nums[k], nums[k + 1]), c2 = new PointF(nums[k + 2], nums[k + 3]), e = new PointF(nums[k + 4], nums[k + 5]);
                            p.AddBezier(cur, c1, c2, e);
                            cur = e;
                        }
                    }
                    nums.Clear();
                    if (end) break;
                    cmd = ch;
                    if (cmd == 'Z') p.CloseFigure();
                    i++;
                    continue;
                }
                if (ch == ' ' || ch == ',') { i++; continue; }
                int s = i;
                i++;
                while (i < d.Length && (char.IsDigit(d[i]) || d[i] == '.')) i++;
                nums.Add(float.Parse(d.Substring(s, i - s), CultureInfo.InvariantCulture));
            }
            return p;
        }

        public static void Nova(Graphics g, RectangleF r)
        {
            Smooth(g);
            GraphicsState state = g.Save();
            float scale = Math.Min(r.Width / 160f, r.Height / 168f);
            g.TranslateTransform(r.X + (r.Width - 160 * scale) / 2f, r.Y + (r.Height - 168 * scale) / 2f);
            g.ScaleTransform(scale, scale);
            g.TranslateTransform(-20, -14);
            using (GraphicsPath head = ParsePath(NovaPaths[4].Split('|')[1]))
            {
                foreach (string spec in NovaPaths)
                {
                    string[] parts = spec.Split('|');
                    Color c = Theme.C(int.Parse(parts[0], NumberStyles.HexNumber));
                    using (GraphicsPath path = ParsePath(parts[parts.Length - 1]))
                    using (SolidBrush br = new SolidBrush(c))
                    {
                        if (parts.Length == 3)
                        {
                            Region old = g.Clip;
                            g.SetClip(head, CombineMode.Intersect);
                            g.FillPath(br, path);
                            g.Clip = old;
                        }
                        else g.FillPath(br, path);
                    }
                }
            }
            using (SolidBrush dark = new SolidBrush(Theme.Charcoal))
            using (SolidBrush white = new SolidBrush(Color.White))
            {
                g.FillEllipse(dark, 76 - 7, 110 - 9, 14, 18);
                g.FillEllipse(dark, 124 - 7, 110 - 9, 14, 18);
                g.FillEllipse(white, 78.5f - 2.4f, 106 - 2.4f, 4.8f, 4.8f);
                g.FillEllipse(white, 126.5f - 2.4f, 106 - 2.4f, 4.8f, 4.8f);
                g.FillEllipse(dark, 100 - 9, 163 - 6.5f, 18, 13);
            }
            g.Restore(state);
        }

        public static void NovaBadge(Graphics g, RectangleF r)
        {
            Smooth(g);
            using (GraphicsPath p = Rounded(r, r.Width * 0.22f))
            using (SolidBrush br = new SolidBrush(Theme.Charcoal))
                g.FillPath(br, p);
            float pad = r.Width * 0.16f;
            Nova(g, RectangleF.Inflate(r, -pad, -pad));
        }
    }
}
