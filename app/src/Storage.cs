using System;
using System.IO;
using System.Threading;

namespace Twinphone
{
    internal static class Storage
    {
        private static readonly string[] Parts = { "avd", "sdk" };

        public static void Move(string from, string to, bool sameDrive, Action<double> progress, Func<bool> cancelled, Action switched)
        {
            Directory.CreateDirectory(to);
            if (sameDrive) Rename(from, to, switched);
            else Copy(from, to, progress, cancelled, switched);
            Log.Info("Phones moved from " + from + " to " + to);
        }

        private static void Rename(string from, string to, Action switched)
        {
            int moved = 0;
            try
            {
                for (; moved < Parts.Length; moved++) Step(Path.Combine(from, Parts[moved]), Path.Combine(to, Parts[moved]));
            }
            catch
            {
                while (--moved >= 0) Step(Path.Combine(to, Parts[moved]), Path.Combine(from, Parts[moved]));
                throw;
            }
            switched();
        }

        private static void Step(string from, string to)
        {
            if (!Directory.Exists(from)) return;
            for (int i = 0; ; i++)
            {
                try { Directory.Move(from, to); return; }
                catch (IOException) { if (i >= 20) throw; }
                catch (UnauthorizedAccessException) { if (i >= 20) throw; }
                Thread.Sleep(500);
            }
        }

        private static void Copy(string from, string to, Action<double> progress, Func<bool> cancelled, Action switched)
        {
            long total = 0, done = 0;
            foreach (string p in Parts) total += TrayApp.FolderSize(Path.Combine(from, p));
            byte[] buf = new byte[1 << 20];
            try
            {
                foreach (string p in Parts)
                {
                    string src = Path.Combine(from, p);
                    if (!Directory.Exists(src)) continue;
                    Directory.CreateDirectory(Path.Combine(to, p));
                    foreach (string d in Directory.GetDirectories(src, "*", SearchOption.AllDirectories)) Directory.CreateDirectory(to + d.Substring(from.Length));
                    foreach (string f in Directory.GetFiles(src, "*", SearchOption.AllDirectories))
                    {
                        string target = to + f.Substring(from.Length);
                        using (FileStream a = new FileStream(f, FileMode.Open, FileAccess.Read, FileShare.Read))
                        using (FileStream b = File.Create(target))
                        {
                            int n;
                            while ((n = a.Read(buf, 0, buf.Length)) > 0)
                            {
                                if (cancelled()) throw new OperationCanceledException();
                                b.Write(buf, 0, n);
                                done += n;
                                progress(total > 0 ? (double)done / total : 1);
                            }
                            if (b.Length != a.Length) throw new IOException("Incomplete copy of " + f);
                        }
                        File.SetLastWriteTimeUtc(target, File.GetLastWriteTimeUtc(f));
                    }
                }
            }
            catch
            {
                foreach (string p in Parts) Clear(Path.Combine(to, p));
                throw;
            }
            switched();
            foreach (string p in Parts) Clear(Path.Combine(from, p));
        }

        private static void Clear(string dir)
        {
            try { if (Directory.Exists(dir)) Directory.Delete(dir, true); }
            catch (Exception ex) { Log.Warn("Clean " + dir + ": " + ex.Message); }
        }
    }
}
