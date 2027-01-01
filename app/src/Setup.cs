using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Runtime.InteropServices;
using Microsoft.Win32;

namespace Twinphone
{
    internal enum JobPhase { Prepare, Download, Verify, Unpack, Create, Failed }

    internal sealed class SetupException : Exception
    {
        public readonly string Key;
        public readonly object[] Args;

        public SetupException(string key, string detail, params object[] args) : base(detail)
        {
            Key = key;
            Args = args;
        }
    }

    internal sealed class SetupJob
    {
        public string Name;
        public int Api, RamMb, Cores, StorageGb;
        public bool PlayStore;
        public volatile bool Cancelled;
        public volatile HttpWebRequest Request;
        public JobPhase Phase;
        public string Item = "";
        public long Done, Total;
        public double Fraction;
        public string Error;
        public VirtualPhone Row;
        public Action Changed;
        private readonly Queue<KeyValuePair<long, long>> samples = new Queue<KeyValuePair<long, long>>();
        private readonly Stopwatch clock = Stopwatch.StartNew();
        private long lastRaise;
        private double speed;

        public void Check() { if (Cancelled) throw new OperationCanceledException(); }

        public void Cancel()
        {
            Cancelled = true;
            HttpWebRequest r = Request;
            if (r != null) try { r.Abort(); } catch { }
        }

        private void Raise(bool now)
        {
            long t = clock.ElapsedMilliseconds;
            if (!now && t - lastRaise < 250) return;
            lastRaise = t;
            Action h = Changed;
            if (h != null) h();
        }

        public void SetPhase(JobPhase p)
        {
            Phase = p;
            Fraction = 0;
            samples.Clear();
            speed = 0;
            Raise(true);
        }

        public void Report(long done)
        {
            Done = done;
            long t = clock.ElapsedMilliseconds;
            if (samples.Count == 0 || t - lastRaise >= 250)
            {
                samples.Enqueue(new KeyValuePair<long, long>(t, done));
                while (samples.Count > 2 && t - samples.Peek().Key > 8000) samples.Dequeue();
                KeyValuePair<long, long> first = samples.Peek();
                if (t - first.Key > 1500) speed = (done - first.Value) * 1000.0 / (t - first.Key);
            }
            Raise(false);
        }

        public void Part(double f)
        {
            Fraction = f;
            Raise(false);
        }

        public double Progress
        {
            get { return Phase == JobPhase.Download ? (Total > 0 ? (double)Done / Total : 0) : Phase == JobPhase.Create ? 1 : Fraction; }
        }

        private string ItemName
        {
            get { return Item == "platform-tools" || Item == "emulator" ? L.T("itemEmulator") : Sdk.AndroidName(Api); }
        }

        public string Title
        {
            get
            {
                if (Phase == JobPhase.Failed) return L.T("jobFailed");
                if (Phase == JobPhase.Prepare) return L.T("jobPrepare");
                if (Phase == JobPhase.Create) return L.T("jobCreate");
                return L.F(Phase == JobPhase.Download ? "jobDownload" : Phase == JobPhase.Verify ? "jobVerify" : "jobUnpack", ItemName);
            }
        }

        public string Detail
        {
            get
            {
                if (Phase == JobPhase.Failed) return Error;
                if (Phase == JobPhase.Prepare || Phase == JobPhase.Create) return L.T("jobWait");
                if (Phase != JobPhase.Download) return Format.Percent(Fraction);
                string s = L.F("jobOf", Format.Size(Done), Format.Size(Total));
                if (speed > 1000)
                {
                    double left = (Total - Done) / speed;
                    s += ", " + (left < 60 ? L.T("leftSoon") : left < 5400 ? L.F("leftMin", (int)Math.Ceiling(left / 60)) : L.F("leftHours", (int)Math.Ceiling(left / 3600)));
                }
                return s;
            }
        }

        public void Fail(Exception ex)
        {
            Error = Explain(ex);
            SetPhase(JobPhase.Failed);
        }

        public static string Explain(Exception ex)
        {
            SetupException s = ex as SetupException;
            if (s != null) return L.F(s.Key, s.Args);
            if (ex is WebException) return L.T("errNetwork");
            int code = ex is IOException ? Marshal.GetHRForException(ex) & 0xFFFF : 0;
            if (code == 112 || code == 39) return L.T("errDisk");
            if (ex is InvalidDataException) return L.T("errDamaged");
            if (ex is IOException && ex.InnerException is System.Net.Sockets.SocketException) return L.T("errNetwork");
            if (ex is IOException && ex.StackTrace != null && ex.StackTrace.Contains("System.Net.")) return L.T("errNetwork");
            return L.T("errOther");
        }

        public static SetupJob Sample(JobPhase phase)
        {
            SetupJob j = new SetupJob();
            j.Name = "Twinphone";
            j.Api = 36;
            j.PlayStore = true;
            j.Item = Sdk.ImagePath(36, true);
            j.Phase = phase;
            j.Total = 2390000000;
            j.Done = 1290000000;
            j.Fraction = 0.42;
            j.speed = 7000000;
            if (phase == JobPhase.Failed) j.Error = L.T("errNetwork");
            return j;
        }
    }

    internal static class Format
    {
        private static System.Globalization.CultureInfo Culture { get { return L.Lang == "fr" ? new System.Globalization.CultureInfo("fr-FR") : System.Globalization.CultureInfo.InvariantCulture; } }

        public static string Size(long bytes)
        {
            if (bytes >= 1000000000) return (bytes / 1e9).ToString("0.0", Culture) + "\u00A0" + L.T("gb");
            return (bytes / 1e6).ToString("0", Culture) + "\u00A0" + L.T("mb");
        }

        public static string Percent(double f)
        {
            return ((int)(f * 100)).ToString(Culture) + (L.Lang == "fr" ? "\u00A0%" : "%");
        }
    }

    internal static class Virt
    {
        [DllImport("WinHvPlatform.dll")] private static extern int WHvGetCapability(int code, out long value, uint size, out uint written);

        public static string Problem()
        {
            string test = Program.Test ? Environment.GetEnvironmentVariable("TWINPHONE_VIRT") : null;
            if (!string.IsNullOrEmpty(test)) return test == "ok" ? null : test;
            try
            {
                using (RegistryKey k = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"))
                    if (k != null && "ARM64".Equals(k.GetValue("PROCESSOR_ARCHITECTURE") as string, StringComparison.OrdinalIgnoreCase)) return "arm";
            }
            catch { }
            try
            {
                long v;
                uint n;
                if (WHvGetCapability(0, out v, 8, out n) == 0 && (v & 0xFF) != 0) return null;
            }
            catch (DllNotFoundException) { }
            catch (Exception ex) { Log.Warn("Virtualization check: " + ex.Message); return null; }
            foreach (string name in new[] { "aehd", "gvm" })
            {
                try { using (RegistryKey k = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Services\" + name)) if (k != null) return null; }
                catch { }
            }
            return "off";
        }
    }
}
