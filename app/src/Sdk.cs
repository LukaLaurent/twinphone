using System;
using System.Collections.Generic;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Xml;

namespace Twinphone
{
    internal sealed class RemotePackage
    {
        public string Path, Url, Sha1, License;
        public long Size;
    }

    internal static class Sdk
    {
        private static string Repo
        {
            get
            {
                string test = Program.Test ? Environment.GetEnvironmentVariable("TWINPHONE_REPO") : null;
                return string.IsNullOrEmpty(test) ? "https://dl.google.com/android/repository/" : test;
            }
        }

        public static string Storage = "";
        public static readonly int[] Apis = { 36, 35, 34 };

        public static string Home { get { return string.IsNullOrEmpty(Storage) ? Program.DataDir : Storage; } }
        public static string Root { get { return System.IO.Path.Combine(Home, "sdk"); } }
        public static string Adb { get { return System.IO.Path.Combine(Root, @"platform-tools\adb.exe"); } }
        public static string Emulator { get { return System.IO.Path.Combine(Root, @"emulator\emulator.exe"); } }
        public static string AvdHome { get { return System.IO.Path.Combine(Home, "avd"); } }

        public static bool ToolsReady { get { return File.Exists(Adb) && File.Exists(Emulator); } }

        public static string Tag(bool playStore) { return playStore ? "google_apis_playstore" : "google_apis"; }

        public static string ImagePath(int api, bool playStore)
        {
            return "system-images;android-" + api + ";" + Tag(playStore) + ";x86_64";
        }

        public static string ImageDir(int api, bool playStore)
        {
            return System.IO.Path.Combine(Root, @"system-images\android-" + api + @"\" + Tag(playStore) + @"\x86_64");
        }

        public static bool ImageReady(int api, bool playStore)
        {
            return File.Exists(System.IO.Path.Combine(ImageDir(api, playStore), "system.img"));
        }

        public static string AndroidName(int api)
        {
            if (api >= 36) return "Android " + (api - 20);
            if (api == 35) return "Android 15";
            if (api == 34) return "Android 14";
            if (api == 33) return "Android 13";
            return "Android API " + api;
        }

        private static XmlDocument Fetch(string url)
        {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            using (WebClient wc = new WebClient())
            {
                wc.Encoding = Encoding.UTF8;
                XmlDocument doc = new XmlDocument();
                doc.LoadXml(wc.DownloadString(url));
                return doc;
            }
        }

        public static List<RemotePackage> Resolve(List<string> paths, out string licenseText)
        {
            licenseText = null;
            List<RemotePackage> result = new List<RemotePackage>();
            Dictionary<string, XmlDocument> docs = new Dictionary<string, XmlDocument>();
            foreach (string path in paths)
            {
                string feed = Repo + "repository2-3.xml", baseUrl = Repo;
                if (path.StartsWith("system-images;"))
                {
                    string tag = path.Split(';')[2];
                    baseUrl = Repo + "sys-img/" + tag + "/";
                    feed = baseUrl + "sys-img2-3.xml";
                }
                XmlDocument doc;
                if (!docs.TryGetValue(feed, out doc)) { doc = Fetch(feed); docs[feed] = doc; }
                RemotePackage best = null;
                int bestRev = -1;
                foreach (XmlNode pkg in doc.SelectNodes("//*[local-name()='remotePackage']"))
                {
                    if (pkg.Attributes["path"] == null || pkg.Attributes["path"].Value != path) continue;
                    XmlNode ch = pkg.SelectSingleNode("*[local-name()='channelRef']");
                    if (ch != null && ch.Attributes["ref"] != null && ch.Attributes["ref"].Value != "channel-0") continue;
                    int rev = Revision(pkg);
                    foreach (XmlNode arch in pkg.SelectNodes(".//*[local-name()='archive']"))
                    {
                        XmlNode os = arch.SelectSingleNode("*[local-name()='host-os']");
                        if (os != null && os.InnerText != "windows") continue;
                        XmlNode bits = arch.SelectSingleNode("*[local-name()='host-bits']");
                        if (bits != null && bits.InnerText != "64") continue;
                        XmlNode url = arch.SelectSingleNode("*[local-name()='complete']/*[local-name()='url']");
                        XmlNode sha = arch.SelectSingleNode("*[local-name()='complete']/*[local-name()='checksum']");
                        XmlNode size = arch.SelectSingleNode("*[local-name()='complete']/*[local-name()='size']");
                        if (url == null || rev <= bestRev) continue;
                        bestRev = rev;
                        best = new RemotePackage();
                        best.Path = path;
                        best.Url = url.InnerText.StartsWith("http") ? url.InnerText : baseUrl + url.InnerText;
                        best.Sha1 = sha == null ? null : sha.InnerText.Trim().ToLowerInvariant();
                        best.Size = size == null ? 0 : long.Parse(size.InnerText);
                        XmlNode lic = pkg.SelectSingleNode("*[local-name()='uses-license']");
                        best.License = lic == null ? null : lic.Attributes["ref"].Value;
                    }
                }
                if (best == null) throw new Exception("Package not found: " + path);
                if (licenseText == null && best.License != null)
                {
                    XmlNode text = doc.SelectSingleNode("//*[local-name()='license'][@id='" + best.License + "']");
                    if (text != null) licenseText = text.InnerText.Trim();
                }
                result.Add(best);
            }
            return result;
        }

        private static int Revision(XmlNode pkg)
        {
            XmlNode r = pkg.SelectSingleNode("*[local-name()='revision']");
            if (r == null) return 0;
            int v = 0;
            foreach (string part in new[] { "major", "minor", "micro" })
            {
                XmlNode n = r.SelectSingleNode("*[local-name()='" + part + "']");
                int x = 0;
                if (n != null) int.TryParse(n.InnerText, out x);
                v = v * 1000 + x;
            }
            return v;
        }

        public static void AcceptLicense(string text)
        {
            string dir = System.IO.Path.Combine(Root, "licenses");
            Directory.CreateDirectory(dir);
            string hash;
            using (SHA1 sha = SHA1.Create()) hash = Hex(sha.ComputeHash(Encoding.UTF8.GetBytes(text ?? "")));
            File.WriteAllText(System.IO.Path.Combine(dir, "android-sdk-license"), "\n" + hash, Encoding.ASCII);
        }

        public static bool LicenseAccepted
        {
            get { return File.Exists(System.IO.Path.Combine(Root, @"licenses\android-sdk-license")); }
        }

        private static string Hex(byte[] b)
        {
            return BitConverter.ToString(b).Replace("-", "").ToLowerInvariant();
        }

        public static long Total(List<RemotePackage> packages)
        {
            long t = 0;
            foreach (RemotePackage p in packages) t += p.Size;
            return t;
        }

        public static List<string> Missing(int api, bool playStore)
        {
            List<string> l = new List<string>();
            if (!File.Exists(Adb)) l.Add("platform-tools");
            if (!File.Exists(Emulator)) l.Add("emulator");
            if (!ImageReady(api, playStore)) l.Add(ImagePath(api, playStore));
            return l;
        }

        public static long SpaceNeeded(long download) { return download * 12 / 5 + (3L << 30); }

        public static long FreeSpace()
        {
            try { return new DriveInfo(System.IO.Path.GetPathRoot(System.IO.Path.GetFullPath(Root))).AvailableFreeSpace; }
            catch { return long.MaxValue; }
        }

        private static string DownloadDir { get { return System.IO.Path.Combine(Root, ".dl"); } }

        private static string LocalFile(RemotePackage p) { return System.IO.Path.Combine(DownloadDir, System.IO.Path.GetFileName(new Uri(p.Url).AbsolutePath)); }

        public static void Install(List<RemotePackage> packages, SetupJob job)
        {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            Directory.CreateDirectory(DownloadDir);
            CleanTemp();
            job.Total = Total(packages);
            long before = 0;
            foreach (RemotePackage p in packages)
            {
                string file = LocalFile(p);
                job.Item = p.Path;
                job.SetPhase(JobPhase.Download);
                job.Done = before;
                if (!File.Exists(file)) Download(p, file, before, job);
                job.SetPhase(JobPhase.Verify);
                if (p.Sha1 != null && Sha1Of(file, job) != p.Sha1)
                {
                    File.Delete(file);
                    throw new SetupException("errDamaged", "Wrong checksum for " + p.Path);
                }
                before += p.Size;
                job.Done = before;
            }
            foreach (RemotePackage p in packages)
            {
                string file = LocalFile(p);
                job.Item = p.Path;
                job.SetPhase(JobPhase.Unpack);
                Extract(p.Path, file, job);
                File.Delete(file);
            }
            Forget();
        }

        public static void Forget()
        {
            try { if (Directory.Exists(DownloadDir)) Directory.Delete(DownloadDir, true); }
            catch (Exception ex) { Log.Warn("Clean downloads: " + ex.Message); }
            CleanTemp();
        }

        private static void CleanTemp()
        {
            if (!Directory.Exists(Root)) return;
            foreach (string d in Directory.GetDirectories(Root, ".tmp-*"))
            {
                try { Directory.Delete(d, true); } catch (Exception ex) { Log.Warn("Clean " + d + ": " + ex.Message); }
            }
        }

        private static void Download(RemotePackage p, string file, long before, SetupJob job)
        {
            string part = file + ".part";
            long have = File.Exists(part) ? new FileInfo(part).Length : 0;
            if (p.Size > 0 && have > p.Size) { File.Delete(part); have = 0; }
            if (have < p.Size || p.Size == 0)
            {
                Log.Info("Downloading " + p.Url + (have > 0 ? " from " + have : ""));
                HttpWebRequest req = (HttpWebRequest)WebRequest.Create(p.Url);
                req.UserAgent = "Twinphone";
                req.Timeout = 30000;
                req.ReadWriteTimeout = 30000;
                if (have > 0) req.AddRange(have);
                job.Request = req;
                try
                {
                    job.Check();
                    using (HttpWebResponse resp = (HttpWebResponse)req.GetResponse())
                    using (Stream input = resp.GetResponseStream())
                    {
                        bool resume = have > 0 && resp.StatusCode == HttpStatusCode.PartialContent;
                        if (!resume) have = 0;
                        using (FileStream output = new FileStream(part, resume ? FileMode.Append : FileMode.Create, FileAccess.Write))
                        {
                            byte[] buf = new byte[1 << 16];
                            int n;
                            while ((n = input.Read(buf, 0, buf.Length)) > 0)
                            {
                                job.Check();
                                output.Write(buf, 0, n);
                                have += n;
                                job.Report(before + have);
                            }
                        }
                    }
                }
                finally { job.Request = null; }
            }
            job.Check();
            if (p.Size > 0 && new FileInfo(part).Length < p.Size) throw new SetupException("errNetwork", "Connection closed after " + have + " of " + p.Size);
            File.Move(part, file);
        }

        private static void Extract(string path, string zip, SetupJob job)
        {
            string target = Root;
            foreach (string s in path.Split(';')) target = System.IO.Path.Combine(target, s);
            string tmp = System.IO.Path.Combine(Root, ".tmp-" + Guid.NewGuid().ToString("N").Substring(0, 8));
            Log.Info("Extracting " + path);
            try
            {
                Directory.CreateDirectory(tmp);
                string root = System.IO.Path.GetFullPath(tmp) + "\\";
                using (ZipArchive a = ZipFile.OpenRead(zip))
                {
                    long total = 0, done = 0;
                    foreach (ZipArchiveEntry e in a.Entries) total += e.Length;
                    byte[] buf = new byte[1 << 18];
                    foreach (ZipArchiveEntry e in a.Entries)
                    {
                        string to = System.IO.Path.GetFullPath(System.IO.Path.Combine(tmp, e.FullName));
                        if (!to.StartsWith(root, StringComparison.OrdinalIgnoreCase)) throw new SetupException("errDamaged", "Unexpected path " + e.FullName);
                        if (e.FullName.EndsWith("/")) { Directory.CreateDirectory(to); continue; }
                        Directory.CreateDirectory(System.IO.Path.GetDirectoryName(to));
                        using (Stream input = e.Open())
                        using (FileStream output = File.Create(to))
                        {
                            int n;
                            while ((n = input.Read(buf, 0, buf.Length)) > 0)
                            {
                                job.Check();
                                output.Write(buf, 0, n);
                                done += n;
                                job.Part(total > 0 ? (double)done / total : 1);
                            }
                        }
                    }
                }
                string[] dirs = Directory.GetDirectories(tmp);
                string source = dirs.Length == 1 && Directory.GetFiles(tmp).Length == 0 ? dirs[0] : tmp;
                Directory.CreateDirectory(System.IO.Path.GetDirectoryName(target));
                if (Directory.Exists(target)) Directory.Delete(target, true);
                MoveWithRetry(source, target);
            }
            finally
            {
                try { if (Directory.Exists(tmp)) Directory.Delete(tmp, true); } catch (Exception ex) { Log.Warn("Clean " + tmp + ": " + ex.Message); }
            }
        }

        private static void MoveWithRetry(string from, string to)
        {
            for (int i = 0; ; i++)
            {
                try { Directory.Move(from, to); return; }
                catch (IOException) { if (i >= 20) throw; }
                catch (UnauthorizedAccessException) { if (i >= 20) throw; }
                System.Threading.Thread.Sleep(500);
            }
        }

        private static string Sha1Of(string file, SetupJob job)
        {
            using (SHA1 sha = SHA1.Create())
            using (FileStream f = File.OpenRead(file))
            {
                byte[] buf = new byte[1 << 20];
                long done = 0;
                int n;
                while ((n = f.Read(buf, 0, buf.Length)) > 0)
                {
                    job.Check();
                    sha.TransformBlock(buf, 0, n, null, 0);
                    done += n;
                    job.Part(f.Length > 0 ? (double)done / f.Length : 1);
                }
                sha.TransformFinalBlock(buf, 0, 0);
                return Hex(sha.Hash);
            }
        }
    }
}
