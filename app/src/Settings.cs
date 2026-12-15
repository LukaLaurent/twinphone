using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Security.Cryptography;
using System.Text;

namespace Twinphone
{
    internal sealed class Settings
    {
        public string Language = "en";
        public string Theme = "system";
        public bool StartWithWindows;
        public bool StopOnQuit = true;
        public bool ShowWindow;
        public bool FindOthers = true;
        public bool StartLast;
        public string LastDevice = "";
        public int Port = 27190;
        public bool Temporary;
        public bool Welcomed;

        private static string FilePath { get { return Path.Combine(Program.DataDir, "settings.ini"); } }

        public static Settings Load()
        {
            Settings s = new Settings();
            if (CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "fr") s.Language = "fr";
            try
            {
                if (File.Exists(FilePath))
                {
                    foreach (string line in File.ReadAllLines(FilePath, Encoding.UTF8))
                    {
                        int i = line.IndexOf('=');
                        if (i <= 0) continue;
                        string key = line.Substring(0, i).Trim().ToLowerInvariant();
                        string v = line.Substring(i + 1).Trim();
                        switch (key)
                        {
                            case "language": s.Language = v == "fr" ? "fr" : "en"; break;
                            case "theme": s.Theme = v == "light" || v == "dark" ? v : "system"; break;
                            case "welcomed": s.Welcomed = Bool(v, false); break;
                            case "startup": s.StartWithWindows = Bool(v, s.StartWithWindows); break;
                            case "stoponquit": s.StopOnQuit = Bool(v, s.StopOnQuit); break;
                            case "showwindow": s.ShowWindow = Bool(v, s.ShowWindow); break;
                            case "findothers": s.FindOthers = Bool(v, s.FindOthers); break;
                            case "startlast": s.StartLast = Bool(v, s.StartLast); break;
                            case "lastdevice": s.LastDevice = v; break;
                            case "port": int p; if (int.TryParse(v, out p) && p > 1024 && p < 65000) s.Port = p; break;
                        }
                    }
                }
            }
            catch (Exception ex) { Log.Error("Could not read settings: " + ex.Message); }
            return s;
        }

        public void Save()
        {
            if (Temporary) return;
            try
            {
                Directory.CreateDirectory(Program.DataDir);
                List<string> lines = new List<string>();
                lines.Add("language=" + Language);
                lines.Add("theme=" + Theme);
                lines.Add("startup=" + B(StartWithWindows));
                lines.Add("welcomed=" + B(Welcomed));
                lines.Add("stoponquit=" + B(StopOnQuit));
                lines.Add("showwindow=" + B(ShowWindow));
                lines.Add("findothers=" + B(FindOthers));
                lines.Add("startlast=" + B(StartLast));
                lines.Add("lastdevice=" + LastDevice);
                lines.Add("port=" + Port);
                File.WriteAllLines(FilePath, lines.ToArray(), new UTF8Encoding(false));
            }
            catch (Exception ex) { Log.Error("Could not save settings: " + ex.Message); }
        }

        private static string B(bool v) { return v ? "true" : "false"; }

        private static bool Bool(string v, bool fallback)
        {
            if (v == "1" || v.Equals("true", StringComparison.OrdinalIgnoreCase)) return true;
            if (v == "0" || v.Equals("false", StringComparison.OrdinalIgnoreCase)) return false;
            return fallback;
        }
    }

    internal sealed class PairedPhone
    {
        public string Id, Name, TokenHash;
        public DateTime LastSeen;
    }

    internal static class Phones
    {
        private static readonly object gate = new object();
        private static List<PairedPhone> list;

        private static string FilePath { get { return Path.Combine(Program.DataDir, "phones.ini"); } }

        public static List<PairedPhone> All()
        {
            lock (gate)
            {
                Load();
                return new List<PairedPhone>(list);
            }
        }

        private static void Load()
        {
            if (list != null) return;
            list = new List<PairedPhone>();
            try
            {
                if (!File.Exists(FilePath)) return;
                foreach (string line in File.ReadAllLines(FilePath, Encoding.UTF8))
                {
                    string[] f = line.Split('\t');
                    if (f.Length < 4) continue;
                    PairedPhone p = new PairedPhone();
                    p.Id = f[0];
                    p.Name = f[1];
                    p.TokenHash = f[2];
                    long ticks;
                    if (long.TryParse(f[3], out ticks)) p.LastSeen = new DateTime(ticks);
                    list.Add(p);
                }
            }
            catch (Exception ex) { Log.Error("Could not read phones: " + ex.Message); }
        }

        private static void Save()
        {
            try
            {
                Directory.CreateDirectory(Program.DataDir);
                List<string> lines = new List<string>();
                foreach (PairedPhone p in list)
                    lines.Add(p.Id + "\t" + Clean(p.Name) + "\t" + p.TokenHash + "\t" + p.LastSeen.Ticks);
                File.WriteAllLines(FilePath, lines.ToArray(), new UTF8Encoding(false));
            }
            catch (Exception ex) { Log.Error("Could not save phones: " + ex.Message); }
        }

        private static string Clean(string s)
        {
            return (s ?? "").Replace('\t', ' ').Replace('\r', ' ').Replace('\n', ' ');
        }

        public static string Hash(string token)
        {
            using (SHA256 sha = SHA256.Create())
                return BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(token ?? ""))).Replace("-", "");
        }

        public static string NewToken()
        {
            byte[] b = new byte[24];
            using (RandomNumberGenerator rng = RandomNumberGenerator.Create()) rng.GetBytes(b);
            return Convert.ToBase64String(b).Replace('+', '-').Replace('/', '_').TrimEnd('=');
        }

        public static string Add(string name)
        {
            string token = NewToken();
            lock (gate)
            {
                Load();
                PairedPhone p = new PairedPhone();
                p.Id = Guid.NewGuid().ToString("N").Substring(0, 12);
                p.Name = string.IsNullOrEmpty(name) ? "Phone" : name;
                p.TokenHash = Hash(token);
                p.LastSeen = DateTime.Now;
                list.Add(p);
                Save();
            }
            return token;
        }

        public static PairedPhone Check(string token)
        {
            if (string.IsNullOrEmpty(token)) return null;
            string h = Hash(token);
            lock (gate)
            {
                Load();
                foreach (PairedPhone p in list)
                {
                    if (p.TokenHash == h)
                    {
                        p.LastSeen = DateTime.Now;
                        Save();
                        return p;
                    }
                }
            }
            return null;
        }

        public static void Forget(string id)
        {
            lock (gate)
            {
                Load();
                list.RemoveAll(delegate(PairedPhone p) { return id == null || p.Id == id; });
                Save();
            }
        }
    }

    internal static class Log
    {
        private static readonly object gate = new object();

        public static void Info(string message) { Write("INFO", message); }
        public static void Warn(string message) { Write("WARN", message); }
        public static void Error(string message) { Write("ERROR", message); }

        private static void Write(string level, string message)
        {
            try
            {
                lock (gate)
                {
                    Directory.CreateDirectory(Program.LogsDir);
                    string path = Path.Combine(Program.LogsDir, "Twinphone.log");
                    FileInfo fi = new FileInfo(path);
                    if (fi.Exists && fi.Length > 2 * 1024 * 1024)
                    {
                        File.Copy(path, Path.Combine(Program.LogsDir, "Twinphone.old.log"), true);
                        File.Delete(path);
                    }
                    File.AppendAllText(path, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff") + " " + level + " " + message + Environment.NewLine, Encoding.UTF8);
                }
            }
            catch { }
        }
    }
}
