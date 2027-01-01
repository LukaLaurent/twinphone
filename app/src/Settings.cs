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
        public bool SetupDone;
        public bool SetupKnown;
        public bool AllowPairing = true;
        public bool SoftwareGraphics;
        public string StorageFolder = "";

        private static string FilePath { get { return Path.Combine(Program.DataDir, "settings.json"); } }
        private static string OldPath { get { return Path.Combine(Program.DataDir, "settings.ini"); } }

        public static bool ValidPort(int p) { return p > 1024 && p < 65000 && p != 27191 && p != Adb.ServerPort && !(p >= Adb.NetBase && p < Adb.NetBase + 16) && !(p >= 5554 && p <= 5585); }

        public static Settings Load()
        {
            Settings s = new Settings();
            if (CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == "fr") s.Language = "fr";
            try
            {
                if (File.Exists(FilePath))
                {
                    JObj o = Json.Parse(File.ReadAllText(FilePath, Encoding.UTF8));
                    s.Language = o.Str("language") == "fr" ? "fr" : "en";
                    string theme = o.Str("theme");
                    s.Theme = theme == "light" || theme == "dark" ? theme : "system";
                    s.Welcomed = o.Bool("welcomed", false);
                    s.SetupKnown = o.ContainsKey("setupDone");
                    s.SetupDone = o.Bool("setupDone", false);
                    s.StartWithWindows = o.Bool("startWithWindows", false);
                    s.StopOnQuit = o.Bool("stopOnQuit", true);
                    s.ShowWindow = o.Bool("showWindow", false);
                    s.FindOthers = o.Bool("findOthers", true);
                    s.StartLast = o.Bool("startLast", false);
                    s.LastDevice = o.Str("lastDevice") ?? "";
                    s.AllowPairing = o.Bool("allowPairing", true);
                    s.SoftwareGraphics = o.Bool("softwareGraphics", false);
                    s.StorageFolder = o.Str("storageFolder") ?? "";
                    int port = o.Int("port", s.Port);
                    if (ValidPort(port)) s.Port = port;
                }
                else if (File.Exists(OldPath))
                {
                    foreach (string line in File.ReadAllLines(OldPath, Encoding.UTF8))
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
                            case "port": int p; if (int.TryParse(v, out p) && ValidPort(p)) s.Port = p; break;
                        }
                    }
                }
            }
            catch (Exception ex) { Log.Error("Could not read settings: " + ex.Message); }
            Sdk.Storage = s.StorageFolder;
            return s;
        }

        public void Save()
        {
            if (Temporary) return;
            try
            {
                Directory.CreateDirectory(Program.DataDir);
                JObj o = new JObj().Put("language", Language).Put("theme", Theme).Put("startWithWindows", StartWithWindows).Put("welcomed", Welcomed)
                    .Put("stopOnQuit", StopOnQuit).Put("showWindow", ShowWindow).Put("findOthers", FindOthers).Put("startLast", StartLast)
                    .Put("lastDevice", LastDevice).Put("port", Port).Put("allowPairing", AllowPairing).Put("softwareGraphics", SoftwareGraphics)
                    .Put("storageFolder", StorageFolder);
                if (SetupKnown) o.Put("setupDone", SetupDone);
                string tmp = FilePath + ".tmp";
                File.WriteAllText(tmp, Json.Write(o), new UTF8Encoding(false));
                if (File.Exists(FilePath)) File.Replace(tmp, FilePath, null); else File.Move(tmp, FilePath);
                if (File.Exists(OldPath)) File.Delete(OldPath);
            }
            catch (Exception ex) { Log.Error("Could not save settings: " + ex.Message); }
        }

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
        private static string cleaned;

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
                    string day = DateTime.Now.ToString("yyyy-MM-dd");
                    string path = Path.Combine(Program.LogsDir, "Twinphone-" + day + ".log");
                    if (cleaned != day)
                    {
                        cleaned = day;
                        foreach (string f in Directory.GetFiles(Program.LogsDir, "Twinphone*.log"))
                            if (File.GetLastWriteTime(f) < DateTime.Now.AddDays(-14)) try { File.Delete(f); } catch { }
                    }
                    File.AppendAllText(path, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss.fff") + " " + level + " " + message + Environment.NewLine, Encoding.UTF8);
                }
            }
            catch { }
        }
    }
}
