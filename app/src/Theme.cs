using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Text;
using Microsoft.Win32;

namespace Twinphone
{
    internal sealed class Palette
    {
        public bool Dark;
        public Color Bg, Surface, Surface2, Border, Track, HoverFill, Text, Muted, Faint;
        public Color Orange, OrangeHover, OrangeSoft, OnOrange, Danger;
    }

    internal static class Theme
    {
        public static Palette P = Make(false);

        private static Color C(int rgb) { return Color.FromArgb(255, (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255); }

        public static readonly Color Charcoal = C(0x20252B);
        public static readonly Color Orange = C(0xF28C28);
        public static readonly Color OffWhite = C(0xF5F3EF);
        public static readonly Color Grey = C(0x9AA0A6);

        public static Palette Make(bool dark)
        {
            Palette p = new Palette();
            p.Dark = dark;
            p.Orange = Orange;
            p.OnOrange = Charcoal;
            if (!dark)
            {
                p.Bg = C(0xF5F3EF); p.Surface = C(0xFFFFFF); p.Surface2 = C(0xFAF9F7); p.Border = C(0xE5E7EB);
                p.Track = C(0xD3D6DB); p.HoverFill = C(0xEAE7E1);
                p.Text = C(0x20252B); p.Muted = C(0x5E656D); p.Faint = C(0x9AA0A6);
                p.OrangeHover = C(0xE07B18); p.OrangeSoft = C(0xFDEEDD); p.Danger = C(0xD64545);
            }
            else
            {
                p.Bg = C(0x16191D); p.Surface = C(0x20252B); p.Surface2 = C(0x2A3038); p.Border = C(0x343B44);
                p.Track = C(0x434B55); p.HoverFill = C(0x2A3038);
                p.Text = C(0xF5F3EF); p.Muted = C(0xA3AAB1); p.Faint = C(0x6F767E);
                p.OrangeHover = C(0xF59D47); p.OrangeSoft = C(0x3A2F26); p.Danger = C(0xE36A6A);
            }
            return p;
        }

        public static void Apply(string mode)
        {
            bool dark = mode == "dark" || (mode == "system" && SystemIsDark());
            P = Make(dark);
        }

        public static bool SystemIsDark()
        {
            try
            {
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"))
                {
                    object v = k == null ? null : k.GetValue("AppsUseLightTheme");
                    return v is int && (int)v == 0;
                }
            }
            catch { return false; }
        }
    }

    internal static class Fonts
    {
        private static readonly Dictionary<string, Font> cache = new Dictionary<string, Font>();
        private static string headFamily, bodyFamily, strongFamily;
        private static FontStyle headStyle, strongStyle;

        static Fonts()
        {
            HashSet<string> installed = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            using (InstalledFontCollection fc = new InstalledFontCollection())
                foreach (FontFamily f in fc.Families) installed.Add(f.Name);

            if (installed.Contains("Poppins SemiBold")) { headFamily = "Poppins SemiBold"; headStyle = FontStyle.Regular; }
            else if (installed.Contains("Poppins")) { headFamily = "Poppins"; headStyle = FontStyle.Bold; }
            else { headFamily = "Segoe UI Semibold"; headStyle = FontStyle.Regular; }

            if (installed.Contains("Inter")) bodyFamily = "Inter"; else bodyFamily = "Segoe UI";
            if (installed.Contains("Inter SemiBold")) { strongFamily = "Inter SemiBold"; strongStyle = FontStyle.Regular; }
            else if (installed.Contains("Inter")) { strongFamily = "Inter"; strongStyle = FontStyle.Bold; }
            else { strongFamily = "Segoe UI Semibold"; strongStyle = FontStyle.Regular; }
        }

        public static Font Head(float px) { return Get(headFamily, headStyle, px); }
        public static Font Body(float px) { return Get(bodyFamily, FontStyle.Regular, px); }
        public static Font Strong(float px) { return Get(strongFamily, strongStyle, px); }

        private static Font Get(string family, FontStyle style, float px)
        {
            px = (float)Math.Round(px, 1);
            string key = family + "|" + style + "|" + px;
            Font f;
            if (!cache.TryGetValue(key, out f))
            {
                f = new Font(family, px, style, GraphicsUnit.Pixel);
                cache[key] = f;
            }
            return f;
        }
    }
}
