using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

namespace Twinphone
{
    [StructLayout(LayoutKind.Sequential)]
    internal struct RECT
    {
        public int Left, Top, Right, Bottom;
        public int Width { get { return Right - Left; } }
        public int Height { get { return Bottom - Top; } }
    }

    [StructLayout(LayoutKind.Sequential)]
    internal struct POINT { public int X, Y; }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    internal struct MONITORINFOEX
    {
        public int Size;
        public RECT Monitor;
        public RECT Work;
        public uint Flags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string Device;
    }

    internal static class Native
    {
        public const int WM_NCLBUTTONDOWN = 0xA1, HTCAPTION = 2, WM_DPICHANGED = 0x2E0;

        [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
        [DllImport("user32.dll")] public static extern IntPtr MonitorFromPoint(POINT p, uint flags);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern bool GetMonitorInfo(IntPtr monitor, ref MONITORINFOEX info);
        [DllImport("shcore.dll")] public static extern int GetDpiForMonitor(IntPtr monitor, int type, out uint dpiX, out uint dpiY);
        [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
        [DllImport("user32.dll")] public static extern bool AllowSetForegroundWindow(int processId);
        [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr icon);
        [DllImport("user32.dll")] public static extern bool ReleaseCapture();
        [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr hwnd, int msg, IntPtr w, IntPtr l);
        [DllImport("kernel32.dll")] public static extern bool SetHandleInformation(IntPtr handle, int mask, int flags);
        [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
    }

    internal static class NoInherit
    {
        public static void Apply(System.Net.Sockets.Socket s)
        {
            try { if (s != null) Native.SetHandleInformation(s.Handle, 1, 0); } catch { }
        }
    }

    internal sealed class MonitorInfo
    {
        public IntPtr Handle;
        public RECT Bounds;
        public RECT Work;
        public int Dpi = 96;
    }

    internal static class Monitors
    {
        public static float Scale(MonitorInfo m, int height)
        {
            if (m == null) return 1f;
            return Math.Max(0.75f, Math.Min(m.Dpi / 96f, (m.Work.Height - 8) / (float)height));
        }

        private static MonitorInfo Describe(IntPtr h)
        {
            MONITORINFOEX info = new MONITORINFOEX();
            info.Size = Marshal.SizeOf(typeof(MONITORINFOEX));
            if (!Native.GetMonitorInfo(h, ref info)) return null;
            MonitorInfo m = new MonitorInfo();
            m.Handle = h;
            m.Bounds = info.Monitor;
            m.Work = info.Work;
            try
            {
                uint dx, dy;
                if (Native.GetDpiForMonitor(h, 0, out dx, out dy) == 0 && dx > 0) m.Dpi = (int)dx;
            }
            catch { }
            return m;
        }

        public static MonitorInfo AtCursor()
        {
            POINT p;
            if (!Native.GetCursorPos(out p)) p = new POINT();
            return Describe(Native.MonitorFromPoint(p, 2));
        }
    }
}
