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
        private const string Repo = "https://dl.google.com/android/repository/";
        public static readonly int[] Apis = { 36, 35, 34 };

        public static string Root { get { return System.IO.Path.Combine(Program.DataDir, "sdk"); } }
        public static string Adb { get { return System.IO.Path.Combine(Root, @"platform-tools\adb.exe"); } }
        public static string Emulator { get { return System.IO.Path.Combine(Root, @"emulator\emulator.exe"); } }
        public static string AvdHome { get { return System.IO.Path.Combine(Program.DataDir, "avd"); } }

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

        public static void Install(List<RemotePackage> packages, Action<long, long> progress, Func<bool> cancelled)
        {
            ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
            long total = 0, done = 0;
            foreach (RemotePackage p in packages) total += p.Size;
            string dl = System.IO.Path.Combine(Root, ".dl");
            Directory.CreateDirectory(dl);
            foreach (RemotePackage p in packages)
            {
                string file = System.IO.Path.Combine(dl, System.IO.Path.GetFileName(new Uri(p.Url).AbsolutePath));
                if (!(File.Exists(file) && new FileInfo(file).Length == p.Size && Sha1Of(file) == p.Sha1))
                {
                    string part = file + ".part";
                    Log.Info("Downloading " + p.Url);
                    HttpWebRequest req = (HttpWebRequest)WebRequest.Create(p.Url);
                    req.UserAgent = "Twinphone";
                    using (WebResponse resp = req.GetResponse())
                    using (Stream input = resp.GetResponseStream())
                    using (FileStream output = File.Create(part))
                    {
                        byte[] buf = new byte[1 << 16];
                        long start = done;
                        DateTime last = DateTime.MinValue;
                        int n;
                        while ((n = input.Read(buf, 0, buf.Length)) > 0)
                        {
                            if (cancelled()) throw new OperationCanceledException();
                            output.Write(buf, 0, n);
                            done += n;
                            if ((DateTime.Now - last).TotalMilliseconds > 250) { last = DateTime.Now; progress(done, total); }
                        }
                        done = start + p.Size;
                    }
                    if (p.Sha1 != null && Sha1Of(part) != p.Sha1)
                    {
                        File.Delete(part);
                        throw new Exception("The download of " + p.Path + " is damaged. Try again.");
                    }
                    if (File.Exists(file)) File.Delete(file);
                    File.Move(part, file);
                }
                else done += p.Size;
                progress(done, total);
                Extract(p.Path, file);
                File.Delete(file);
            }
        }

        private static void Extract(string path, string zip)
        {
            string[] parts = path.Split(';');
            string target = Root;
            foreach (string s in parts) target = System.IO.Path.Combine(target, s);
            string tmp = System.IO.Path.Combine(Root, ".tmp-" + Guid.NewGuid().ToString("N").Substring(0, 8));
            Log.Info("Extracting " + path);
            ZipFile.ExtractToDirectory(zip, tmp);
            string[] dirs = Directory.GetDirectories(tmp);
            string source = dirs.Length == 1 && Directory.GetFiles(tmp).Length == 0 ? dirs[0] : tmp;
            Directory.CreateDirectory(System.IO.Path.GetDirectoryName(target));
            if (Directory.Exists(target)) Directory.Delete(target, true);
            Directory.Move(source, target);
            if (Directory.Exists(tmp)) Directory.Delete(tmp, true);
        }

        private static string Sha1Of(string file)
        {
            using (SHA1 sha = SHA1.Create())
            using (FileStream f = File.OpenRead(file))
                return Hex(sha.ComputeHash(f));
        }
    }
}
