using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Management;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;
using Microsoft.Win32;

namespace Twinphone
{
    internal static class Install
    {
        private static string KeyName { get { return Program.Test ? "Twinphone-Test" : "Twinphone"; } }
        private static string UninstallKey { get { return @"Software\Microsoft\Windows\CurrentVersion\Uninstall\" + KeyName; } }

        public static string LocalDir
        {
            get { return Program.Test ? Path.Combine(Program.DataDir, "local") : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Twinphone"); }
        }

        public static string DefaultTarget
        {
            get
            {
                string env = Environment.GetEnvironmentVariable("TWINPHONE_INSTALL");
                if (!string.IsNullOrEmpty(env)) return env;
                return Path.Combine(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs"), "Twinphone");
            }
        }

        private static string FlagPath { get { return Path.Combine(LocalDir, "install.ini"); } }
        public static string IconPath { get { return Path.Combine(LocalDir, "Twinphone.ico"); } }

        private static string Folder(Environment.SpecialFolder f, string test)
        {
            if (!Program.Test) return Environment.GetFolderPath(f);
            string dir = Path.Combine(Program.DataDir, test);
            Directory.CreateDirectory(dir);
            return dir;
        }

        public static string DesktopPath { get { return Path.Combine(Folder(Environment.SpecialFolder.DesktopDirectory, "test-desktop"), "Twinphone.lnk"); } }
        public static string StartMenuPath { get { return Path.Combine(Folder(Environment.SpecialFolder.Programs, "test-menu"), "Twinphone.lnk"); } }

        public static string InstalledFolder
        {
            get
            {
                try
                {
                    using (RegistryKey k = Registry.CurrentUser.OpenSubKey(UninstallKey))
                    {
                        string loc = k == null ? null : k.GetValue("InstallLocation") as string;
                        if (!string.IsNullOrEmpty(loc) && Directory.Exists(loc)) return loc;
                    }
                }
                catch { }
                return null;
            }
        }

        private static bool Same(string a, string b)
        {
            if (a == null || b == null) return false;
            try { return string.Equals(Path.GetFullPath(a).TrimEnd('\\'), Path.GetFullPath(b).TrimEnd('\\'), StringComparison.OrdinalIgnoreCase); }
            catch { return false; }
        }

        public static bool IsInstalledCopy { get { return Same(Program.AppRoot, InstalledFolder); } }

        public static bool HasPhones { get { return string.IsNullOrEmpty(Sdk.Storage) && (Directory.Exists(Sdk.Root) || (Directory.Exists(Sdk.AvdHome) && Directory.GetFileSystemEntries(Sdk.AvdHome).Length > 0)); } }

        private static bool InSetupFolder { get { return Program.AppRoot.StartsWith(LocalDir + "\\", StringComparison.OrdinalIgnoreCase); } }

        public static bool NeedsWelcome(Settings cfg)
        {
            return !Program.Packaged && !IsInstalledCopy && !File.Exists(FlagPath) && (InSetupFolder || !(cfg.Welcomed || HasPhones || !string.IsNullOrEmpty(Sdk.Storage)));
        }

        public static string SuggestedTarget
        {
            get
            {
                string d = DefaultTarget, here = Path.GetPathRoot(Program.DataDir);
                return !HasPhones || SameDrive(d) ? d : Path.Combine(here, "Twinphone");
            }
        }

        private static bool SameDrive(string target)
        {
            return string.Equals(Path.GetPathRoot(Path.GetFullPath(target)), Path.GetPathRoot(Program.DataDir), StringComparison.OrdinalIgnoreCase);
        }

        public static string Problem(string target)
        {
            if (Same(target, Program.AppRoot)) return null;
            if (Path.GetFullPath(target).StartsWith(Program.DataDir + "\\", StringComparison.OrdinalIgnoreCase)) return L.T("wInside");
            if (!HasPhones) return null;
            if (!SameDrive(target)) return L.F("wDrive", Path.GetPathRoot(Program.DataDir).TrimEnd('\\'));
            string data = Path.Combine(target, "data");
            return Directory.Exists(Path.Combine(data, "avd")) || Directory.Exists(Path.Combine(data, "sdk")) ? L.T("wTaken") : null;
        }

        public static void MarkAsked()
        {
            try
            {
                Directory.CreateDirectory(LocalDir);
                File.WriteAllText(FlagPath, "asked=true\nscript=" + Program.Script + "\n");
            }
            catch (Exception ex) { Log.Warn("Install flag: " + ex.Message); }
        }

        public static string CopyTo(string target)
        {
            if (Same(target, Program.AppRoot)) return Program.Script;
            string src = Program.AppRoot;
            Directory.CreateDirectory(Path.Combine(target, "app"));
            File.Copy(Path.Combine(src, "Twinphone.cmd"), Path.Combine(target, "Twinphone.cmd"), true);
            File.Copy(Program.Script, Path.Combine(Path.Combine(target, "app"), "Twinphone.ps1"), true);
            CopyDir(Path.Combine(src, "assets"), Path.Combine(target, "assets"));
            CopyDir(Path.Combine(src, @"app\server"), Path.Combine(target, @"app\server"));
            string data = Path.Combine(target, "data");
            Directory.CreateDirectory(data);
            foreach (string name in new[] { "settings.json", "settings.ini", "phones.ini", "pc.id" })
            {
                string f = Path.Combine(Program.DataDir, name), to = Path.Combine(data, name);
                if (File.Exists(f) && !File.Exists(to)) File.Copy(f, to);
            }
            ClearWebMark(Path.Combine(target, "app"));
            MovePhones(data);
            Log.Info("Installed to " + target);
            return Path.Combine(Path.Combine(target, "app"), "Twinphone.ps1");
        }

        private static void MovePhones(string data)
        {
            string avd = Path.Combine(data, "avd"), sdk = Path.Combine(data, "sdk");
            bool movedAvd = false;
            if (!HasPhones) return;
            StopPrograms(Program.DataDir);
            try
            {
                if (Directory.Exists(Sdk.AvdHome)) { MoveDir(Sdk.AvdHome, avd); movedAvd = true; }
                if (Directory.Exists(Sdk.Root)) MoveDir(Sdk.Root, sdk);
            }
            catch
            {
                if (movedAvd) MoveDir(avd, Sdk.AvdHome);
                throw;
            }
            if (movedAvd) FixPaths(avd);
        }

        private static void MoveDir(string from, string to)
        {
            for (int i = 0; ; i++)
            {
                try { Directory.Move(from, to); break; }
                catch (IOException) { if (i >= 20) throw; }
                catch (UnauthorizedAccessException) { if (i >= 20) throw; }
                System.Threading.Thread.Sleep(500);
            }
            Log.Info("Moved " + from + " to " + to);
        }

        public static void FixPaths(string avd)
        {
            if (!Directory.Exists(avd)) return;
            foreach (string ini in Directory.GetFiles(avd, "*.ini"))
            {
                string dir = Path.Combine(avd, Path.GetFileNameWithoutExtension(ini) + ".avd");
                if (!Directory.Exists(dir)) continue;
                string[] lines = File.ReadAllLines(ini, Encoding.UTF8);
                bool changed = false;
                for (int i = 0; i < lines.Length; i++)
                    if (lines[i].StartsWith("path=") && !Same(lines[i].Substring(5), dir)) { lines[i] = "path=" + dir; changed = true; }
                if (!changed) continue;
                File.WriteAllText(ini, string.Join("\n", lines) + "\n", new UTF8Encoding(false));
                Log.Info("Path updated in " + ini);
            }
        }

        private static void StopPrograms(string folder)
        {
            foreach (Process p in Process.GetProcesses())
            {
                try
                {
                    if (!p.MainModule.FileName.StartsWith(folder + "\\", StringComparison.OrdinalIgnoreCase)) continue;
                    Log.Info("Closing " + p.ProcessName);
                    p.Kill();
                    p.WaitForExit(5000);
                }
                catch { }
                finally { p.Dispose(); }
            }
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] private static extern bool DeleteFileW(string path);

        public static void ClearWebMark(string dir)
        {
            try
            {
                foreach (string f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories)) DeleteFileW(f + ":Zone.Identifier");
            }
            catch (Exception ex) { Log.Warn("Web mark: " + ex.Message); }
        }

        private static void CopyDir(string from, string to)
        {
            if (!Directory.Exists(from)) return;
            Directory.CreateDirectory(to);
            foreach (string f in Directory.GetFiles(from)) File.Copy(f, Path.Combine(to, Path.GetFileName(f)), true);
            foreach (string d in Directory.GetDirectories(from)) CopyDir(d, Path.Combine(to, Path.GetFileName(d)));
        }

        public static void Register(string target, string script)
        {
            try
            {
                WriteIcon(IconPath);
                string ico = Path.Combine(Path.Combine(target, "assets"), "icon.ico");
                using (RegistryKey k = Registry.CurrentUser.CreateSubKey(UninstallKey))
                {
                    k.SetValue("DisplayName", Program.Test ? "Twinphone (test)" : "Twinphone");
                    k.SetValue("DisplayVersion", Program.Version);
                    k.SetValue("Publisher", "NovaFox");
                    k.SetValue("DisplayIcon", File.Exists(ico) ? ico : IconPath);
                    k.SetValue("InstallLocation", target);
                    k.SetValue("UninstallString", "\"" + Program.LauncherExe + "\" " + Program.ArgsFor(script) + " --uninstall");
                    k.SetValue("NoModify", 1, RegistryValueKind.DWord);
                    k.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                    k.SetValue("EstimatedSize", 2560, RegistryValueKind.DWord);
                }
                Log.Info("Registered in Apps");
            }
            catch (Exception ex) { Log.Warn("Register: " + ex.Message); }
        }

        public static void Shortcuts(bool desktop, bool startMenu, string script, string root)
        {
            if (desktop) Create(DesktopPath, script, root); else Remove(DesktopPath);
            if (startMenu) Create(StartMenuPath, script, root); else Remove(StartMenuPath);
        }

        public static void RefreshShortcuts()
        {
            if (!IsInstalledCopy) return;
            try
            {
                if (File.Exists(DesktopPath)) Create(DesktopPath, Program.Script, Program.AppRoot);
                if (File.Exists(StartMenuPath)) Create(StartMenuPath, Program.Script, Program.AppRoot);
            }
            catch (Exception ex) { Log.Warn("Shortcut refresh: " + ex.Message); }
        }

        public static void Launch(string script)
        {
            Spawn("\"" + Program.LauncherExe + "\" " + Program.ArgsFor(script) + " --wait", Path.GetDirectoryName(Path.GetDirectoryName(script)));
            Log.Info("Started installed copy: " + script);
        }

        private static void Spawn(string commandLine, string dir)
        {
            try
            {
                using (ManagementClass mc = new ManagementClass("Win32_Process"))
                {
                    object[] a = { commandLine, dir, null, null };
                    mc.InvokeMethod("Create", a);
                    return;
                }
            }
            catch (Exception ex) { Log.Warn("WMI start: " + ex.Message); }
            ProcessStartInfo psi = new ProcessStartInfo("cmd.exe", "/c start \"\" " + commandLine);
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.WorkingDirectory = dir;
            Process.Start(psi);
        }

        public static void Uninstall()
        {
            string folder = InstalledFolder;
            try { Remove(DesktopPath); } catch (Exception ex) { Log.Warn(ex.Message); }
            try { Remove(StartMenuPath); } catch (Exception ex) { Log.Warn(ex.Message); }
            Startup.Set(false);
            if (!Program.Test) Firewall.Remove();
            try { Registry.CurrentUser.DeleteSubKeyTree(UninstallKey, false); } catch (Exception ex) { Log.Warn(ex.Message); }
            Log.Info("Uninstalled" + (folder != null ? " from " + folder : ""));
            List<string> targets = new List<string>();
            if (folder != null) targets.Add(folder);
            targets.Add(LocalDir);
            if (!string.IsNullOrEmpty(Sdk.Storage)) { targets.Add(Sdk.Root); targets.Add(Sdk.AvdHome); }
            StringBuilder list = new StringBuilder();
            foreach (string t in targets) list.Append(list.Length > 0 ? "," : "").Append("'").Append(t.Replace("'", "''")).Append("'");
            string cmd = "$p = " + Process.GetCurrentProcess().Id + "; try { Wait-Process -Id $p -Timeout 60 -ErrorAction SilentlyContinue } catch { }; Start-Sleep -Milliseconds 800; " +
                         "foreach ($f in @(" + list + ")) { Get-Process | Where-Object { $_.Path -and $_.Path.StartsWith($f + '\\', [StringComparison]::OrdinalIgnoreCase) } | Stop-Process -Force -ErrorAction SilentlyContinue; for ($i = 0; $i -lt 20 -and (Test-Path -LiteralPath $f); $i++) { Remove-Item -LiteralPath $f -Recurse -Force -ErrorAction SilentlyContinue; Start-Sleep -Milliseconds 500 } }" +
                         (string.IsNullOrEmpty(Sdk.Storage) ? "" : "; $h = '" + Sdk.Storage.Replace("'", "''") + "'; if ((Test-Path -LiteralPath $h) -and -not (Get-ChildItem -LiteralPath $h -Force)) { Remove-Item -LiteralPath $h -Force }");
            string encoded = Convert.ToBase64String(Encoding.Unicode.GetBytes(cmd));
            Spawn("\"" + Program.LauncherExe + "\" --headless \"" + Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe") +
                  "\" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -EncodedCommand " + encoded, Path.GetTempPath());
        }

        private static void Remove(string lnk)
        {
            if (!File.Exists(lnk)) return;
            File.Delete(lnk);
            Log.Info("Shortcut removed: " + lnk);
        }

        public static bool StoreShortcut { get { return File.Exists(DesktopPath); } }

        public static void SetStoreShortcut(bool on)
        {
            try
            {
                if (!on) { Remove(DesktopPath); return; }
                string ico = Path.Combine(Program.DataDir, "Twinphone.ico");
                WriteIcon(ico);
                Link(DesktopPath, Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "explorer.exe"),
                    "shell:AppsFolder\\" + Program.PackageFamily + "!Twinphone", Program.DataDir, ico, 1);
                Log.Info("Shortcut created: " + DesktopPath);
            }
            catch (Exception ex) { Log.Warn("Desktop shortcut: " + ex.Message); }
        }

        private static void Create(string lnk, string script, string root)
        {
            Directory.CreateDirectory(LocalDir);
            WriteIcon(IconPath);
            Link(lnk, Program.LauncherExe, Program.ArgsFor(script), root, IconPath, 7);
            Log.Info("Shortcut created: " + lnk);
        }

        private static void Link(string lnk, string target, string args, string root, string icon, int style)
        {
            Type t = Type.GetTypeFromProgID("WScript.Shell");
            object shell = Activator.CreateInstance(t);
            try
            {
                object sc = t.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { lnk });
                Type st = sc.GetType();
                st.InvokeMember("TargetPath", BindingFlags.SetProperty, null, sc, new object[] { target });
                st.InvokeMember("Arguments", BindingFlags.SetProperty, null, sc, new object[] { args });
                st.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, sc, new object[] { root });
                st.InvokeMember("Description", BindingFlags.SetProperty, null, sc, new object[] { "Twinphone" });
                st.InvokeMember("WindowStyle", BindingFlags.SetProperty, null, sc, new object[] { style });
                st.InvokeMember("IconLocation", BindingFlags.SetProperty, null, sc, new object[] { icon + ",0" });
                st.InvokeMember("Save", BindingFlags.InvokeMethod, null, sc, null);
                Marshal.FinalReleaseComObject(sc);
            }
            finally { Marshal.FinalReleaseComObject(shell); }
        }

        public static void WriteIcon(string path)
        {
            int[] sizes = { 16, 20, 24, 32, 48, 64, 256 };
            List<byte[]> images = new List<byte[]>();
            foreach (int s in sizes)
                using (Bitmap b = Icons.App(s, Mark.Ready))
                using (MemoryStream ms = new MemoryStream())
                {
                    b.Save(ms, ImageFormat.Png);
                    images.Add(ms.ToArray());
                }
            Directory.CreateDirectory(Path.GetDirectoryName(path));
            using (BinaryWriter w = new BinaryWriter(File.Create(path)))
            {
                w.Write((short)0);
                w.Write((short)1);
                w.Write((short)sizes.Length);
                int offset = 6 + 16 * sizes.Length;
                for (int i = 0; i < sizes.Length; i++)
                {
                    byte dim = (byte)(sizes[i] >= 256 ? 0 : sizes[i]);
                    w.Write(dim);
                    w.Write(dim);
                    w.Write((short)0);
                    w.Write((short)1);
                    w.Write((short)32);
                    w.Write(images[i].Length);
                    w.Write(offset);
                    offset += images[i].Length;
                }
                foreach (byte[] img in images) w.Write(img);
            }
        }

        public static void WriteStoreImages(string dir)
        {
            Directory.CreateDirectory(dir);
            Tile(dir, "StoreLogo.png", 50, 50, 1f);
            Tile(dir, "Square44x44Logo.png", 44, 44, 1f);
            foreach (int s in new[] { 16, 20, 24, 30, 32, 36, 40, 48, 60, 64, 72, 80, 96, 256 })
            {
                Tile(dir, "Square44x44Logo.targetsize-" + s + ".png", s, s, 1f);
                Tile(dir, "Square44x44Logo.targetsize-" + s + "_altform-unplated.png", s, s, 1f);
                Tile(dir, "Square44x44Logo.targetsize-" + s + "_altform-lightunplated.png", s, s, 1f);
            }
            Tile(dir, "SmallTile.png", 71, 71, 0.8f);
            Tile(dir, "Square150x150Logo.png", 150, 150, 0.66f);
            Tile(dir, "Wide310x150Logo.png", 310, 150, 0.66f);
            Tile(dir, "LargeTile.png", 310, 310, 0.66f);
            Tile(dir, "SplashScreen.png", 620, 300, 0.5f);
        }

        private static void Tile(string dir, string name, int w, int h, float part)
        {
            int s = (int)Math.Round(Math.Min(w, h) * part);
            using (Bitmap b = new Bitmap(w, h, PixelFormat.Format32bppArgb))
            using (Graphics g = Graphics.FromImage(b))
            using (Bitmap icon = Icons.App(s, Mark.Ready))
            {
                g.Clear(Color.Transparent);
                Icons.Smooth(g);
                g.DrawImage(icon, (w - s) / 2, (h - s) / 2, s, s);
                b.Save(Path.Combine(dir, name), ImageFormat.Png);
            }
        }

        public static void WriteAssets(string dir)
        {
            Directory.CreateDirectory(dir);
            using (Bitmap b = Icons.App(256, Mark.Ready)) b.Save(Path.Combine(dir, "logo.png"), ImageFormat.Png);
            WriteIcon(Path.Combine(dir, "icon.ico"));
        }
    }

    internal sealed class WelcomeForm : DialogShell
    {
        private readonly Settings cfg;
        private readonly float sc;
        private OptionRow installRow, hereRow;
        private Label pathLabel;
        private PillButton change, go;
        private Card card;
        private Toggle desktop, startMenu, startup;
        private string target = Install.SuggestedTarget;
        private readonly Action prepare;
        private bool install = true;
        public string InstalledScript;
        public bool Prepared;
        private bool busy;

        public static DialogResult Ask(Settings cfg, out string installed)
        {
            using (WelcomeForm f = new WelcomeForm(cfg, null))
            {
                f.StartPosition = FormStartPosition.CenterScreen;
                f.ShowInTaskbar = true;
                DialogResult r = f.ShowDialog();
                installed = f.InstalledScript;
                return r;
            }
        }

        public WelcomeForm(Settings cfg, Action prepare)
        {
            this.prepare = prepare;
            this.cfg = cfg;
            MonitorInfo m = Monitors.AtCursor();
            sc = Monitors.Scale(m, 600);
            Text = "Twinphone";
            Icon = Icons.MakeIcon(Math.Max(32, D(32)), Mark.Ready);
            BackColor = Theme.P.Bg;
            Build();
        }

        private int D(float v) { return (int)Math.Round(v * sc); }

        private void Build()
        {
            Palette p = Theme.P;
            int w = D(560), pad = D(28), cw = w - 2 * pad;
            ImageBox logo = new ImageBox(sc, Icons.App(D(60), Mark.Ready));
            logo.Location = new Point(pad, D(28));
            Controls.Add(logo);
            CloseButton close = new CloseButton(sc);
            close.Location = new Point(w - D(15) - close.Width, D(15));
            close.Click += delegate { DialogResult = DialogResult.Cancel; Close(); };
            Controls.Add(close);
            Label title = Ui.Text(L.T("wTitle"), Fonts.Head(22f * sc), p.Text, p.Bg);
            Label sub = Ui.Text(L.T("wSub"), Fonts.Body(14f * sc), p.Muted, p.Bg);
            int tx = logo.Right + D(18);
            int block = title.PreferredHeight + D(2) + sub.PreferredHeight;
            title.Location = new Point(tx, logo.Top + (logo.Height - block) / 2);
            sub.Location = new Point(tx + D(1), title.Top + title.PreferredHeight + D(2));
            Controls.Add(title);
            Controls.Add(sub);

            installRow = new OptionRow(sc, L.T("wInstall"), L.T(Install.HasPhones ? "wInstallMove" : "wInstallText"), true);
            installRow.Bounds = new Rectangle(pad, logo.Bottom + D(26), cw, D(122));
            installRow.Click += delegate { Pick(true); };
            Controls.Add(installRow);
            pathLabel = Ui.Text(target, Fonts.Body(12.5f * sc), p.Text, p.Surface);
            pathLabel.AutoSize = false;
            pathLabel.AutoEllipsis = true;
            change = new PillButton(sc, L.T("change"), false, delegate { ChangeTarget(); }, 34);
            change.Location = new Point(cw - D(16) - change.Width, D(74));
            pathLabel.Bounds = new Rectangle(D(50), change.Top + (change.Height - D(20)) / 2, change.Left - D(62), D(20));
            pathLabel.Click += delegate { Pick(true); };
            installRow.Controls.Add(pathLabel);
            installRow.Controls.Add(change);

            hereRow = new OptionRow(sc, L.T("wHere"), L.T("wHereText"), false);
            hereRow.Bounds = new Rectangle(pad, installRow.Bottom + D(10), cw, D(74));
            hereRow.Click += delegate { Pick(false); };
            Controls.Add(hereRow);

            card = new Card(sc);
            int row = D(54);
            card.Bounds = new Rectangle(pad, hereRow.Bottom + D(18), cw, row * 3);
            desktop = new Toggle(sc, true);
            startMenu = new Toggle(sc, true);
            startup = new Toggle(sc, cfg.StartWithWindows);
            string[] keys = { "wDesktop", "wStartMenu", "startup" };
            Toggle[] toggles = { desktop, startMenu, startup };
            for (int i = 0; i < 3; i++)
            {
                if (i > 0) card.Dividers.Add(row * i);
                Label t = Ui.Text(L.T(keys[i]), Fonts.Strong(14f * sc), p.Text, p.Surface);
                t.Location = new Point(D(20), row * i + (row - t.PreferredHeight) / 2);
                toggles[i].Location = new Point(cw - D(20) - toggles[i].Width, row * i + (row - toggles[i].Height) / 2);
                card.Controls.Add(t);
                card.Controls.Add(toggles[i]);
            }
            Controls.Add(card);

            go = new PillButton(sc, L.T("wContinue"), true, delegate { Confirm(); }, 44);
            go.Location = new Point(pad + cw - go.Width, card.Bottom + D(24));
            Controls.Add(go);
            Label version = Ui.Text(L.F("versionLabel", Program.Version), Fonts.Body(13f * sc), p.Muted, p.Bg);
            version.Location = new Point(pad + D(2), go.Top + (go.Height - version.PreferredHeight) / 2);
            Controls.Add(version);
            ClientSize = new Size(w, go.Bottom + D(26));
            ActiveControl = go;
        }

        private void Pick(bool inst)
        {
            install = inst;
            installRow.Selected = inst;
            hereRow.Selected = !inst;
            installRow.Sync();
            hereRow.Sync();
            change.Enabled = inst;
            change.Invalidate();
            pathLabel.ForeColor = inst ? Theme.P.Text : Theme.P.Faint;
            string text = L.T(inst ? "wContinue" : "wStart");
            if (go.Text != text)
            {
                int right = go.Right;
                Control parent = go.Parent;
                PillButton n = new PillButton(sc, text, true, delegate { Confirm(); }, 44);
                n.Location = new Point(right - n.Width, go.Top);
                parent.Controls.Remove(go);
                go.Dispose();
                go = n;
                parent.Controls.Add(go);
                ActiveControl = go;
            }
        }

        protected override void OnShown(EventArgs e)
        {
            base.OnShown(e);
            Pick(true);
            Activate();
        }

        private void ChangeTarget()
        {
            using (FolderBrowserDialog d = new FolderBrowserDialog())
            {
                d.Description = L.T("pickInstall");
                d.SelectedPath = Directory.Exists(Path.GetDirectoryName(target)) ? Path.GetDirectoryName(target) : "";
                if (d.ShowDialog(this) != DialogResult.OK) return;
                target = Path.GetFileName(d.SelectedPath).Equals("Twinphone", StringComparison.OrdinalIgnoreCase) ? d.SelectedPath : Path.Combine(d.SelectedPath, "Twinphone");
                pathLabel.Text = target;
                Pick(true);
            }
        }

        private void SetBusy(bool on)
        {
            busy = on;
            foreach (Control c in Controls) c.Enabled = !on;
            if (!on) return;
            int right = go.Right;
            Controls.Remove(go);
            go.Dispose();
            go = new PillButton(sc, L.T("wBusy"), true, delegate { }, 44);
            go.Location = new Point(right - go.Width, card.Bottom + D(24));
            go.Enabled = false;
            Controls.Add(go);
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (busy && e.CloseReason == CloseReason.UserClosing) e.Cancel = true;
            base.OnFormClosing(e);
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            return busy || base.ProcessCmdKey(ref msg, keyData);
        }

        private void Confirm()
        {
            string problem = install ? Install.Problem(target) : null;
            if (problem != null) { Dialogs.Info(this, L.T("installTitle"), problem); return; }
            cfg.StartWithWindows = startup.Checked;
            cfg.Welcomed = true;
            cfg.Save();
            bool d = desktop.Checked, m = startMenu.Checked;
            SetBusy(true);
            System.Threading.Thread t = new System.Threading.Thread(delegate()
            {
                Exception error = null;
                try
                {
                    if (install)
                    {
                        if (prepare != null) { Prepared = true; prepare(); }
                        string script = Install.CopyTo(target);
                        Install.Register(target, script);
                        Install.Shortcuts(d, m, script, target);
                        InstalledScript = Same(script, Program.Script) ? null : script;
                    }
                    else Install.Shortcuts(d, m, Program.Script, Program.AppRoot);
                    Install.MarkAsked();
                }
                catch (Exception ex) { error = ex; }
                BeginInvoke((Action)delegate { Done(error); });
            });
            t.SetApartmentState(System.Threading.ApartmentState.STA);
            t.IsBackground = true;
            t.Start();
        }

        private void Done(Exception error)
        {
            busy = false;
            if (error != null)
            {
                Log.Error("Install: " + error);
                Dialogs.Info(this, L.T("installTitle"), L.F("wError", error.Message));
                if (!Prepared) { SetBusy(false); Pick(install); return; }
            }
            DialogResult = error == null ? DialogResult.OK : DialogResult.Abort;
            Close();
        }

        private static bool Same(string a, string b)
        {
            try { return string.Equals(Path.GetFullPath(a), Path.GetFullPath(b), StringComparison.OrdinalIgnoreCase); }
            catch { return false; }
        }

    }

    internal sealed class OptionRow : Painted
    {
        private readonly string title, text;
        public bool Selected;

        public OptionRow(float sc, string title, string text, bool selected) : base(sc)
        {
            this.title = title;
            this.text = text;
            Selected = selected;
            SetStyle(ControlStyles.Selectable, false);
            Sync();
        }

        public Color Fill { get { Palette p = Theme.P; return Selected ? p.OrangeSoft : (Hover ? p.HoverFill : p.Surface); } }

        public void Sync()
        {
            Color f = Fill;
            BackColor = f;
            foreach (Control c in Controls) if (c is Label) c.BackColor = f;
            Invalidate(true);
        }

        protected override void OnControlAdded(ControlEventArgs e)
        {
            base.OnControlAdded(e);
            e.Control.MouseEnter += delegate { Sync(); };
            e.Control.MouseLeave += delegate { Sync(); };
            if (e.Control is Label) e.Control.BackColor = Fill;
        }

        protected override void OnMouseEnter(EventArgs e) { base.OnMouseEnter(e); Sync(); }
        protected override void OnMouseLeave(EventArgs e) { base.OnMouseLeave(e); Hover = IsHandleCreated && ClientRectangle.Contains(PointToClient(Cursor.Position)); Sync(); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            RectangleF r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
            using (System.Drawing.Drawing2D.GraphicsPath path = Icons.Rounded(r, 14 * Sc))
            using (SolidBrush br = new SolidBrush(Fill))
            using (Pen pen = new Pen(Selected ? p.Orange : p.Border, Selected ? 1.6f * Sc : Math.Max(1f, Sc)))
            {
                g.FillPath(br, path);
                g.DrawPath(pen, path);
            }
            RectangleF dot = new RectangleF(D(18), D(17), D(20), D(20));
            using (Pen pen = new Pen(Selected ? p.Orange : p.Faint, 1.8f * Sc)) g.DrawEllipse(pen, dot);
            if (Selected) using (SolidBrush br = new SolidBrush(p.Orange)) g.FillEllipse(br, RectangleF.Inflate(dot, -D(5), -D(5)));
            TextRenderer.DrawText(g, title, Fonts.Strong(15f * Sc), new Rectangle(D(50), D(14), Width - D(64), D(24)), p.Text,
                TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.VerticalCenter);
            TextRenderer.DrawText(g, text, Fonts.Body(13f * Sc), new Rectangle(D(50), D(40), Width - D(64), D(22)), p.Muted,
                TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.VerticalCenter | TextFormatFlags.EndEllipsis);
        }
    }
}
