$ErrorActionPreference = 'Stop'
$scriptPath = $MyInvocation.MyCommand.Path
$splash = $null
$argList = @($args)
$quiet = @('--selftest', '--servetest', '--render-ui', '--store-images', '--store-shots', '--exit', '--write-assets', '--uninstall', '--autostart') | Where-Object { $argList -contains $_ }

function Show-Splash {
    if ($env:TWINPHONE_HOME) { $mutex = 'Local\Twinphone-test' } else { $mutex = 'Local\Twinphone-6c1f2e88' }
    $existing = $null
    if ([System.Threading.Mutex]::TryOpenExisting($mutex, [ref]$existing)) { $existing.Dispose(); return $null }
    $ab = [AppDomain]::CurrentDomain.DefineDynamicAssembly((New-Object Reflection.AssemblyName 'TwinphoneSplash'), 'Run')
    $tb = $ab.DefineDynamicModule('TwinphoneSplash').DefineType('TwinphoneSplash.Native', 'Public,Class')
    [void]$tb.DefinePInvokeMethod('SetProcessDpiAwarenessContext', 'user32.dll', 'Public,Static,PinvokeImpl', 'Standard', [bool], [Type[]]@([IntPtr]), 'Winapi', 'Auto')
    [void]$tb.DefinePInvokeMethod('DwmSetWindowAttribute', 'dwmapi.dll', 'Public,Static,PinvokeImpl', 'Standard', [int], [Type[]]@([IntPtr], [int], [int].MakeByRefType(), [int]), 'Winapi', 'Auto')
    $native = $tb.CreateType()
    try { [void]$native::SetProcessDpiAwarenessContext([IntPtr](-4)) } catch { }
    $root = Split-Path -Parent (Split-Path -Parent $scriptPath)
    $assets = Join-Path $root 'assets'
    $g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
    $sc = $g.DpiX / 96.0
    $g.Dispose()
    $fonts = New-Object System.Drawing.Text.PrivateFontCollection
    foreach ($f in 'Poppins-SemiBold.ttf', 'Inter-Regular.ttf') {
        $p = Join-Path $assets ('fonts\' + $f)
        if (Test-Path $p) { $fonts.AddFontFile($p) }
    }
    $head = 'Segoe UI Semibold'; $body = 'Segoe UI'
    foreach ($fam in $fonts.Families) {
        if ($fam.Name -like '*Poppins*') { $head = $fam }
        if ($fam.Name -like '*Inter*') { $body = $fam }
    }
    $charcoal = [System.Drawing.Color]::FromArgb(32, 37, 43)
    $form = New-Object System.Windows.Forms.Form
    $form.FormBorderStyle = 'None'
    $form.StartPosition = 'CenterScreen'
    $form.ShowInTaskbar = $true
    $form.Text = 'Twinphone'
    $form.BackColor = $charcoal
    $form.ClientSize = New-Object System.Drawing.Size ([int](360 * $sc)), ([int](250 * $sc))
    $ico = Join-Path $assets 'icon.ico'
    if (Test-Path $ico) { $form.Icon = New-Object System.Drawing.Icon $ico }
    $logoPath = Join-Path $assets 'logo.png'
    if (Test-Path $logoPath) {
        $logo = New-Object System.Windows.Forms.PictureBox
        $logo.SizeMode = 'Zoom'
        $logo.Image = [System.Drawing.Image]::FromFile($logoPath)
        $logo.Size = New-Object System.Drawing.Size ([int](72 * $sc)), ([int](72 * $sc))
        $logo.Location = New-Object System.Drawing.Point ([int](($form.ClientSize.Width - $logo.Width) / 2)), ([int](40 * $sc))
        $form.Controls.Add($logo)
    }
    $title = New-Object System.Windows.Forms.Label
    $title.UseCompatibleTextRendering = $true
    $title.Text = 'Twinphone'
    $title.ForeColor = [System.Drawing.Color]::FromArgb(245, 243, 239)
    $title.Font = New-Object System.Drawing.Font($head, [single](20 * $sc), [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $title.TextAlign = 'MiddleCenter'
    $title.SetBounds(0, [int](122 * $sc), $form.ClientSize.Width, [int](34 * $sc))
    $form.Controls.Add($title)
    $sub = New-Object System.Windows.Forms.Label
    $sub.UseCompatibleTextRendering = $true
    $sub.Text = if ([Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName -eq 'fr') { 'Chargement...' } else { 'Loading...' }
    $sub.ForeColor = [System.Drawing.Color]::FromArgb(163, 170, 177)
    $sub.Font = New-Object System.Drawing.Font($body, [single](13 * $sc), [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $sub.TextAlign = 'MiddleCenter'
    $sub.SetBounds(0, [int](158 * $sc), $form.ClientSize.Width, [int](22 * $sc))
    $form.Controls.Add($sub)
    $novaPath = Join-Path $assets 'nova.png'
    $powered = New-Object System.Windows.Forms.Label
    $powered.UseCompatibleTextRendering = $true
    $powered.Text = 'Powered by Nova'
    $powered.ForeColor = [System.Drawing.Color]::FromArgb(111, 118, 126)
    $powered.Font = New-Object System.Drawing.Font($body, [single](11.5 * $sc), [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $powered.AutoSize = $true
    $form.Controls.Add($powered)
    $pw = $powered.PreferredWidth
    $nw = [int](18 * $sc)
    $x = [int](($form.ClientSize.Width - $pw - $nw - 6 * $sc) / 2)
    $y = [int](212 * $sc)
    if (Test-Path $novaPath) {
        $nova = New-Object System.Windows.Forms.PictureBox
        $nova.SizeMode = 'Zoom'
        $nova.Image = [System.Drawing.Image]::FromFile($novaPath)
        $nova.SetBounds($x, $y, $nw, $nw)
        $form.Controls.Add($nova)
        $x += $nw + [int](6 * $sc)
    }
    $powered.Location = New-Object System.Drawing.Point $x, ([int]($y + ($nw - $powered.PreferredHeight) / 2))
    $form.Show()
    try {
        $round = 2
        [void]$native::DwmSetWindowAttribute($form.Handle, 33, [ref]$round, 4)
        $dark = 1
        [void]$native::DwmSetWindowAttribute($form.Handle, 20, [ref]$dark, 4)
    } catch { }
    $form.Refresh()
    [System.Windows.Forms.Application]::DoEvents()
    return $form
}

$sources = @(
@'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Text;
using System.Threading;

namespace Twinphone
{
    internal sealed class Bridge
    {
        public const int Version = 1;
        private readonly Settings cfg;
        private readonly DeviceManager dm;
        private readonly object gate = new object();
        private readonly Dictionary<string, Session> sessions = new Dictionary<string, Session>();
        private TcpListener listener;
        private UdpClient udp;
        private volatile bool running;
        private int wrongCodes;
        public const int DiscoveryPort = 27191;
        public string PairCode { get; private set; }
        public string ListenError { get; private set; }
        public event Action Changed;

        public Bridge(Settings cfg, DeviceManager dm)
        {
            this.cfg = cfg;
            this.dm = dm;
            NewCode();
        }

        public void NewCode()
        {
            byte[] b = new byte[4];
            using (RandomNumberGenerator rng = RandomNumberGenerator.Create()) rng.GetBytes(b);
            PairCode = Program.Demo ? "482913" : ((BitConverter.ToUInt32(b, 0) % 900000) + 100000).ToString();
            Raise();
        }

        private void Raise()
        {
            Action h = Changed;
            if (h != null) h();
        }

        public List<Session> Sessions()
        {
            lock (gate)
            {
                List<Session> l = new List<Session>();
                foreach (Session s in sessions.Values) if (s.Live) l.Add(s);
                return l;
            }
        }

        public static bool PortFree(int port)
        {
            foreach (IPEndPoint e in IPGlobalProperties.GetIPGlobalProperties().GetActiveTcpListeners()) if (e.Port == port) return false;
            return true;
        }

        public void Restart()
        {
            End();
            ListenError = null;
            listener = null;
            udp = null;
            Begin();
            Raise();
        }

        public void Begin()
        {
            running = true;
            try
            {
                listener = new TcpListener(IPAddress.Any, cfg.Port);
                listener.Start();
                NoInherit.Apply(listener.Server);
                TcpListener l = listener;
                Thread t = new Thread(delegate() { AcceptLoop(l); });
                t.IsBackground = true;
                t.Start();
                Log.Info("Listening for phones on port " + cfg.Port);
            }
            catch (Exception ex)
            {
                ListenError = ex.Message;
                Log.Error("Could not listen on port " + cfg.Port + ": " + ex.Message);
            }
            try
            {
                udp = new UdpClient();
                udp.Client.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.ReuseAddress, true);
                udp.Client.Bind(new IPEndPoint(IPAddress.Any, cfg.Temporary ? cfg.Port + 1 : DiscoveryPort));
                NoInherit.Apply(udp.Client);
                UdpClient u = udp;
                Thread t = new Thread(delegate() { DiscoveryLoop(u); });
                t.IsBackground = true;
                t.Start();
            }
            catch (Exception ex) { Log.Error("Discovery unavailable: " + ex.Message); }
        }

        public void End()
        {
            running = false;
            try { if (listener != null) listener.Stop(); } catch { }
            try { if (udp != null) udp.Close(); } catch { }
            foreach (Session s in Sessions()) s.Close("quit");
        }

        public static string PcName
        {
            get { return Program.Demo ? "MY-PC" : Environment.MachineName; }
        }

        public static List<string> Addresses()
        {
            List<string> list = new List<string>();
            if (Program.Demo) { list.Add("192.168.1.20"); return list; }
            try
            {
                foreach (NetworkInterface ni in NetworkInterface.GetAllNetworkInterfaces())
                {
                    if (ni.OperationalStatus != OperationalStatus.Up || ni.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;
                    string desc = (ni.Description + " " + ni.Name).ToLowerInvariant();
                    if (desc.Contains("virtual") || desc.Contains("hyper-v") || desc.Contains("vethernet") || desc.Contains("mumu") || desc.Contains("vmware") || desc.Contains("virtualbox")) continue;
                    foreach (UnicastIPAddressInformation a in ni.GetIPProperties().UnicastAddresses)
                    {
                        if (a.Address.AddressFamily != AddressFamily.InterNetwork) continue;
                        string ip = a.Address.ToString();
                        if (ip.StartsWith("169.254.")) continue;
                        if (desc.Contains("tailscale") || ip.StartsWith("100.")) list.Add(ip);
                        else list.Insert(0, ip);
                    }
                }
            }
            catch { }
            return list;
        }

        private void DiscoveryLoop(UdpClient udp)
        {
            while (running)
            {
                try
                {
                    IPEndPoint from = new IPEndPoint(IPAddress.Any, 0);
                    byte[] data = udp.Receive(ref from);
                    string msg = Encoding.UTF8.GetString(data);
                    if (!msg.StartsWith("TWINPHONE?")) continue;
                    JObj o = new JObj().Put("t", "pc").Put("name", PcName).Put("port", cfg.Port).Put("v", Version).Put("id", PcId);
                    byte[] reply = Encoding.UTF8.GetBytes("TWINPHONE!" + Json.Write(o));
                    udp.Send(reply, reply.Length, from);
                }
                catch (Exception ex)
                {
                    if (!running || udp != this.udp) return;
                    Log.Warn("Discovery: " + ex.Message);
                    Thread.Sleep(500);
                }
            }
        }

        private static string pcId;
        public static string PcId
        {
            get
            {
                if (pcId != null) return pcId;
                string file = Path.Combine(Program.DataDir, "pc.id");
                try
                {
                    if (File.Exists(file)) pcId = File.ReadAllText(file).Trim();
                    if (string.IsNullOrEmpty(pcId))
                    {
                        pcId = Guid.NewGuid().ToString("N").Substring(0, 16);
                        Directory.CreateDirectory(Program.DataDir);
                        File.WriteAllText(file, pcId);
                    }
                }
                catch { pcId = "pc"; }
                return pcId;
            }
        }

        public static bool Nearby(IPAddress a)
        {
            byte[] b = a.GetAddressBytes();
            if (b.Length != 4) return false;
            return b[0] == 10 || b[0] == 127 || (b[0] == 172 && (b[1] & 0xF0) == 16) || (b[0] == 192 && b[1] == 168) || (b[0] == 169 && b[1] == 254) || (b[0] == 100 && (b[1] & 0xC0) == 64);
        }

        private void AcceptLoop(TcpListener listener)
        {
            while (running)
            {
                try
                {
                    TcpClient c = listener.AcceptTcpClient();
                    NoInherit.Apply(c.Client);
                    if (Program.Packaged && !Nearby(((IPEndPoint)c.Client.RemoteEndPoint).Address))
                    {
                        Log.Warn("Refused an address outside the local network");
                        c.Close();
                        continue;
                    }
                    Thread t = new Thread(delegate() { Handle(c); });
                    t.IsBackground = true;
                    t.Start();
                }
                catch (Exception ex)
                {
                    if (!running || listener != this.listener) return;
                    Log.Warn("Accept: " + ex.Message);
                    Thread.Sleep(200);
                }
            }
        }

        internal static string ReadLine(Stream s, int max)
        {
            List<byte> buf = new List<byte>();
            while (true)
            {
                int b = s.ReadByte();
                if (b < 0) return buf.Count == 0 ? null : Encoding.UTF8.GetString(buf.ToArray());
                if (b == '\n') return Encoding.UTF8.GetString(buf.ToArray()).TrimEnd('\r');
                buf.Add((byte)b);
                if (buf.Count > max) throw new IOException("Line too long");
            }
        }

        private void Handle(TcpClient c)
        {
            string remote = "?";
            try
            {
                remote = ((IPEndPoint)c.Client.RemoteEndPoint).Address.ToString();
                c.NoDelay = true;
                NetworkStream s = c.GetStream();
                s.ReadTimeout = 15000;
                string first = ReadLine(s, 65536);
                if (first == null) { c.Close(); return; }
                if (first.StartsWith("TWIN1 STREAM "))
                {
                    string[] f = first.Split(' ');
                    Session target = null;
                    if (f.Length >= 4) lock (gate) sessions.TryGetValue(f[2], out target);
                    if (target == null || !target.Attach(f[3], c)) { c.Close(); }
                    return;
                }
                JObj hello = Json.Parse(first);
                Main(c, s, hello, remote);
            }
            catch (Exception ex)
            {
                Log.Warn("Connection from " + remote + ": " + ex.Message);
                try { c.Close(); } catch { }
            }
        }

        private static void Send(NetworkStream s, JObj o)
        {
            byte[] b = Encoding.UTF8.GetBytes(Json.Write(o) + "\n");
            lock (s) s.Write(b, 0, b.Length);
        }

        private JObj DeviceList()
        {
            List<object> l = new List<object>();
            foreach (VirtualPhone p in dm.Snapshot())
            {
                if (p.Pending) continue;
                string state = p.State == DevState.On ? "on" : p.State == DevState.Starting ? "starting" : p.State == DevState.Stopping ? "stopping" : "off";
                l.Add(new JObj().Put("id", p.Id).Put("name", p.Name).Put("detail", p.Detail()).Put("state", state).Put("external", p.External).Put("inUse", p.InUse));
            }
            return new JObj().Put("t", "devices").Put("list", l).Put("last", cfg.LastDevice);
        }

        private void Main(TcpClient c, NetworkStream s, JObj hello, string remote)
        {
            string t = hello.Str("t");
            PairedPhone phone = null;
            if (t == "pair")
            {
                string code = (hello.Str("code") ?? "").Replace(" ", "");
                if (!cfg.AllowPairing || code.Length == 0 || code != PairCode)
                {
                    Log.Warn((cfg.AllowPairing ? "Wrong pairing code from " : "Pairing is off, refused ") + remote);
                    if (cfg.AllowPairing && Interlocked.Increment(ref wrongCodes) >= 10)
                    {
                        wrongCodes = 0;
                        NewCode();
                        Log.Warn("Too many wrong codes, new pairing code");
                    }
                    Thread.Sleep(1200);
                    Send(s, new JObj().Put("t", "denied").Put("reason", cfg.AllowPairing ? "code" : "closed"));
                    c.Close();
                    return;
                }
                wrongCodes = 0;
                string token = Phones.Add(hello.Str("name"));
                phone = Phones.Check(token);
                Log.Info("Paired with " + phone.Name + " at " + remote);
                NewCode();
                Send(s, new JObj().Put("t", "welcome").Put("token", token).Put("pc", PcName).Put("id", PcId).Put("v", Version));
            }
            else if (t == "hello")
            {
                phone = Phones.Check(hello.Str("token"));
                if (phone == null)
                {
                    Send(s, new JObj().Put("t", "denied").Put("reason", "token"));
                    c.Close();
                    return;
                }
                Send(s, new JObj().Put("t", "welcome").Put("pc", PcName).Put("id", PcId).Put("v", Version));
            }
            else { c.Close(); return; }

            Log.Info(phone.Name + " connected from " + remote);
            s.ReadTimeout = 60000;
            Session session = null;
            Action onChange = delegate { try { Send(s, DeviceList()); } catch { } };
            dm.Changed += onChange;
            try
            {
                Send(s, DeviceList());
                while (true)
                {
                    string line = ReadLine(s, 65536);
                    if (line == null) break;
                    JObj m = Json.Parse(line);
                    string type = m.Str("t");
                    if (type == "ping") Send(s, new JObj().Put("t", "pong"));
                    else if (type == "list") Send(s, DeviceList());
                    else if (type == "start")
                    {
                        if (session != null) { session.Close("restart"); session = null; }
                        session = OpenSession(c, s, phone, m);
                    }
                    else if (type == "rotate" && session != null) session.Rotate(m.Int("r", 0));
                    else if (type == "stopStream" && session != null) { session.Close("stop"); session = null; }
                    else if (type == "power")
                    {
                        VirtualPhone p = dm.Find(m.Str("id"));
                        if (p != null && !p.External)
                        {
                            if (m.Bool("on", true)) dm.StartAsync(p); else dm.StopAsync(p);
                        }
                    }
                    else if (type == "bye") break;
                    if (session != null && !session.Live && session.Ended) session = null;
                }
            }
            catch (Exception ex)
            {
                if (!(ex is IOException)) Log.Warn(phone.Name + ": " + ex.Message);
            }
            finally
            {
                dm.Changed -= onChange;
                if (session != null) session.Close("disconnected");
                try { c.Close(); } catch { }
                Log.Info(phone.Name + " disconnected");
                Raise();
            }
        }

        private Session OpenSession(TcpClient c, NetworkStream s, PairedPhone phone, JObj m)
        {
            VirtualPhone vp = dm.Find(m.Str("id"));
            if (vp == null)
            {
                Send(s, new JObj().Put("t", "error").Put("reason", "missing"));
                return null;
            }
            foreach (Session other in Sessions())
                if (other.Device == vp) other.Close("taken");
            Session ss = new Session(this, dm, vp, phone, s, m);
            lock (gate) sessions[ss.Sid] = ss;
            Thread t = new Thread(delegate()
            {
                try { ss.Run(); }
                catch (Exception ex)
                {
                    Log.Error("Session on " + vp.Name + ": " + ex.Message);
                    try { Send(s, new JObj().Put("t", "error").Put("reason", "start").Put("message", ex.Message)); } catch { }
                    ss.Close("error");
                }
            });
            t.IsBackground = true;
            t.Start();
            return ss;
        }

        internal void Forget(Session ss)
        {
            lock (gate) sessions.Remove(ss.Sid);
            Raise();
        }

        internal void Touch()
        {
            Raise();
        }

        internal static void SendTo(NetworkStream s, JObj o)
        {
            Send(s, o);
        }
    }

    internal sealed class Session
    {
        private readonly Bridge bridge;
        private readonly DeviceManager dm;
        public readonly VirtualPhone Device;
        public readonly PairedPhone Phone;
        private readonly NetworkStream main;
        private readonly JObj opts;
        public readonly string Sid;
        private readonly bool audio;
        private Process server, typing;
        private int fwd;
        private string link;
        private TcpClient lv, la, lc;
        private TcpClient pv, pa, pc;
        private readonly ManualResetEvent attached = new ManualResetEvent(false);
        private volatile bool closed;
        public bool Live { get; private set; }
        public bool Ended { get { return closed; } }

        public Session(Bridge bridge, DeviceManager dm, VirtualPhone device, PairedPhone phone, NetworkStream main, JObj opts)
        {
            this.bridge = bridge;
            this.dm = dm;
            Device = device;
            Phone = phone;
            this.main = main;
            this.opts = opts;
            audio = opts.Bool("audio", true);
            byte[] b = new byte[4];
            using (RandomNumberGenerator rng = RandomNumberGenerator.Create()) rng.GetBytes(b);
            Sid = (BitConverter.ToUInt32(b, 0) & 0x7FFFFFFF).ToString("x8");
        }

        private void Status(string s)
        {
            try { Bridge.SendTo(main, new JObj().Put("t", "status").Put("s", s)); } catch { }
        }

        public void Run()
        {
            Log.Info("Session " + Sid + ": " + Phone.Name + " opens " + Device.Name);
            if (Device.State != DevState.On)
            {
                if (Device.External) throw new Exception(L.T("errOffline"));
                Status("booting");
                dm.Start(Device, Status);
            }
            if (closed) return;
            string serial = Device.Serial;
            if (serial == null) throw new Exception(L.T("errOffline"));
            Status("connecting");

            string quality = opts.Str("quality") ?? "balanced";
            int maxDim = quality == "best" ? 2400 : quality == "saver" ? 1280 : 1920;
            int bitrate = quality == "best" ? 16000000 : quality == "saver" ? 3000000 : 8000000;
            int fps = Math.Max(15, Math.Min(120, opts.Int("fps", 60)));
            string codec = opts.Str("codec") == "h265" ? "h265" : "h264";
            int maxSize = 0;

            if (!Device.External)
            {
                int w = opts.Int("w", 1080), h = opts.Int("h", 2400), dpi = opts.Int("dpi", 420);
                int a = Math.Min(w, h), b = Math.Max(w, h);
                double scale = Math.Min(1.0, (double)maxDim / b);
                int sw = Math.Max(480, (int)Math.Round(a * scale / 8) * 8);
                int sh = Math.Max(800, (int)Math.Round(b * scale / 8) * 8);
                int sd = Math.Max(120, (int)Math.Round(dpi * scale * opts.Int("zoom", 100) / 100.0));
                string cur = Adb.Shell(serial, "wm size", 8000);
                if (!cur.Contains(sw + "x" + sh)) Adb.Shell(serial, "wm size " + sw + "x" + sh, 10000);
                Adb.Shell(serial, "wm density " + sd, 10000);
                Adb.Shell(serial, "wm user-rotation lock " + (opts.Int("r", 0) & 3), 8000);
                Adb.Shell(serial, "input keyevent KEYCODE_WAKEUP", 8000);
                Log.Info("Display set to " + sw + "x" + sh + " at " + sd + " dpi");
            }
            else maxSize = maxDim;

            string jar = Path.Combine(Program.AppDir, @"server\twin-server.jar");
            link = Device.External ? serial : Adb.EnsureNet(serial);
            string pushed = Adb.Run("-s " + link + " push \"" + jar + "\" /data/local/tmp/twin-server.jar", 30000);
            if (!pushed.Contains("pushed")) throw new Exception("Push failed: " + pushed.Trim());
            string fo = Adb.Run("-s " + link + " forward tcp:0 localabstract:scrcpy_" + Sid, 10000).Trim();
            if (!int.TryParse(fo, out fwd)) throw new Exception("Forward failed: " + fo);

            string args = "-s " + link + " shell CLASSPATH=/data/local/tmp/twin-server.jar app_process / com.genymobile.scrcpy.Server " + Program.ServerVersion +
                          " scid=" + Sid + " log_level=info tunnel_forward=true video_codec=" + codec + " video_bit_rate=" + bitrate +
                          " max_fps=" + fps + " max_size=" + maxSize + " stay_awake=true power_on=true clipboard_autosync=true" +
                          (audio ? " audio=true audio_codec=aac audio_bit_rate=128000 audio_source=output" : " audio=false") +
                          " video_codec_options=i-frame-interval:int=10";
            server = Adb.Start(args);

            DateTime until = DateTime.Now.AddSeconds(45);
            while (true)
            {
                if (closed) return;
                if (server.HasExited) throw new Exception("The stream server stopped");
                if (DateTime.Now > until) throw new Exception("The stream server did not answer");
                TcpClient t = new TcpClient();
                NoInherit.Apply(t.Client);
                try
                {
                    t.NoDelay = true;
                    t.Connect(IPAddress.Loopback, fwd);
                    t.ReceiveTimeout = 1500;
                    int d = t.GetStream().ReadByte();
                    if (d >= 0) { lv = t; break; }
                }
                catch { }
                t.Close();
                Thread.Sleep(150);
            }
            lv.ReceiveTimeout = 0;
            if (audio) { la = new TcpClient(); NoInherit.Apply(la.Client); la.NoDelay = true; la.Connect(IPAddress.Loopback, fwd); }
            lc = new TcpClient();
            NoInherit.Apply(lc.Client);
            lc.NoDelay = true;
            lc.Connect(IPAddress.Loopback, fwd);
            byte[] meta = new byte[64];
            ReadFully(lv.GetStream(), meta);
            string name = Encoding.UTF8.GetString(meta).TrimEnd('\0');

            Live = true;
            Device.InUse = true;
            bridge.Touch();
            Bridge.SendTo(main, new JObj().Put("t", "ready").Put("sid", Sid).Put("name", Device.Name).Put("model", name).Put("audio", audio));
            if (!attached.WaitOne(20000) || closed)
            {
                Close("no streams");
                return;
            }
            Log.Info("Session " + Sid + " streaming");
            Relay(lv, pv, "video", 1 << 20, true);
            if (audio) Relay(la, pa, "audio", 96 << 10, false);
            Pump(lc, pc, "control-down");
            Pump(pc, lc, "control-up");
            if (Device.External || Program.PhoneKeyboard) WatchTyping();
        }

        private void WatchTyping()
        {
            ProcessStartInfo psi = new ProcessStartInfo(Sdk.Adb, "-P " + Adb.ServerPort + " -s " + link +
                " shell \"while echo $(dumpsys input_method 2>/dev/null | grep -m1 -o 'mInputShown=[a-z]*'); do sleep 0.4; done\"");
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.RedirectStandardOutput = true;
            bool shown = false;
            Process p = Process.Start(psi);
            p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e)
            {
                if (e.Data == null || closed) return;
                bool now = e.Data.Contains("=true");
                if (now == shown) return;
                shown = now;
                try { Bridge.SendTo(main, new JObj().Put("t", "ime").Put("on", now)); } catch { }
            };
            p.BeginOutputReadLine();
            typing = p;
            if (closed) StopTyping();
        }

        private void StopTyping()
        {
            try { if (typing != null && !typing.HasExited) typing.Kill(); } catch { }
        }

        public bool Attach(string kind, TcpClient c)
        {
            if (closed) return false;
            c.NoDelay = true;
            c.GetStream().ReadTimeout = Timeout.Infinite;
            lock (this)
            {
                if (kind == "video" && pv == null) pv = c;
                else if (kind == "audio" && pa == null && audio) pa = c;
                else if (kind == "control" && pc == null) pc = c;
                else return false;
                if (pv != null && pc != null && (pa != null || !audio)) attached.Set();
            }
            return true;
        }

        private static void ReadFully(Stream s, byte[] b)
        {
            ReadFully(s, b, 0, b.Length);
        }

        private static void ReadFully(Stream s, byte[] b, int o, int n)
        {
            int end = o + n;
            while (o < end)
            {
                int r = s.Read(b, o, end - o);
                if (r <= 0) throw new IOException("Stream closed");
                o += r;
            }
        }

        private sealed class Outbox
        {
            public readonly Queue<byte[]> Items = new Queue<byte[]>();
            public long Bytes;
            public bool Done;
        }

        private void Relay(TcpClient from, TcpClient to, string label, long limit, bool video)
        {
            Outbox box = new Outbox();
            Thread reader = new Thread(delegate()
            {
                try
                {
                    Stream a = from.GetStream();
                    byte[] id = new byte[4];
                    ReadFully(a, id);
                    lock (box) { box.Items.Enqueue(id); Monitor.PulseAll(box); }
                    bool skipping = false;
                    DateTime asked = DateTime.MinValue;
                    byte[] head = new byte[12];
                    while (!closed)
                    {
                        ReadFully(a, head);
                        byte[] packet;
                        if ((head[0] & 0x80) != 0) packet = (byte[])head.Clone();
                        else
                        {
                            int size = (head[8] << 24) | (head[9] << 16) | (head[10] << 8) | head[11];
                            if (size < 0 || size > (64 << 20)) throw new IOException("Bad packet");
                            packet = new byte[12 + size];
                            Buffer.BlockCopy(head, 0, packet, 0, 12);
                            ReadFully(a, packet, 12, size);
                        }
                        bool plain = (head[0] & 0xC0) == 0;
                        bool key = (head[0] & 0x20) != 0;
                        if (video && plain && skipping && !key) continue;
                        if (video && plain && key) skipping = false;
                        bool ask = false;
                        lock (box)
                        {
                            if (plain && box.Bytes + packet.Length > limit)
                            {
                                List<byte[]> keep = new List<byte[]>();
                                foreach (byte[] q in box.Items) if (q.Length < 12 || (q[0] & 0xC0) != 0) keep.Add(q);
                                box.Items.Clear();
                                box.Bytes = 0;
                                foreach (byte[] q in keep) { box.Items.Enqueue(q); if (q.Length >= 12) box.Bytes += q.Length; }
                                if (video && !key)
                                {
                                    skipping = true;
                                    packet = null;
                                    if ((DateTime.Now - asked).TotalSeconds > 1) { asked = DateTime.Now; ask = true; }
                                }
                            }
                            if (packet != null)
                            {
                                box.Items.Enqueue(packet);
                                box.Bytes += packet.Length;
                                Monitor.PulseAll(box);
                            }
                        }
                        if (ask)
                        {
                            Log.Info("Session " + Sid + ": phone behind, skipping to the next full frame");
                            try { Bridge.SendTo(main, new JObj().Put("t", "keyframe")); } catch { }
                        }
                    }
                }
                catch { }
                lock (box) { box.Done = true; Monitor.PulseAll(box); }
                Close(label + " ended");
            });
            Thread writer = new Thread(delegate()
            {
                try
                {
                    Stream b = to.GetStream();
                    while (!closed)
                    {
                        byte[] item = null;
                        lock (box)
                        {
                            while (box.Items.Count == 0 && !box.Done && !closed) Monitor.Wait(box, 500);
                            if (box.Items.Count > 0)
                            {
                                item = box.Items.Dequeue();
                                if (item.Length >= 12) box.Bytes -= item.Length;
                            }
                            else if (box.Done) break;
                        }
                        if (item != null) b.Write(item, 0, item.Length);
                    }
                }
                catch { }
                Close(label + " sending ended");
            });
            reader.IsBackground = true;
            writer.IsBackground = true;
            reader.Start();
            writer.Start();
        }

        private void Pump(TcpClient from, TcpClient to, string label)
        {
            Thread t = new Thread(delegate()
            {
                byte[] buf = new byte[1 << 16];
                try
                {
                    Stream a = from.GetStream(), b = to.GetStream();
                    int n;
                    while (!closed && (n = a.Read(buf, 0, buf.Length)) > 0) b.Write(buf, 0, n);
                }
                catch { }
                Close(label + " ended");
            });
            t.IsBackground = true;
            t.Start();
        }

        public void Rotate(int r)
        {
            if (Device.External || closed) return;
            string serial = Device.Serial;
            if (serial == null) return;
            ThreadPool.QueueUserWorkItem(delegate { Adb.Shell(serial, "wm user-rotation lock " + (r & 3), 8000); });
        }

        public void Close(string reason)
        {
            lock (this)
            {
                if (closed) return;
                closed = true;
            }
            Live = false;
            Device.InUse = false;
            attached.Set();
            Log.Info("Session " + Sid + " closed: " + reason);
            if (reason.EndsWith(" ended") && !reason.Contains("sending"))
            {
                StringBuilder o = Device.Output;
                if (o != null)
                {
                    string text;
                    lock (o) text = o.ToString();
                    string[] lines = text.Replace("\r", "").Split('\n');
                    int from = Math.Max(0, lines.Length - 12);
                    for (int i = from; i < lines.Length; i++) if (lines[i].Trim().Length > 0) Log.Info("emulator " + Device.Avd + " said: " + lines[i]);
                }
            }
            if (reason == "taken") { try { Bridge.SendTo(main, new JObj().Put("t", "ended").Put("reason", "taken")); } catch { } }
            foreach (TcpClient t in new[] { pv, pa, pc, lv, la, lc })
            {
                try { if (t != null) t.Close(); } catch { }
            }
            try { if (server != null && !server.HasExited) server.Kill(); } catch { }
            StopTyping();
            string serial = link ?? Device.Serial;
            int port = fwd;
            if (serial != null && port > 0) ThreadPool.QueueUserWorkItem(delegate { Adb.Run("-s " + serial + " forward --remove tcp:" + port, 8000); });
            bridge.Forget(this);
        }
    }
}
'@,
@'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

namespace Twinphone
{
    internal static class Ui
    {
        public static Label Text(string text, Font font, Color fore, Color back)
        {
            Label l = new Label();
            l.AutoSize = true;
            l.UseMnemonic = false;
            l.Margin = Padding.Empty;
            l.Padding = Padding.Empty;
            l.Font = font;
            l.ForeColor = fore;
            l.BackColor = back;
            l.Text = text;
            return l;
        }

        public static Label Centered(string text, Font font, Color fore, Color back, int width, int y)
        {
            Label l = Text(text, font, fore, back);
            l.AutoSize = false;
            l.TextAlign = ContentAlignment.TopCenter;
            Size s = TextRenderer.MeasureText(text, font, new Size(Math.Max(1, width - 12), 0), TextFormatFlags.WordBreak | TextFormatFlags.TextBoxControl);
            l.Bounds = new Rectangle(0, y, width, s.Height + 2);
            return l;
        }
    }

    internal class Pane : Panel
    {
        public Pane()
        {
            DoubleBuffered = true;
            SetStyle(ControlStyles.ResizeRedraw, true);
        }
    }

    internal sealed class Card : Pane
    {
        private readonly float sc;
        public readonly List<int> Dividers = new List<int>();

        public Card(float sc)
        {
            this.sc = sc;
            BackColor = Theme.P.Surface;
        }

        protected override void OnPaintBackground(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            Palette p = Theme.P;
            g.Clear(Parent != null ? Parent.BackColor : p.Bg);
            Icons.Smooth(g);
            RectangleF r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
            using (GraphicsPath path = Icons.Rounded(r, 14 * sc))
            using (SolidBrush br = new SolidBrush(p.Surface))
            using (Pen pen = new Pen(p.Border, Math.Max(1f, sc)))
            {
                g.FillPath(br, path);
                g.DrawPath(pen, path);
            }
            g.SmoothingMode = SmoothingMode.None;
            using (Pen pen = new Pen(p.Border, Math.Max(1f, (float)Math.Floor(sc))))
                foreach (int y in Dividers) g.DrawLine(pen, (int)(20 * sc), y, Width - (int)(20 * sc), y);
        }
    }

    internal abstract class Painted : Control
    {
        protected readonly float Sc;
        public static bool AllHover;
        protected bool Hover;

        protected Painted(float sc)
        {
            Sc = sc;
            Hover = AllHover;
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
            Cursor = Cursors.Hand;
        }

        protected int D(float v) { return (int)Math.Round(v * Sc); }

        protected Color Under { get { return Parent != null ? Parent.BackColor : Theme.P.Bg; } }

        protected Graphics Prepare(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(Under);
            Icons.Smooth(g);
            return g;
        }

        protected bool ShowRing { get { return Focused && ShowFocusCues; } }

        protected void Ring(Graphics g, RectangleF r, float radius)
        {
            using (GraphicsPath path = Icons.Rounded(r, radius))
            using (Pen pen = new Pen(Color.FromArgb(110, Theme.P.Orange), 2f * Sc))
                g.DrawPath(pen, path);
        }

        protected override void OnMouseEnter(EventArgs e) { Hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { Hover = false; Invalidate(); base.OnMouseLeave(e); }
        protected override void OnGotFocus(EventArgs e) { Invalidate(); base.OnGotFocus(e); }
        protected override void OnLostFocus(EventArgs e) { Invalidate(); base.OnLostFocus(e); }
    }

    internal sealed class Toggle : Painted
    {
        private bool on;
        public event EventHandler Changed;

        public Toggle(float sc, bool value) : base(sc)
        {
            on = value;
            Size = new Size(D(50), D(30));
        }

        public bool Checked
        {
            get { return on; }
            set { if (on != value) { on = value; Invalidate(); } }
        }

        protected override void OnClick(EventArgs e)
        {
            base.OnClick(e);
            Focus();
            Flip();
        }

        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter) { Flip(); e.Handled = true; }
            base.OnKeyDown(e);
        }

        private void Flip()
        {
            on = !on;
            Invalidate();
            EventHandler h = Changed;
            if (h != null) h(this, EventArgs.Empty);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            float m = 3 * Sc;
            RectangleF track = new RectangleF(m, m, Width - 2 * m - 1, Height - 2 * m - 1);
            Color fill = on ? (Hover ? p.OrangeHover : p.Orange) : (Hover ? p.Faint : p.Track);
            using (GraphicsPath path = Icons.Rounded(track, track.Height / 2f))
            using (SolidBrush br = new SolidBrush(fill))
                g.FillPath(br, path);
            float k = track.Height - 6 * Sc;
            float kx = on ? track.Right - 3 * Sc - k : track.X + 3 * Sc;
            using (SolidBrush br = new SolidBrush(on ? Theme.Charcoal : Color.White))
                g.FillEllipse(br, kx, track.Y + 3 * Sc, k, k);
            if (ShowRing) Ring(g, RectangleF.Inflate(track, 2 * Sc, 2 * Sc), track.Height / 2f + 2 * Sc);
        }
    }

    internal sealed class Segmented : Painted
    {
        private readonly string[] items;
        private readonly int[] widths;
        private int selected, hover = -1;
        public event EventHandler Changed;

        public Segmented(float sc, string[] items, int selected) : base(sc)
        {
            this.items = items;
            this.selected = selected;
            widths = new int[items.Length];
            int total = D(8);
            for (int i = 0; i < items.Length; i++)
            {
                widths[i] = TextRenderer.MeasureText(items[i], Fonts.Strong(13.5f * sc), Size.Empty, TextFormatFlags.NoPadding).Width + D(28);
                total += widths[i];
            }
            Size = new Size(total, D(38));
        }

        public int SelectedIndex { get { return selected; } }

        private RectangleF Segment(int i)
        {
            float x = 4 * Sc;
            for (int j = 0; j < i; j++) x += widths[j];
            return new RectangleF(x, 4 * Sc, widths[i], Height - 8 * Sc - 1);
        }

        private int HitTest(Point pt)
        {
            for (int i = 0; i < items.Length; i++) if (Segment(i).Contains(pt)) return i;
            return -1;
        }

        protected override void OnMouseMove(MouseEventArgs e)
        {
            int h = HitTest(e.Location);
            if (h != hover) { hover = h; Invalidate(); }
            base.OnMouseMove(e);
        }

        protected override void OnMouseLeave(EventArgs e) { hover = -1; base.OnMouseLeave(e); }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            int h = HitTest(e.Location);
            if (h >= 0) Select(h);
        }

        protected override bool IsInputKey(Keys keyData)
        {
            return keyData == Keys.Left || keyData == Keys.Right || base.IsInputKey(keyData);
        }

        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Left && selected > 0) { Select(selected - 1); e.Handled = true; }
            else if (e.KeyCode == Keys.Right && selected < items.Length - 1) { Select(selected + 1); e.Handled = true; }
            base.OnKeyDown(e);
        }

        private void Select(int i)
        {
            if (i == selected) return;
            selected = i;
            Invalidate();
            EventHandler h = Changed;
            if (h != null) h(this, EventArgs.Empty);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            RectangleF box = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
            using (GraphicsPath path = Icons.Rounded(box, 10 * Sc))
            using (SolidBrush br = new SolidBrush(p.Surface2))
            using (Pen pen = new Pen(p.Border, Math.Max(1f, Sc)))
            {
                g.FillPath(br, path);
                g.DrawPath(pen, path);
            }
            Font f = Fonts.Strong(13.5f * Sc);
            for (int i = 0; i < items.Length; i++)
            {
                RectangleF r = Segment(i);
                Color text = p.Muted;
                if (i == selected)
                {
                    using (GraphicsPath path = Icons.Rounded(r, 7 * Sc))
                    using (SolidBrush br = new SolidBrush(p.Orange))
                        g.FillPath(br, path);
                    text = p.OnOrange;
                }
                else if (i == hover)
                {
                    using (GraphicsPath path = Icons.Rounded(r, 7 * Sc))
                    using (SolidBrush br = new SolidBrush(p.HoverFill))
                        g.FillPath(br, path);
                    text = p.Text;
                }
                TextRenderer.DrawText(g, items[i], f, Rectangle.Round(r), text,
                    TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine);
            }
            if (ShowRing) Ring(g, RectangleF.Inflate(box, -1, -1), 10 * Sc);
        }
    }

    internal sealed class PillButton : Painted
    {
        private readonly bool primary;
        public bool Danger;

        public PillButton(float sc, string text, bool primary, EventHandler click) : this(sc, text, primary, click, 40) { }

        public PillButton(float sc, string text, bool primary, EventHandler click, int height) : base(sc)
        {
            this.primary = primary;
            Text = text;
            Font = Fonts.Strong((height < 38 ? 13f : 13.5f) * sc);
            Size s = TextRenderer.MeasureText(text, Font, Size.Empty, TextFormatFlags.NoPadding);
            Size = new Size(s.Width + D(height < 38 ? 28 : 36), D(height));
            if (click != null) Click += click;
        }

        public void Say(string text)
        {
            Text = text;
            Invalidate();
        }

        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter) { OnClick(EventArgs.Empty); e.Handled = true; }
            base.OnKeyDown(e);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            RectangleF r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
            Color fill = !Enabled ? p.HoverFill : Danger ? (Hover ? ControlPaint.Dark(p.Danger, 0.05f) : p.Danger) : primary ? (Hover ? p.OrangeHover : p.Orange) : (Hover ? p.HoverFill : p.Surface);
            using (GraphicsPath path = Icons.Rounded(r, 10 * Sc))
            using (SolidBrush br = new SolidBrush(fill))
            {
                g.FillPath(br, path);
                if (!primary && Enabled) using (Pen pen = new Pen(p.Border, Math.Max(1f, Sc))) g.DrawPath(pen, path);
            }
            TextRenderer.DrawText(g, Text, Font, ClientRectangle, !Enabled ? p.Faint : Danger ? Color.White : primary ? p.OnOrange : p.Text,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine);
            if (ShowRing) Ring(g, RectangleF.Inflate(r, -1, -1), 10 * Sc);
        }
    }

    internal sealed class TabPill : Painted
    {
        private readonly bool selected;

        public TabPill(float sc, string text, bool selected) : base(sc)
        {
            this.selected = selected;
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Text = text;
            Font = Fonts.Strong(14f * sc);
            Size s = TextRenderer.MeasureText(text, Font, Size.Empty, TextFormatFlags.NoPadding);
            Size = new Size(s.Width + D(26), D(34));
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            RectangleF r = new RectangleF(0, 0, Width - 1, Height - 1);
            if (selected || Hover)
            {
                using (GraphicsPath path = Icons.Rounded(r, 9 * Sc))
                using (SolidBrush br = new SolidBrush(selected ? p.OrangeSoft : p.HoverFill))
                    g.FillPath(br, path);
            }
            TextRenderer.DrawText(g, Text, Font, ClientRectangle, selected || Hover ? p.Text : p.Muted,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine);
            if (selected)
            {
                float w = Width * 0.36f;
                using (GraphicsPath bar = Icons.Rounded(new RectangleF((Width - w) / 2f, Height - 4 * Sc, w, 3 * Sc), 1.5f * Sc))
                using (SolidBrush br = new SolidBrush(p.Orange))
                    g.FillPath(br, bar);
            }
        }
    }

    internal sealed class CloseButton : Painted
    {
        public CloseButton(float sc) : base(sc)
        {
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Size = new Size(D(34), D(34));
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            RectangleF r = new RectangleF(0, 0, Width - 1, Height - 1);
            if (Hover)
            {
                using (GraphicsPath path = Icons.Rounded(r, 9 * Sc))
                using (SolidBrush br = new SolidBrush(p.HoverFill))
                    g.FillPath(br, path);
            }
            Icons.DrawClose(g, r, Hover ? p.Text : p.Muted, 1.7f * Sc);
        }
    }

    internal sealed class ImageBox : Painted
    {
        private readonly Image image;

        public ImageBox(float sc, Image image) : base(sc)
        {
            this.image = image;
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Cursor = Cursors.Default;
            Size = image.Size;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            g.DrawImage(image, 0, 0, image.Width, image.Height);
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing) image.Dispose();
            base.Dispose(disposing);
        }
    }

    internal sealed class MinimizeButton : Painted
    {
        public MinimizeButton(float sc) : base(sc)
        {
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Size = new Size(D(34), D(34));
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            if (Hover)
                using (GraphicsPath path = Icons.Rounded(new RectangleF(0, 0, Width - 1, Height - 1), 9 * Sc))
                using (SolidBrush br = new SolidBrush(p.HoverFill))
                    g.FillPath(br, path);
            using (Pen pen = new Pen(Hover ? p.Text : p.Muted, 1.7f * Sc))
            {
                pen.StartCap = LineCap.Round;
                pen.EndCap = LineCap.Round;
                g.DrawLine(pen, Width * 0.32f, Height * 0.5f, Width * 0.66f, Height * 0.5f);
            }
        }
    }

    internal sealed class StepDot : Painted
    {
        private readonly int number;
        private readonly bool done, current;

        public StepDot(float sc, int number, bool done, bool current) : base(sc)
        {
            this.number = number;
            this.done = done;
            this.current = current;
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Cursor = Cursors.Default;
            Size = new Size(D(36), D(36));
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            RectangleF r = new RectangleF(0, 0, Width - 1, Height - 1);
            using (SolidBrush br = new SolidBrush(done ? p.Success : current ? p.OrangeSoft : p.HoverFill)) g.FillEllipse(br, r);
            if (done) Icons.DrawCheck(g, r, Color.White, 2.4f * Sc);
            else TextRenderer.DrawText(g, number.ToString(), Fonts.Head(16f * Sc), ClientRectangle, current ? p.Text : p.Muted, TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);
        }
    }

    internal sealed class QrBox : Painted
    {
        private readonly string text;

        public QrBox(float sc, string text, int size) : base(sc)
        {
            this.text = text;
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Cursor = Cursors.Default;
            AccessibleName = text;
            Size = new Size(D(size), D(size));
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            RectangleF r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
            using (GraphicsPath path = Icons.Rounded(r, 14 * Sc))
            using (SolidBrush br = new SolidBrush(Color.White))
            using (Pen pen = new Pen(Theme.P.Border, Math.Max(1f, Sc)))
            {
                g.FillPath(br, path);
                g.DrawPath(pen, path);
            }
            g.SmoothingMode = SmoothingMode.None;
            g.PixelOffsetMode = PixelOffsetMode.None;
            Qr.Draw(g, ClientRectangle, text);
        }
    }

    internal sealed class NovaBox : Painted
    {
        public NovaBox(float sc, int size) : base(sc)
        {
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Cursor = Cursors.Default;
            Size = new Size(D(size), D(size));
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Icons.NovaBadge(g, new RectangleF(0, 0, Width - 1, Height - 1));
        }
    }

    internal sealed class NovaLink : Painted
    {
        private readonly string title, sub;

        public NovaLink(float sc, string title, string sub) : base(sc)
        {
            this.title = title;
            this.sub = sub;
            AccessibleName = "novafox.fr";
            int tw = Math.Max(TextRenderer.MeasureText(title, Fonts.Strong(14.5f * sc), Size.Empty, TextFormatFlags.NoPadding).Width,
                TextRenderer.MeasureText(sub, Fonts.Body(12.5f * sc), Size.Empty, TextFormatFlags.NoPadding).Width);
            Size = new Size(D(14) + D(36) + D(12) + tw + D(22), D(62));
            Click += delegate { Program.OpenPath("https://novafox.fr"); };
        }

        protected override void OnKeyDown(KeyEventArgs e)
        {
            if (e.KeyCode == Keys.Space || e.KeyCode == Keys.Enter) { OnClick(EventArgs.Empty); e.Handled = true; }
            base.OnKeyDown(e);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            RectangleF r = new RectangleF(0.5f, 0.5f, Width - 1.5f, Height - 1.5f);
            using (GraphicsPath path = Icons.Rounded(r, 14 * Sc))
            using (SolidBrush br = new SolidBrush(Hover ? p.Surface2 : p.Surface))
            using (Pen pen = new Pen(Hover ? p.Orange : p.Border, Math.Max(1f, Sc)))
            {
                g.FillPath(br, path);
                g.DrawPath(pen, path);
            }
            RectangleF ib = new RectangleF(D(14), (Height - D(36)) / 2f, D(36), D(36));
            Icons.Nova(g, ib);
            int tx = (int)ib.Right + D(12);
            TextRenderer.DrawText(g, title, Fonts.Strong(14.5f * Sc), new Rectangle(tx, D(11), Width - tx - D(10), D(22)), p.Text,
                TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.VerticalCenter);
            TextRenderer.DrawText(g, sub, Fonts.Body(12.5f * Sc), new Rectangle(tx, D(32), Width - tx - D(10), D(20)), p.Muted,
                TextFormatFlags.NoPadding | TextFormatFlags.SingleLine | TextFormatFlags.VerticalCenter);
            if (ShowRing) Ring(g, RectangleF.Inflate(r, -1, -1), 14 * Sc);
        }

    }
}
'@,
@'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace Twinphone
{
    internal enum DevState { Off, Starting, On, Stopping, Busy }

    internal sealed class VirtualPhone
    {
        public string Id, Name, Avd, Serial;
        public int Api;
        public bool PlayStore, External;
        public int RamMb, Cores;
        public DevState State;
        public string Error;
        public Process Proc;
        public bool InUse, Pending;
        public StringBuilder Output;

        public string Detail()
        {
            if (External) return L.T("otherEmulator");
            string s = Sdk.AndroidName(Api);
            if (PlayStore) s += ", " + L.T("playStore");
            return s;
        }
    }

    internal static class Adb
    {
        public static int ServerPort { get { return Program.Test ? 5138 : 5137; } }

        public static string Run(string args, int timeoutMs)
        {
            int code;
            return Run(args, timeoutMs, out code);
        }

        public static string Run(string args, int timeoutMs, out int code)
        {
            code = -1;
            if (!File.Exists(Sdk.Adb)) return "";
            ProcessStartInfo psi = new ProcessStartInfo(Sdk.Adb, "-P " + ServerPort + " " + args);
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.RedirectStandardOutput = true;
            psi.RedirectStandardError = true;
            psi.StandardOutputEncoding = Encoding.UTF8;
            using (Process p = Process.Start(psi))
            {
                StringBuilder sb = new StringBuilder();
                p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e) { if (e.Data != null) lock (sb) sb.AppendLine(e.Data); };
                p.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e) { if (e.Data != null) lock (sb) sb.AppendLine(e.Data); };
                p.BeginOutputReadLine();
                p.BeginErrorReadLine();
                if (!p.WaitForExit(timeoutMs))
                {
                    try { p.Kill(); } catch { }
                    return "";
                }
                p.WaitForExit();
                code = p.ExitCode;
                lock (sb) return sb.ToString();
            }
        }

        public static string Shell(string serial, string command, int timeoutMs)
        {
            return Run("-s " + serial + " shell " + command, timeoutMs).Trim();
        }

        public static Process Start(string args)
        {
            ProcessStartInfo psi = new ProcessStartInfo(Sdk.Adb, "-P " + ServerPort + " " + args);
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.RedirectStandardOutput = true;
            psi.RedirectStandardError = true;
            Process p = Process.Start(psi);
            p.OutputDataReceived += delegate(object s, DataReceivedEventArgs e) { if (!string.IsNullOrEmpty(e.Data)) Log.Info("server: " + e.Data); };
            p.ErrorDataReceived += delegate(object s, DataReceivedEventArgs e) { if (!string.IsNullOrEmpty(e.Data)) Log.Info("server: " + e.Data); };
            p.BeginOutputReadLine();
            p.BeginErrorReadLine();
            return p;
        }

        public static Dictionary<string, string> Devices()
        {
            Dictionary<string, string> d = new Dictionary<string, string>();
            foreach (string line in Run("devices", 15000).Split('\n'))
            {
                string[] f = line.Trim().Split('\t');
                if (f.Length == 2 && !f[0].StartsWith("*") && f[0] != "List of devices attached") d[f[0]] = f[1];
            }
            return d;
        }

        public const int NetBase = 27300;

        public static bool IsNetSerial(string serial)
        {
            if (!serial.StartsWith("127.0.0.1:")) return false;
            int port;
            return int.TryParse(serial.Substring(10), out port) && port >= NetBase && port < NetBase + 16;
        }

        public static string NetSerial(string serial)
        {
            int emu;
            if (serial == null || !serial.StartsWith("emulator-") || !int.TryParse(serial.Substring(9), out emu)) return null;
            return "127.0.0.1:" + (NetBase + (emu - 5554) / 2);
        }

        public static string EnsureNet(string serial)
        {
            string net = NetSerial(serial);
            if (net == null) return serial;
            try
            {
                string state;
                if (Devices().TryGetValue(net, out state) && state == "device") return net;
                if (Shell(serial, "getprop service.adb.tcp.port", 8000) != "5555")
                {
                    Run("-s " + serial + " tcpip 5555", 10000);
                    DateTime back = DateTime.Now.AddSeconds(20);
                    Thread.Sleep(1500);
                    while (DateTime.Now < back && Shell(serial, "getprop service.adb.tcp.port", 5000) != "5555") Thread.Sleep(500);
                }
                Run("-s " + serial + " emu redir del tcp:" + net.Substring(10), 8000);
                Run("-s " + serial + " emu redir add tcp:" + net.Substring(10) + ":5555", 8000);
                Run("disconnect " + net, 5000);
                DateTime until = DateTime.Now.AddSeconds(15);
                while (DateTime.Now < until)
                {
                    Run("connect " + net, 6000);
                    if (Devices().TryGetValue(net, out state) && state == "device")
                    {
                        Log.Info("Network link ready for " + serial + " on " + net);
                        return net;
                    }
                    Thread.Sleep(700);
                }
            }
            catch (Exception ex) { Log.Warn("Network link for " + serial + ": " + ex.Message); }
            Log.Warn("Network link for " + serial + " failed, using the emulator link");
            return serial;
        }

        public static void DropNet(string serial)
        {
            string net = NetSerial(serial);
            if (net != null) Run("disconnect " + net, 5000);
        }
    }

    internal sealed class DeviceManager
    {
        private static readonly int[] OtherPorts = { 16384, 16416, 16448, 16480, 16512, 62001, 62025, 21503, 21513 };
        private readonly object gate = new object();
        private readonly List<VirtualPhone> list = new List<VirtualPhone>();
        private readonly Dictionary<string, string> serialNames = new Dictionary<string, string>();
        private readonly Settings cfg;
        private Timer timer;
        private int refreshing;
        public bool Checked { get; private set; }
        public event Action Changed;

        public DeviceManager(Settings cfg)
        {
            this.cfg = cfg;
        }

        public void Begin()
        {
            if (!Program.Demo)
            {
                try
                {
                    List<VirtualPhone> saved = ReadAvds();
                    lock (gate) { list.Clear(); list.AddRange(saved); }
                }
                catch (Exception ex) { Log.Error("Read phones: " + ex.Message); }
            }
            timer = new Timer(delegate { Refresh(); }, null, 300, 5000);
        }

        public List<VirtualPhone> Snapshot()
        {
            lock (gate) return new List<VirtualPhone>(list);
        }

        public VirtualPhone Find(string id)
        {
            lock (gate) foreach (VirtualPhone p in list) if (p.Id == id) return p;
            return null;
        }

        private void Raise()
        {
            Action h = Changed;
            if (h != null) h();
        }

        private volatile bool paused;

        public void Pause(bool on)
        {
            if (!on) { paused = false; return; }
            paused = true;
            while (Thread.VolatileRead(ref refreshing) != 0) Thread.Sleep(50);
            StopAll();
            if (Sdk.ToolsReady) Adb.Run("kill-server", 5000);
            Thread.Sleep(500);
        }

        public void Refresh()
        {
            if (paused) return;
            if (Interlocked.Exchange(ref refreshing, 1) == 1) return;
            try { RefreshNow(); }
            catch (Exception ex) { Log.Error("Refresh: " + ex.Message); }
            finally { Interlocked.Exchange(ref refreshing, 0); }
        }

        private void RefreshNow()
        {
            if (Program.Demo)
            {
                Checked = true;
                lock (gate)
                {
                    list.Clear();
                    if (DevTools.NoPhones) return;
                    list.Add(DemoPhone("Twinphone 1", 36, true, DevState.On));
                    list.Add(DemoPhone("Work phone", 35, false, DevState.Off));
                }
                Raise();
                return;
            }
            List<VirtualPhone> avds = ReadAvds();
            Dictionary<string, string> adb = Sdk.ToolsReady ? Adb.Devices() : new Dictionary<string, string>();
            HashSet<int> open = ListeningPorts();
            if (Sdk.ToolsReady && cfg.FindOthers) FindOthers(adb, open);
            Dictionary<string, string> running = new Dictionary<string, string>();
            List<VirtualPhone> others = new List<VirtualPhone>();
            foreach (KeyValuePair<string, string> d in adb)
            {
                if (d.Key.StartsWith("emulator-"))
                {
                    if (d.Value != "device") continue;
                    string name;
                    int console;
                    if (!int.TryParse(d.Key.Substring(9), out console) || !open.Contains(console)) continue;
                    if (!serialNames.TryGetValue(d.Key, out name))
                    {
                        string o = Adb.Run("-s " + d.Key + " emu avd name", 8000);
                        name = o.Split('\n')[0].Trim();
                        if (name.Length > 0 && name != "OK") serialNames[d.Key] = name;
                    }
                    if (!string.IsNullOrEmpty(name)) running[name] = d.Key;
                }
                else if (d.Value == "device" && !Adb.IsNetSerial(d.Key))
                {
                    string name;
                    if (!serialNames.TryGetValue(d.Key, out name))
                    {
                        name = Adb.Shell(d.Key, "getprop ro.product.model", 8000);
                        if (name.Length == 0) name = d.Key;
                        if (d.Key.Contains(":16")) name = "MuMu Player " + name;
                        serialNames[d.Key] = name;
                    }
                    VirtualPhone o = new VirtualPhone();
                    o.Id = "adb:" + d.Key;
                    o.Name = name;
                    o.Serial = d.Key;
                    o.External = true;
                    o.State = DevState.On;
                    others.Add(o);
                }
            }
            lock (gate)
            {
                List<VirtualPhone> next = new List<VirtualPhone>();
                foreach (VirtualPhone a in avds)
                {
                    VirtualPhone cur = null;
                    foreach (VirtualPhone p in list) if (p.Id == a.Id) cur = p;
                    if (cur == null) cur = a;
                    else
                    {
                        cur.Name = a.Name; cur.Api = a.Api; cur.PlayStore = a.PlayStore; cur.RamMb = a.RamMb; cur.Cores = a.Cores;
                    }
                    string serial;
                    bool up = running.TryGetValue(cur.Avd, out serial);
                    if (cur.State == DevState.Off && up) { cur.State = DevState.On; cur.Serial = serial; }
                    else if (cur.State == DevState.On && !up && cur.Proc == null) { cur.State = DevState.Off; cur.Serial = null; }
                    else if (cur.State == DevState.On && up) cur.Serial = serial;
                    next.Add(cur);
                }
                foreach (VirtualPhone o in others)
                {
                    VirtualPhone cur = null;
                    foreach (VirtualPhone p in list) if (p.Id == o.Id) cur = p;
                    next.Add(cur ?? o);
                }
                foreach (VirtualPhone p in list) if (p.Pending && !next.Contains(p)) next.Add(p);
                list.Clear();
                list.AddRange(next);
                Checked = true;
            }
            Raise();
        }

        private static VirtualPhone DemoPhone(string name, int api, bool play, DevState state)
        {
            VirtualPhone p = new VirtualPhone();
            p.Avd = name.Replace(' ', '_');
            p.Id = "avd:" + p.Avd;
            p.Name = name;
            p.Api = api;
            p.PlayStore = play;
            p.RamMb = 3072;
            p.Cores = 4;
            p.State = state;
            if (state == DevState.On) p.Serial = "emulator-5556";
            return p;
        }

        private void FindOthers(Dictionary<string, string> adb, HashSet<int> open)
        {
            foreach (KeyValuePair<string, string> d in new List<KeyValuePair<string, string>>(adb))
            {
                if (d.Key.StartsWith("127.0.0.1:") && d.Value != "device")
                {
                    Adb.Run("disconnect " + d.Key, 5000);
                    adb.Remove(d.Key);
                    serialNames.Remove(d.Key);
                }
            }
            foreach (int port in OtherPorts)
            {
                string serial = "127.0.0.1:" + port;
                if (adb.ContainsKey(serial) || !open.Contains(port)) continue;
                string o = Adb.Run("connect " + serial, 6000);
                if (o.Contains("connected")) { Log.Info("Found another emulator at " + serial); adb[serial] = "device"; }
            }
            foreach (KeyValuePair<string, string> d in new List<KeyValuePair<string, string>>(Adb.Devices()))
                adb[d.Key] = d.Value;
        }

        private static HashSet<int> ListeningPorts()
        {
            HashSet<int> ports = new HashSet<int>();
            foreach (IPEndPoint e in System.Net.NetworkInformation.IPGlobalProperties.GetIPGlobalProperties().GetActiveTcpListeners()) ports.Add(e.Port);
            return ports;
        }

        private static List<VirtualPhone> ReadAvds()
        {
            List<VirtualPhone> result = new List<VirtualPhone>();
            if (!Directory.Exists(Sdk.AvdHome)) return result;
            foreach (string ini in Directory.GetFiles(Sdk.AvdHome, "*.ini"))
            {
                string avd = Path.GetFileNameWithoutExtension(ini);
                string config = Path.Combine(Sdk.AvdHome, avd + ".avd", "config.ini");
                if (!File.Exists(config)) continue;
                Dictionary<string, string> c = ReadIni(config);
                VirtualPhone p = new VirtualPhone();
                p.Id = "avd:" + avd;
                p.Avd = avd;
                p.Name = Get(c, "avd.ini.displayname", avd);
                p.PlayStore = Get(c, "PlayStore.enabled", "false") == "true" || Get(c, "tag.id", "").Contains("playstore");
                Match m = Regex.Match(Get(c, "image.sysdir.1", ""), @"android-(\d+)");
                p.Api = m.Success ? int.Parse(m.Groups[1].Value) : 0;
                int.TryParse(Get(c, "hw.ramSize", "0").TrimEnd('M', 'm'), out p.RamMb);
                int.TryParse(Get(c, "hw.cpu.ncore", "0"), out p.Cores);
                result.Add(p);
            }
            result.Sort(delegate(VirtualPhone a, VirtualPhone b) { return string.Compare(a.Name, b.Name, StringComparison.CurrentCultureIgnoreCase); });
            return result;
        }

        private static Dictionary<string, string> ReadIni(string path)
        {
            Dictionary<string, string> d = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (string line in File.ReadAllLines(path))
            {
                int i = line.IndexOf('=');
                if (i > 0) d[line.Substring(0, i).Trim()] = line.Substring(i + 1).Trim();
            }
            return d;
        }

        private static string Get(Dictionary<string, string> d, string key, string fallback)
        {
            string v;
            return d.TryGetValue(key, out v) && v.Length > 0 ? v : fallback;
        }

        public static string SafeId(string name)
        {
            string s = Regex.Replace(name ?? "", @"[^A-Za-z0-9._-]+", "_").Trim('_');
            if (s.Length == 0) s = "Phone";
            if (s.Length > 40) s = s.Substring(0, 40);
            string id = s;
            for (int i = 2; Directory.Exists(Path.Combine(Sdk.AvdHome, id + ".avd")) || File.Exists(Path.Combine(Sdk.AvdHome, id + ".ini")); i++) id = s + "_" + i;
            return id;
        }

        public static string Create(string name, int api, bool playStore, int ramMb, int cores, int storageGb)
        {
            string id = SafeId(name);
            string dir = Path.Combine(Sdk.AvdHome, id + ".avd");
            Directory.CreateDirectory(dir);
            File.WriteAllText(Path.Combine(Sdk.AvdHome, id + ".ini"),
                "avd.ini.encoding=UTF-8\npath=" + dir + "\npath.rel=avd\\" + id + ".avd\ntarget=android-" + api + "\n", new UTF8Encoding(false));
            string[] lines =
            {
                "AvdId=" + id,
                "avd.ini.displayname=" + name.Trim(),
                "avd.ini.encoding=UTF-8",
                "PlayStore.enabled=" + (playStore ? "true" : "false"),
                "abi.type=x86_64",
                "hw.cpu.arch=x86_64",
                "hw.cpu.ncore=" + cores,
                "hw.ramSize=" + ramMb,
                "vm.heapSize=512",
                "disk.dataPartition.size=" + storageGb + "G",
                "image.sysdir.1=system-images\\android-" + api + "\\" + Sdk.Tag(playStore) + "\\x86_64\\",
                "tag.id=" + Sdk.Tag(playStore),
                "tag.display=" + (playStore ? "Google Play" : "Google APIs"),
                "hw.lcd.width=1080",
                "hw.lcd.height=2400",
                "hw.lcd.density=420",
                "hw.keyboard=no",
                "hw.mainKeys=no",
                "hw.gpu.enabled=yes",
                "hw.gpu.mode=host",
                "hw.sdCard=no",
                "hw.audioInput=no",
                "hw.camera.back=none",
                "hw.camera.front=none",
                "hw.gps=yes",
                "hw.sensors.orientation=yes",
                "hw.initialOrientation=portrait",
                "showDeviceFrame=no",
                "fastboot.forceColdBoot=no"
            };
            File.WriteAllText(Path.Combine(dir, "config.ini"), string.Join("\n", lines) + "\n", new UTF8Encoding(false));
            Log.Info("Created virtual phone " + id + " (" + Sdk.AndroidName(api) + (playStore ? ", Play Store" : "") + ", " + ramMb + " MB, " + cores + " cores, " + storageGb + " GB)");
            return "avd:" + id;
        }

        public void Delete(VirtualPhone p)
        {
            if (p.External || p.State != DevState.Off) return;
            try
            {
                string dir = Path.Combine(Sdk.AvdHome, p.Avd + ".avd");
                if (Directory.Exists(dir)) Directory.Delete(dir, true);
                string ini = Path.Combine(Sdk.AvdHome, p.Avd + ".ini");
                if (File.Exists(ini)) File.Delete(ini);
                Log.Info("Deleted virtual phone " + p.Avd);
            }
            catch (Exception ex) { Log.Error("Delete " + p.Avd + ": " + ex.Message); }
            lock (gate) list.Remove(p);
            Raise();
            ThreadPool.QueueUserWorkItem(delegate { Refresh(); });
        }

        public static void Change(VirtualPhone p, string name, int ramMb, int cores)
        {
            string config = Path.Combine(Sdk.AvdHome, p.Avd + ".avd", "config.ini");
            Dictionary<string, string> set = new Dictionary<string, string>();
            set["avd.ini.displayname"] = name.Trim();
            set["hw.ramSize"] = ramMb.ToString();
            set["hw.cpu.ncore"] = cores.ToString();
            List<string> lines = new List<string>(File.ReadAllLines(config));
            for (int i = 0; i < lines.Count; i++)
            {
                int eq = lines[i].IndexOf('=');
                string key = eq > 0 ? lines[i].Substring(0, eq).Trim() : "";
                string v;
                if (!set.TryGetValue(key, out v)) continue;
                lines[i] = key + "=" + v;
                set.Remove(key);
            }
            foreach (KeyValuePair<string, string> e in set) lines.Add(e.Key + "=" + e.Value);
            File.WriteAllText(config, string.Join("\n", lines.ToArray()) + "\n", new UTF8Encoding(false));
            Log.Info("Changed virtual phone " + p.Avd + " (" + ramMb + " MB, " + cores + " cores)");
        }

        public static bool HasAvds() { try { return ReadAvds().Count > 0; } catch { return false; } }

        public void AddPending(VirtualPhone p)
        {
            p.Pending = true;
            lock (gate) list.Add(p);
            Raise();
        }

        public void RemovePending(VirtualPhone p)
        {
            lock (gate) list.Remove(p);
            Raise();
        }

        private static int FreePort(Dictionary<string, string> adb)
        {
            HashSet<int> used = ListeningPorts();
            for (int port = 5554; port <= 5584; port += 2)
            {
                if (adb.ContainsKey("emulator-" + port)) continue;
                if (used.Contains(port) || used.Contains(port + 1)) continue;
                return port;
            }
            throw new Exception("No free emulator port");
        }

        public void StartAsync(VirtualPhone p)
        {
            ThreadPool.QueueUserWorkItem(delegate { try { Start(p, null); } catch { } });
        }

        public void Start(VirtualPhone p, Action<string> status)
        {
            lock (p)
            {
                if (p.External || p.State == DevState.On || paused) return;
                if (p.State == DevState.Stopping) WaitState(p, DevState.Off, 30000);
                if (p.State == DevState.Starting) { WaitState(p, DevState.On, 360000); if (p.State != DevState.On) throw new Exception(p.Error ?? "Start failed"); return; }
                p.State = DevState.Starting;
                p.Error = null;
            }
            Raise();
            try
            {
                if (!Sdk.ToolsReady) throw new Exception(L.T("errNoTools"));
                if (!Sdk.ImageReady(p.Api, p.PlayStore)) throw new Exception(L.T("errNoImage"));
                int port = FreePort(Adb.Devices());
                string serial = "emulator-" + port;
                string args = "-avd " + p.Avd + " -port " + port + " -no-boot-anim -gpu " + (cfg.SoftwareGraphics ? "swiftshader_indirect" : "host") + " -no-metrics" + (cfg.ShowWindow ? "" : " -no-window");
                ProcessStartInfo psi = new ProcessStartInfo(Sdk.Emulator, args);
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                psi.RedirectStandardOutput = true;
                psi.RedirectStandardError = true;
                psi.WorkingDirectory = Path.GetDirectoryName(Sdk.Emulator);
                psi.EnvironmentVariables["ANDROID_SDK_ROOT"] = Sdk.Root;
                psi.EnvironmentVariables["ANDROID_HOME"] = Sdk.Root;
                psi.EnvironmentVariables["ANDROID_AVD_HOME"] = Sdk.AvdHome;
                psi.EnvironmentVariables["ANDROID_ADB_SERVER_PORT"] = Adb.ServerPort.ToString();
                Log.Info("Starting " + p.Avd + ": emulator " + args);
                Process proc = Process.Start(psi);
                StringBuilder tail = new StringBuilder();
                p.Output = tail;
                DataReceivedEventHandler h = delegate(object s, DataReceivedEventArgs e)
                {
                    if (string.IsNullOrEmpty(e.Data)) return;
                    if (e.Data.StartsWith("ERROR") || e.Data.StartsWith("FATAL") || e.Data.StartsWith("PANIC") || e.Data.Contains("Boot completed"))
                        Log.Info("emulator " + p.Avd + ": " + e.Data);
                    lock (tail) { tail.AppendLine(e.Data); if (tail.Length > 4000) tail.Remove(0, tail.Length - 4000); }
                };
                proc.OutputDataReceived += h;
                proc.ErrorDataReceived += h;
                proc.BeginOutputReadLine();
                proc.BeginErrorReadLine();
                proc.EnableRaisingEvents = true;
                proc.Exited += delegate
                {
                    Log.Info("Emulator " + p.Avd + " closed (code " + SafeExit(proc) + ")");
                    p.Proc = null;
                    p.Serial = null;
                    p.State = DevState.Off;
                    serialNames.Remove(serial);
                    Raise();
                };
                p.Proc = proc;
                p.Serial = serial;
                DateTime until = DateTime.Now.AddMinutes(6);
                if (status != null) status("booting");
                while (true)
                {
                    if (proc.HasExited)
                    {
                        string t;
                        lock (tail) t = tail.ToString();
                        Log.Error("Emulator ended early:\n" + t);
                        throw new Exception(L.T("errEmulator"));
                    }
                    if (DateTime.Now > until) throw new Exception(L.T("errTimeout"));
                    string b = Adb.Shell(serial, "getprop sys.boot_completed", 5000);
                    if (b == "1") break;
                    Thread.Sleep(1500);
                }
                serialNames[serial] = p.Avd;
                FirstSetup(p, serial);
                p.State = DevState.On;
                Log.Info(p.Avd + " is ready on " + serial);
                cfg.LastDevice = p.Id;
                cfg.Save();
            }
            catch (Exception ex)
            {
                p.Error = ex.Message;
                Log.Error("Could not start " + p.Avd + ": " + ex.Message);
                if (p.Proc != null && !p.Proc.HasExited) { try { p.Proc.Kill(); } catch { } }
                p.State = DevState.Off;
                Raise();
                throw;
            }
            Raise();
        }

        private static int SafeExit(Process p)
        {
            try { return p.ExitCode; } catch { return -1; }
        }

        private static void WaitState(VirtualPhone p, DevState s, int ms)
        {
            DateTime until = DateTime.Now.AddMilliseconds(ms);
            while (p.State != s && DateTime.Now < until && !(s == DevState.On && p.State == DevState.Off)) Thread.Sleep(300);
        }

        private static void FirstSetup(VirtualPhone p, string serial)
        {
            Adb.Shell(serial, "svc power stayon true", 8000);
            Adb.Shell(serial, "settings put system screen_off_timeout 2147483647", 8000);
            Adb.Shell(serial, "input keyevent KEYCODE_WAKEUP", 8000);
            string mark = Path.Combine(Sdk.AvdHome, p.Avd + ".avd", "twinphone.ready");
            if (File.Exists(mark)) return;
            Adb.Shell(serial, "cmd overlay enable-exclusive --category com.android.internal.systemui.navbar.threebutton", 15000);
            Adb.Shell(serial, "settings put secure show_ime_with_hard_keyboard 1", 8000);
            try { File.WriteAllText(mark, DateTime.Now.ToString("s")); } catch { }
            Log.Info("First setup done for " + p.Avd);
        }

        public void StopAsync(VirtualPhone p)
        {
            ThreadPool.QueueUserWorkItem(delegate { Stop(p); });
        }

        public void Stop(VirtualPhone p)
        {
            if (p.External || p.State == DevState.Off) return;
            string serial = p.Serial;
            p.State = DevState.Stopping;
            Raise();
            Log.Info("Stopping " + p.Avd);
            if (serial != null) { Adb.DropNet(serial); Adb.Run("-s " + serial + " emu kill", 15000); }
            DateTime until = DateTime.Now.AddSeconds(25);
            while (DateTime.Now < until)
            {
                if (p.Proc == null || p.Proc.HasExited) break;
                Thread.Sleep(300);
            }
            if (p.Proc != null && !p.Proc.HasExited)
            {
                try { p.Proc.Kill(); } catch { }
            }
            if (p.Proc == null && serial != null)
            {
                DateTime gone = DateTime.Now.AddSeconds(20);
                while (DateTime.Now < gone && Adb.Devices().ContainsKey(serial)) Thread.Sleep(500);
            }
            p.Proc = null;
            p.Serial = null;
            p.State = DevState.Off;
            Raise();
        }

        public void StopAll()
        {
            List<Thread> threads = new List<Thread>();
            foreach (VirtualPhone p in Snapshot())
            {
                if (p.External || p.State == DevState.Off) continue;
                VirtualPhone x = p;
                Thread t = new Thread(delegate() { Stop(x); });
                t.IsBackground = true;
                t.Start();
                threads.Add(t);
            }
            foreach (Thread t in threads) t.Join(30000);
        }

        public void Shutdown(bool stopPhones)
        {
            if (timer != null) timer.Dispose();
            if (stopPhones)
            {
                StopAll();
                if (Sdk.ToolsReady) Adb.Run("kill-server", 5000);
            }
        }
    }
}
'@,
@'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace Twinphone
{
    internal static class DevTools
    {
        public static bool NoPhones, Paired, Steps, StoreLook;

        [System.Runtime.InteropServices.DllImport("user32.dll")] private static extern bool PrintWindow(IntPtr hwnd, IntPtr dc, uint flags);

        private static void Save(Form f, string path)
        {
            f.StartPosition = FormStartPosition.Manual;
            f.Location = new Point(-30000, -30000);
            f.Show();
            Application.DoEvents();
            using (Bitmap b = new Bitmap(f.Width, f.Height))
            {
                if (f is TextDialog)
                {
                    Thread.Sleep(150);
                    Application.DoEvents();
                    using (Graphics g = Graphics.FromImage(b))
                    {
                        IntPtr dc = g.GetHdc();
                        PrintWindow(f.Handle, dc, 2);
                        g.ReleaseHdc(dc);
                    }
                }
                else f.DrawToBitmap(b, new Rectangle(0, 0, f.Width, f.Height));
                b.Save(path, ImageFormat.Png);
            }
            f.Close();
        }

        private static void Shot(TrayApp app, int tab, string path)
        {
            using (MainForm f = new MainForm(app, tab)) Save(f, path);
        }

        private static void SetJob(TrayApp app, SetupJob job)
        {
            if (app.Job != null) app.Dm.RemovePending(app.Job.Row);
            app.Job = job;
            if (job == null) return;
            VirtualPhone v = new VirtualPhone();
            v.Id = "new:sample";
            v.Name = job.Name;
            v.Api = job.Api;
            v.PlayStore = true;
            if (job.Error != null) v.Error = job.Error;
            job.Row = v;
            app.Dm.AddPending(v);
        }

        private static void Look(TrayApp app, bool steps, bool noPhones, bool paired)
        {
            Steps = steps;
            NoPhones = noPhones;
            Paired = paired;
            SetJob(app, null);
            app.VirtProblem = null;
            app.FirewallReady = true;
            app.Dm.Refresh();
        }

        public static void Render(string dir)
        {
            Directory.CreateDirectory(dir);
            try { Application.EnableVisualStyles(); } catch { }
            TrayApp app = new TrayApp(false, true);
            string small = Environment.GetEnvironmentVariable("TWINPHONE_SCALE");
            if (!string.IsNullOrEmpty(small)) MainForm.Forced = float.Parse(small, System.Globalization.CultureInfo.InvariantCulture);
            Painted.AllHover = Environment.GetEnvironmentVariable("TWINPHONE_HOVER") == "1";
            string shots = Environment.GetEnvironmentVariable("TWINPHONE_SHOTS");
            foreach (string theme in new[] { "light", "dark" })
                foreach (string lang in new[] { "en", "fr" })
                {
                    Theme.Apply(theme);
                    L.Lang = lang;
                    app.Cfg.Theme = theme;
                    app.Cfg.Language = lang;
                    string at = Path.Combine(dir, theme + "-" + lang + "-");
                    Look(app, true, true, false);
                    Shot(app, 0, at + "steps1.png");
                    app.FirewallReady = false;
                    SetJob(app, SetupJob.Sample(JobPhase.Download));
                    Shot(app, 0, at + "steps2.png");
                    SetJob(app, SetupJob.Sample(JobPhase.Failed));
                    Shot(app, 0, at + "steps3.png");
                    SetJob(app, null);
                    app.FirewallReady = true;
                    app.VirtProblem = "off";
                    Shot(app, 0, at + "steps4.png");
                    app.VirtProblem = "arm";
                    Shot(app, 0, at + "steps5.png");
                    Look(app, true, false, false);
                    Shot(app, 0, at + "steps6.png");
                    Look(app, true, false, true);
                    Shot(app, 0, at + "steps7.png");
                    Look(app, false, false, true);
                    Shot(app, 0, at + "home.png");
                    Shot(app, 3, at + "create.png");
                    Shot(app, 4, at + "phone.png");
                    Shot(app, 2, at + "about.png");
                    for (int g = 0; g < 3; g++)
                    {
                        MainForm.Group = g;
                        Shot(app, 1, at + "settings" + g + ".png");
                    }
                    StoreLook = true;
                    MainForm.Group = 2;
                    Shot(app, 1, at + "settings2store.png");
                    MainForm.Group = 0;
                    Shot(app, 1, at + "settings0store.png");
                    StoreLook = false;
                    if (shots != null) continue;
                    app.FirewallReady = false;
                    SetJob(app, SetupJob.Sample(JobPhase.Download));
                    Shot(app, 0, at + "home2.png");
                    SetJob(app, SetupJob.Sample(JobPhase.Failed));
                    Shot(app, 0, at + "home3.png");
                    Look(app, false, true, true);
                    app.Cfg.AllowPairing = false;
                    Shot(app, 0, at + "home4.png");
                    app.Cfg.AllowPairing = true;
                    using (MainForm f = new MainForm(app, 3)) Save(f, at + "create2.png");
                    using (WelcomeForm f = new WelcomeForm(app.Cfg, null)) Save(f, at + "welcome.png");
                    using (Form f = MainForm.FirewallHelp(app.Cfg.Port)) Save(f, at + "dialog-firewall.png");
                    using (Form f = new TextDialog(L.T("virtTitle"), L.T("virtOff"), L.T("virtSteps"), 170, L.T("virtOpen"), delegate { })) Save(f, at + "dialog-virt.png");
                    using (Form f = new TextDialog(L.T("licenseTitle"), L.T("licenseHint"), new string('x', 30) + "\n" + L.T("virtSteps"), 340, null, null)) Save(f, at + "dialog-license.png");
                    using (Form f = Dialogs.Build(null, L.T("deleteTitle"), L.F("confirmDelete", "Twinphone 1"), L.T("delete"), L.T("cancel"), true)) Save(f, at + "dialog-delete.png");
                    using (Form f = Dialogs.Build(null, L.T("uninstallTitle"), L.T("uninstallAsk"), L.T("uninstall"), L.T("cancel"), true)) Save(f, at + "dialog-uninstall.png");
                    using (Form f = Dialogs.Build(null, L.T("port"), L.T("portInvalid"), "OK", null, false)) Save(f, at + "dialog-port.png");
                    using (Form f = Dialogs.Build(null, L.T("updateTitle"), L.T("updateText"), L.T("updateNow"), L.T("later"), false)) Save(f, at + "dialog-update.png");
                }
            foreach (int s in new[] { 48, 72, 96, 144, 192, 512 })
                using (Bitmap b = Icons.App(s, Mark.Ready)) b.Save(Path.Combine(dir, "app-" + s + ".png"), ImageFormat.Png);
            using (Bitmap b = new Bitmap(600, 600))
            using (Graphics g = Graphics.FromImage(b))
            {
                g.Clear(Color.White);
                Qr.Draw(g, new Rectangle(40, 40, 520, 520), Program.PhonePage);
                b.Save(Path.Combine(dir, "qr.png"), ImageFormat.Png);
            }
        }

        public static void StoreShots(string dir)
        {
            Directory.CreateDirectory(dir);
            try { Application.EnableVisualStyles(); } catch { }
            Program.Demo = true;
            StoreLook = true;
            TrayApp app = new TrayApp(false, true);
            MainForm.Forced = 1.2f;
            string tmp = Path.Combine(dir, "window.png");
            string[][] text =
            {
                new[] { "A second phone\nin three steps", "Twinphone downloads Android and guides you to the end.", "Un second téléphone\nen trois étapes", "Twinphone télécharge Android et te guide jusqu'au bout." },
                new[] { "Scan a code,\nget the phone app", "No account and no cable. Just the same Wi-Fi.", "Scanne un code,\ninstalle l'appli", "Sans compte ni câble. Juste le même Wi-Fi." },
                new[] { "Your phones,\nready when you are", "Start them here, or straight from your real phone.", "Tes téléphones,\nprêts quand tu veux", "Démarre-les ici, ou depuis ton vrai téléphone." },
                new[] { "Made to fit\nyour PC", "Android version, power and storage, in one screen.", "À la mesure\nde ton PC", "Version d'Android, puissance et stockage, sur un écran." }
            };
            for (int l = 0; l < 2; l++)
            {
                L.Lang = l == 0 ? "en" : "fr";
                app.Cfg.Language = L.Lang;
                for (int i = 0; i < text.Length; i++)
                {
                    Theme.Apply(i % 2 == 0 ? "light" : "dark");
                    Look(app, i == 0, i == 0, i > 1);
                    if (i == 0) SetJob(app, SetupJob.Sample(JobPhase.Download));
                    Shot(app, i == 1 ? 4 : i == 3 ? 3 : 0, tmp);
                    using (Bitmap sheet = new Bitmap(1600, 900))
                    using (Graphics g = Graphics.FromImage(sheet))
                    using (Image win = Image.FromFile(tmp))
                    {
                        Palette p = Theme.P;
                        Icons.Smooth(g);
                        g.TextRenderingHint = System.Drawing.Text.TextRenderingHint.AntiAlias;
                        g.Clear(p.Dark ? Theme.Charcoal : Color.FromArgb(229, 231, 235));
                        using (Bitmap icon = Icons.App(84, Mark.Ready)) g.DrawImage(icon, 110, 210, 84, 84);
                        using (SolidBrush a = new SolidBrush(p.Text)) g.DrawString(text[i][l * 2], Fonts.Head(58f), a, new RectangleF(100, 330, 700, 180));
                        using (SolidBrush a = new SolidBrush(p.Muted)) g.DrawString(text[i][l * 2 + 1], Fonts.Body(25f), a, new RectangleF(104, 530, 600, 120));
                        Rectangle r = new Rectangle(800, (900 - win.Height) / 2, win.Width, win.Height);
                        for (int k = 24; k > 0; k -= 2)
                            using (System.Drawing.Drawing2D.GraphicsPath path = Icons.Rounded(new RectangleF(r.X - k, r.Y - k + 8, r.Width + 2 * k, r.Height + 2 * k), 14 + k))
                            using (SolidBrush a = new SolidBrush(Color.FromArgb(5, 0, 0, 0))) g.FillPath(a, path);
                        using (System.Drawing.Drawing2D.GraphicsPath path = Icons.Rounded(r, 14))
                        using (TextureBrush a = new TextureBrush(win))
                        {
                            a.TranslateTransform(r.X, r.Y);
                            g.FillPath(a, path);
                        }
                        sheet.Save(Path.Combine(dir, "screenshot-" + (l == 0 ? "" : "fr-") + (i + 1) + ".png"), ImageFormat.Png);
                    }
                }
            }
            File.Delete(tmp);
            using (Bitmap b = new Bitmap(300, 300))
            using (Graphics g = Graphics.FromImage(b))
            using (Bitmap icon = Icons.App(300, Mark.Ready))
            {
                g.DrawImage(icon, 0, 0, 300, 300);
                b.Save(Path.Combine(dir, "store-logo-300.png"), ImageFormat.Png);
            }
        }

        private static void Say(string s)
        {
            Console.WriteLine(DateTime.Now.ToString("HH:mm:ss.fff") + " " + s);
            Log.Info("selftest: " + s);
        }

        private static void Send(NetworkStream s, JObj o)
        {
            byte[] b = Encoding.UTF8.GetBytes(Json.Write(o) + "\n");
            s.Write(b, 0, b.Length);
        }

        private static byte[] Read(Stream s, int n)
        {
            byte[] b = new byte[n];
            int o = 0;
            while (o < n)
            {
                int r = s.Read(b, o, n - o);
                if (r <= 0) throw new IOException("closed after " + o);
                o += r;
            }
            return b;
        }

        private static long BE(byte[] b, int off, int len)
        {
            long v = 0;
            for (int i = 0; i < len; i++) v = (v << 8) | b[off + i];
            return v;
        }

        public static int ServeTest(int minutes)
        {
            Settings cfg = Settings.Load();
            cfg.Port = 27290;
            cfg.Temporary = true;
            L.Lang = "en";
            DeviceManager dm = new DeviceManager(cfg);
            Bridge br = new Bridge(cfg, dm);
            br.Begin();
            dm.Refresh();
            Say("Test server on " + cfg.Port + " code " + br.PairCode);
            File.WriteAllText(Path.Combine(Program.Root, @"logs\servetest-code.txt"), br.PairCode);
            Thread.Sleep(minutes * 60000);
            br.End();
            return 0;
        }

        private static int InstallTest()
        {
            if (!Program.Test) { Console.WriteLine("Set TWINPHONE_HOME first"); return 2; }
            int bad = 0;
            Action<string, bool> check = delegate(string what, bool ok) { Console.WriteLine((ok ? "ok   " : "FAIL ") + what); if (!ok) bad++; };
            string avd = Path.Combine(Sdk.AvdHome, "Test_1.avd");
            Directory.CreateDirectory(avd);
            Directory.CreateDirectory(Sdk.Root);
            File.WriteAllText(Path.Combine(avd, "userdata.img"), "phone");
            File.WriteAllText(Path.Combine(Sdk.Root, "tool.txt"), "sdk");
            File.WriteAllText(Path.Combine(Sdk.AvdHome, "Test_1.ini"), "avd.ini.encoding=UTF-8\npath=" + avd + "\ntarget=android-36\n");
            Settings cfg = Settings.Load();
            cfg.Save();
            string oldAvd = Sdk.AvdHome, target = Install.DefaultTarget, data = Path.Combine(target, "data");
            check("existing phones skip the welcome", !Install.NeedsWelcome(cfg));
            check("other drive refused", Install.Problem((Program.DataDir[0] == 'Q' ? "R" : "Q") + ":\\Twinphone") != null);
            check("inside data refused", Install.Problem(Path.Combine(Program.DataDir, "x")) != null);
            check("target accepted", Install.Problem(target) == null);
            using (FileStream held = new FileStream(Path.Combine(Sdk.Root, "tool.txt"), FileMode.Open, FileAccess.Read, FileShare.None))
            {
                bool failed = false;
                try { Install.CopyTo(target); } catch (Exception ex) { failed = true; Console.WriteLine("     " + ex.Message); }
                check("locked file stops the install", failed);
            }
            check("phones back in place", File.Exists(Path.Combine(avd, "userdata.img")) && File.Exists(Path.Combine(Sdk.Root, "tool.txt")) && !Directory.Exists(Path.Combine(data, "avd")));
            string script = Install.CopyTo(target);
            Install.Register(target, script);
            Install.Shortcuts(true, true, script, target);
            check("app files", File.Exists(script) && File.Exists(Path.Combine(target, @"app\server\twin-server.jar")) && File.Exists(Path.Combine(target, @"assets\icon.ico")) && File.Exists(Path.Combine(target, "Twinphone.cmd")));
            check("phones moved", File.Exists(Path.Combine(data, @"avd\Test_1.avd\userdata.img")) && File.Exists(Path.Combine(data, @"sdk\tool.txt")) && !Directory.Exists(oldAvd));
            check("phone path updated", File.ReadAllText(Path.Combine(data, @"avd\Test_1.ini")).Contains("path=" + Path.Combine(data, @"avd\Test_1.avd") + "\n"));
            check("settings copied", File.Exists(Path.Combine(data, "settings.json")));
            check("registered", Install.InstalledFolder == target);
            check("shortcuts", File.Exists(Install.DesktopPath) && File.Exists(Install.StartMenuPath));
            check("folder with phones refused", MakePhones() && Install.Problem(target) != null);
            Install.Uninstall();
            check("unregistered", Install.InstalledFolder == null && !File.Exists(Install.DesktopPath) && !File.Exists(Install.StartMenuPath));
            Console.WriteLine(bad == 0 ? "All good" : bad + " failed");
            return bad;
        }

        private static SetupJob TestJob()
        {
            SetupJob j = new SetupJob();
            j.Name = "Test";
            j.Api = 36;
            j.PlayStore = true;
            return j;
        }

        private static Exception TryInstall(SetupJob job)
        {
            try
            {
                string text;
                Sdk.Install(Sdk.Resolve(Sdk.Missing(36, true), out text), job);
                return null;
            }
            catch (Exception ex) { job.Fail(ex); return ex; }
        }

        private static void Mode(string mode)
        {
            using (System.Net.WebClient wc = new System.Net.WebClient()) wc.DownloadString(Environment.GetEnvironmentVariable("TWINPHONE_REPO") + "mode/" + mode);
        }

        private static int SetupTest()
        {
            if (!Program.Test || string.IsNullOrEmpty(Environment.GetEnvironmentVariable("TWINPHONE_REPO"))) { Console.WriteLine("Set TWINPHONE_HOME and TWINPHONE_REPO first"); return 2; }
            int bad = 0;
            Action<string, bool> check = delegate(string what, bool ok) { Console.WriteLine((ok ? "ok   " : "FAIL ") + what); if (!ok) bad++; };
            Directory.CreateDirectory(Program.DataDir);
            File.WriteAllText(Path.Combine(Program.DataDir, "settings.ini"), "language=fr\ntheme=dark\nport=27444\nstoponquit=0\nwelcomed=1\n");
            Settings cfg = Settings.Load();
            check("old settings read", cfg.Language == "fr" && cfg.Theme == "dark" && cfg.Port == 27444 && !cfg.StopOnQuit && cfg.Welcomed);
            cfg.SoftwareGraphics = true;
            cfg.Save();
            check("old file replaced", !File.Exists(Path.Combine(Program.DataDir, "settings.ini")) && File.Exists(Path.Combine(Program.DataDir, "settings.json")));
            cfg = Settings.Load();
            check("settings kept", cfg.Language == "fr" && cfg.Port == 27444 && !cfg.StopOnQuit && cfg.SoftwareGraphics && cfg.AllowPairing);
            check("only nearby addresses", Bridge.Nearby(System.Net.IPAddress.Parse("192.168.1.9")) && Bridge.Nearby(System.Net.IPAddress.Parse("100.91.2.3")) && !Bridge.Nearby(System.Net.IPAddress.Parse("8.8.8.8")) && !Bridge.Nearby(System.Net.IPAddress.Parse("172.32.0.1")));
            check("port limits", !Settings.ValidPort(80) && !Settings.ValidPort(27191) && !Settings.ValidPort(5556) && !Settings.ValidPort(27305) && !Settings.ValidPort(65500) && Settings.ValidPort(27190));
            string dl = Path.Combine(Sdk.Root, ".dl");
            L.Lang = "en";

            Mode("cut");
            SetupJob job = TestJob();
            check("cut connection is a network error", TryInstall(job) != null && job.Error == L.T("errNetwork"));
            check("partial file kept", Directory.Exists(dl) && Directory.GetFiles(dl, "*.part").Length == 1);
            Mode("bad");
            job = TestJob();
            TryInstall(job);
            check("damaged file found: " + job.Error, job.Error == L.T("errDamaged"));
            Mode("down");
            job = TestJob();
            TryInstall(job);
            check("server error: " + job.Error, job.Error == L.T("errNetwork"));
            Mode("slow");
            job = TestJob();
            SetupJob c = job;
            ThreadPool.QueueUserWorkItem(delegate { Thread.Sleep(1200); c.Cancel(); });
            System.Diagnostics.Stopwatch sw = System.Diagnostics.Stopwatch.StartNew();
            TryInstall(job);
            check("cancel in " + sw.ElapsedMilliseconds + " ms", job.Cancelled && sw.ElapsedMilliseconds < 3000);
            Mode("cut");
            TryInstall(TestJob());
            Mode("ok");
            job = TestJob();
            Exception ex = TryInstall(job);
            check("resumed and installed" + (ex == null ? "" : ": " + ex), ex == null);
            check("files in place", Sdk.ToolsReady && Sdk.ImageReady(36, true));
            check("downloads cleaned", !Directory.Exists(dl) && Directory.GetDirectories(Sdk.Root, ".tmp-*").Length == 0);
            check("nothing missing", Sdk.Missing(36, true).Count == 0);

            DeviceManager.Create("Mon téléphone", 36, true, 3072, 4, 16);
            string avd = null;
            foreach (string d in Directory.GetDirectories(Sdk.AvdHome, "*.avd")) avd = Path.GetFileName(d);
            string other = Environment.GetEnvironmentVariable("TWINPHONE_MOVE") ?? Path.Combine(Program.Root, "moved");
            bool same = string.Equals(Path.GetPathRoot(other), Path.GetPathRoot(Program.Root), StringComparison.OrdinalIgnoreCase);
            string from = Sdk.Home;
            bool stopped = false;
            if (!same)
            {
                try { Storage.Move(from, other, false, delegate { }, delegate { return true; }, delegate { }); } catch { stopped = true; }
                check("stopped copy leaves phones", stopped && Directory.Exists(Path.Combine(Sdk.AvdHome, avd)) && !Directory.Exists(Path.Combine(other, "avd")));
            }
            Storage.Move(from, other, same, delegate { }, delegate { return false; }, delegate { cfg.StorageFolder = other; Sdk.Storage = other; cfg.Save(); Install.FixPaths(Sdk.AvdHome); });
            check("phones moved " + (same ? "on the same drive" : "to another drive"), Directory.Exists(Path.Combine(other, "avd", avd)) && Sdk.ToolsReady && !Directory.Exists(Path.Combine(from, "avd")) && !Directory.Exists(Path.Combine(from, "sdk")));
            check("phone path updated", File.ReadAllText(Path.Combine(Sdk.AvdHome, Path.GetFileNameWithoutExtension(avd) + ".ini")).Contains(Path.Combine(other, "avd", avd)));
            check("folder remembered", Settings.Load().StorageFolder == other);

            Settings net = new Settings();
            net.Port = 27290;
            net.Temporary = true;
            DeviceManager dm = new DeviceManager(net);
            Bridge br = new Bridge(net, dm);
            br.Begin();
            Thread.Sleep(300);
            check("listens on the first port", CanConnect(27290));
            net.Port = 27390;
            br.Restart();
            Thread.Sleep(500);
            check("moves to the new port", CanConnect(27390) && !CanConnect(27290));
            net.AllowPairing = false;
            using (TcpClient t = new TcpClient("127.0.0.1", 27390))
            {
                NetworkStream s = t.GetStream();
                s.ReadTimeout = 5000;
                Send(s, new JObj().Put("t", "pair").Put("code", br.PairCode).Put("name", "Blocked"));
                string answer = Bridge.ReadLine(s, 65536);
                check("pairing off refuses: " + answer, answer != null && !answer.Contains("token"));
            }
            br.End();
            Console.WriteLine(bad == 0 ? "All good" : bad + " failed");
            return bad;
        }

        private static int CreateTest()
        {
            if (!Program.Test || (!Sdk.LicenseAccepted && Sdk.Missing(36, true).Count > 0)) { Console.WriteLine("Set TWINPHONE_HOME with an accepted license first"); return 2; }
            TrayApp app = new TrayApp(false, true);
            SetupJob job = TestJob();
            job.Name = "Lab phone";
            job.RamMb = 2048;
            job.Cores = 4;
            job.StorageGb = 8;
            app.CreatePhone(job);
            string last = "";
            DateTime start = DateTime.Now, shown = DateTime.MinValue;
            while (app.Job != null && job.Phase != JobPhase.Failed)
            {
                if (job.Title != last || (DateTime.Now - shown).TotalSeconds > 20) { last = job.Title; shown = DateTime.Now; Say(job.Title + ", " + job.Detail + ", " + Format.Percent(job.Progress)); }
                Thread.Sleep(200);
            }
            if (job.Phase == JobPhase.Failed) { Say("FAILED: " + job.Error); return 1; }
            Say("Created after " + (int)(DateTime.Now - start).TotalSeconds + " s");
            while ((DateTime.Now - start).TotalMinutes < 30)
            {
                foreach (VirtualPhone v in app.Dm.Snapshot())
                {
                    if (v.External) continue;
                    if (v.State == DevState.On) { Say("Running after " + (int)(DateTime.Now - start).TotalSeconds + " s, " + v.Serial); return 0; }
                    if (v.Error != null) { Say("FAILED: " + v.Error); return 1; }
                }
                Thread.Sleep(1000);
            }
            return 1;
        }

        private static bool CanConnect(int port)
        {
            try { using (new TcpClient("127.0.0.1", port)) return true; } catch { return false; }
        }

        private static bool MakePhones()
        {
            Directory.CreateDirectory(Path.Combine(Sdk.AvdHome, "Test_2.avd"));
            return true;
        }

        public static int SelfTest(string name)
        {
            if (name == "install") return InstallTest();
            if (name == "setup") return SetupTest();
            if (name == "create") return CreateTest();
            Settings cfg = Settings.Load();
            cfg.Port = 27290;
            cfg.Temporary = true;
            L.Lang = "en";
            DeviceManager dm = new DeviceManager(cfg);
            Bridge br = new Bridge(cfg, dm);
            br.Begin();
            dm.Refresh();
            VirtualPhone target = null;
            foreach (VirtualPhone v in dm.Snapshot())
                if (name == null || v.Name == name || v.Avd == name || v.Id == name) { target = v; break; }
            if (target == null) { Say("No virtual phone found"); return 2; }
            Say("Target " + target.Id + " state " + target.State);
            string token = null;
            int code = 1;
            try
            {
                using (TcpClient c = new TcpClient("127.0.0.1", cfg.Port))
                {
                    NetworkStream s = c.GetStream();
                    s.ReadTimeout = 400000;
                    Send(s, new JObj().Put("t", "pair").Put("code", "000000").Put("name", "Wrong"));
                    Say("Wrong code answer: " + Bridge.ReadLine(s, 65536));
                }
                using (TcpClient c = new TcpClient("127.0.0.1", cfg.Port))
                {
                    NetworkStream s = c.GetStream();
                    s.ReadTimeout = 400000;
                    Send(s, new JObj().Put("t", "pair").Put("code", br.PairCode).Put("name", "Selftest phone"));
                    JObj w = Json.Parse(Bridge.ReadLine(s, 65536));
                    token = w.Str("token");
                    Say("Paired: " + w.Str("t") + " pc " + w.Str("pc"));
                }
                using (TcpClient c = new TcpClient("127.0.0.1", cfg.Port))
                {
                    NetworkStream s = c.GetStream();
                    s.ReadTimeout = 400000;
                    Send(s, new JObj().Put("t", "hello").Put("token", token).Put("name", "Selftest phone"));
                    Say("Hello: " + Bridge.ReadLine(s, 65536));
                    Say("Devices: " + Bridge.ReadLine(s, 65536));
                    Thread pinger = new Thread(delegate() { try { while (true) { Thread.Sleep(4000); lock (s) Send(s, new JObj().Put("t", "ping")); } } catch { } });
                    pinger.IsBackground = true;
                    pinger.Start();
                    lock (s) Send(s, new JObj().Put("t", "start").Put("id", target.Id).Put("w", 1080).Put("h", 2340).Put("dpi", 440).Put("audio", true).Put("quality", "balanced"));
                    JObj ready = null;
                    while (ready == null)
                    {
                        JObj m = Json.Parse(Bridge.ReadLine(s, 65536));
                        string t = m.Str("t");
                        if (t == "ready") ready = m;
                        else if (t == "error") throw new Exception("Server error: " + m.Str("message"));
                        else if (t == "pong") { }
                        else if (t == "status") Say("Status " + m.Str("s"));
                    }
                    string sid = ready.Str("sid");
                    Say("Ready sid " + sid + " model " + ready.Str("model"));
                    TcpClient v = Open(cfg.Port, sid, "video");
                    TcpClient a = Open(cfg.Port, sid, "audio");
                    TcpClient k = Open(cfg.Port, sid, "control");
                    Stream vs = v.GetStream();
                    vs.ReadTimeout = 30000;
                    Say("Video codec " + Encoding.ASCII.GetString(Read(vs, 4)));
                    byte[] sess = Read(vs, 12);
                    int w = (int)BE(sess, 4, 4), h = (int)BE(sess, 8, 4);
                    Say("Session " + w + "x" + h + " flag " + sess[0].ToString("x2"));
                    for (int i = 0; i < 4; i++)
                    {
                        byte[] hd = Read(vs, 12);
                        int len = (int)BE(hd, 8, 4);
                        Read(vs, len);
                        Say("Video packet flags " + hd[0].ToString("x2") + " size " + len);
                    }
                    Stream au = a.GetStream();
                    au.ReadTimeout = 10000;
                    byte[] ac = Read(au, 4);
                    Say("Audio codec " + Encoding.ASCII.GetString(ac).Trim('\0'));
                    NetworkStream ks = k.GetStream();
                    ks.Write(Touch(0, w / 2, h / 2, w, h), 0, 32);
                    ks.Write(Touch(1, w / 2, h / 2, w, h), 0, 32);
                    ks.Write(new byte[] { 0, 0, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0, 0 }, 0, 14);
                    ks.Write(new byte[] { 0, 1, 0, 0, 0, 3, 0, 0, 0, 0, 0, 0, 0, 0 }, 0, 14);
                    Say("Sent a tap and the Home key");
                    lock (s) Send(s, new JObj().Put("t", "rotate").Put("r", 1));
                    DateTime until = DateTime.Now.AddSeconds(8);
                    string moveSerial = target.Serial;
                    Thread mover = new Thread(delegate() { DateTime stopAt = DateTime.Now.AddSeconds(9); while (DateTime.Now < stopAt) { Adb.Shell(moveSerial, "input swipe 500 1500 500 300 200", 8000); Thread.Sleep(400); } });
                    mover.IsBackground = true;
                    mover.Start();
                    bool rotated = false;
                    while (DateTime.Now < until && !rotated)
                    {
                        byte[] hd = Read(vs, 12);
                        if ((hd[0] & 0x80) != 0)
                        {
                            Say("New session " + BE(hd, 4, 4) + "x" + BE(hd, 8, 4) + " after rotation");
                            rotated = true;
                        }
                        else Read(vs, (int)BE(hd, 8, 4));
                    }
                    if (!rotated) Say("No rotation seen");
                    lock (s) Send(s, new JObj().Put("t", "rotate").Put("r", 0));
                    Thread.Sleep(800);
                    int asks = 0;
                    Thread listen = new Thread(delegate()
                    {
                        try
                        {
                            while (true)
                            {
                                string line = Bridge.ReadLine(s, 65536);
                                if (line == null) break;
                                if (Json.Parse(line).Str("t") == "keyframe")
                                {
                                    Interlocked.Increment(ref asks);
                                    lock (ks) ks.Write(new byte[] { 17 }, 0, 1);
                                }
                            }
                        }
                        catch { }
                    });
                    listen.IsBackground = true;
                    listen.Start();
                    string serial = target.Serial;
                    Say("Stalling the phone side for 20 s while the screen changes");
                    DateTime stallEnd = DateTime.Now.AddSeconds(20);
                    int swipe = 0;
                    while (DateTime.Now < stallEnd)
                    {
                        Adb.Shell(serial, swipe++ % 2 == 0 ? "input swipe 500 1500 500 300 300" : "input keyevent KEYCODE_HOME", 8000);
                        Thread.Sleep(300);
                    }
                    Say("Resuming, keyframe requests so far " + asks);
                    DateTime keyBy = DateTime.Now.AddSeconds(10);
                    int read = 0;
                    bool gotKey = false;
                    while (DateTime.Now < keyBy && !gotKey)
                    {
                        byte[] hd = Read(vs, 12);
                        if ((hd[0] & 0x80) != 0) continue;
                        int len = (int)BE(hd, 8, 4);
                        if (len < 0 || len > (64 << 20)) throw new Exception("Broken video stream after stall, size " + len);
                        Read(vs, len);
                        read++;
                        if ((hd[0] & 0x20) != 0 && read > 1) gotKey = true;
                    }
                    Say("After stall: " + read + " packets, keyframe " + (gotKey ? "yes" : "no") + ", requests " + asks);
                    DateTime liveUntil = DateTime.Now.AddSeconds(5);
                    int more = 0;
                    while (DateTime.Now < liveUntil)
                    {
                        Adb.Shell(serial, "input swipe 500 1500 500 300 200", 8000);
                        byte[] hd = Read(vs, 12);
                        if ((hd[0] & 0x80) == 0) Read(vs, (int)BE(hd, 8, 4));
                        more++;
                    }
                    Say("Still streaming: " + more + " packets in 5 s");
                    if (!gotKey) throw new Exception("No keyframe after the stall");
                    string soak = Environment.GetEnvironmentVariable("TWINPHONE_SOAK");
                    if (!string.IsNullOrEmpty(soak))
                    {
                        bool soakDone = false;
                        long soakBytes = 0;
                        Thread slow = new Thread(delegate()
                        {
                            try
                            {
                                byte[] chunk = new byte[16384];
                                while (!soakDone)
                                {
                                    int n = vs.Read(chunk, 0, chunk.Length);
                                    if (n <= 0) break;
                                    soakBytes += n;
                                    if (Environment.GetEnvironmentVariable("TWINPHONE_FAST") == null) Thread.Sleep(20);
                                }
                            }
                            catch { }
                        });
                        slow.IsBackground = true;
                        Thread audioRead = new Thread(delegate() { try { byte[] ab = new byte[8192]; while (!soakDone && au.Read(ab, 0, ab.Length) > 0) { } } catch { } });
                        audioRead.IsBackground = true;
                        audioRead.Start();
                        slow.Start();
                        DateTime soakEnd = DateTime.Now.AddSeconds(int.Parse(soak));
                        int step = 0, rot = 0;
                        while (DateTime.Now < soakEnd)
                        {
                            if (step % 30 == 29) { rot = (rot + 1) % 2; lock (s) Send(s, new JObj().Put("t", "rotate").Put("r", rot)); }
                            Adb.Shell(serial, step % 3 == 2 ? "input keyevent KEYCODE_HOME" : "input swipe 500 1500 500 300 150", 8000);
                            step++;
                            Thread.Sleep(150);
                        }
                        soakDone = true;
                        Say("Soak done: " + step + " actions, " + (soakBytes >> 10) + " KB read slowly, keyframe requests " + asks);
                    }
                    lock (s) Send(s, new JObj().Put("t", "bye"));
                    v.Close(); a.Close(); k.Close();
                    code = 0;
                }
            }
            catch (Exception ex) { Say("FAILED: " + ex.Message); }
            finally
            {
                foreach (PairedPhone p in Phones.All()) if (p.Name == "Selftest phone") Phones.Forget(p.Id);
                Thread.Sleep(500);
                br.End();
            }
            Say(code == 0 ? "PASS" : "FAIL");
            return code;
        }

        private static TcpClient Open(int port, string sid, string kind)
        {
            TcpClient c = new TcpClient("127.0.0.1", port);
            c.NoDelay = true;
            byte[] b = Encoding.UTF8.GetBytes("TWIN1 STREAM " + sid + " " + kind + "\n");
            c.GetStream().Write(b, 0, b.Length);
            return c;
        }

        private static byte[] Touch(int action, int x, int y, int w, int h)
        {
            byte[] b = new byte[32];
            b[0] = 2;
            b[1] = (byte)action;
            long pid = -2;
            for (int i = 0; i < 8; i++) b[2 + i] = (byte)(pid >> (56 - 8 * i));
            Put(b, 10, x); Put(b, 14, y);
            b[18] = (byte)(w >> 8); b[19] = (byte)w;
            b[20] = (byte)(h >> 8); b[21] = (byte)h;
            b[22] = 0xff; b[23] = 0xff;
            Put(b, 24, 0); Put(b, 28, 0);
            return b;
        }

        private static void Put(byte[] b, int o, int v)
        {
            b[o] = (byte)(v >> 24); b[o + 1] = (byte)(v >> 16); b[o + 2] = (byte)(v >> 8); b[o + 3] = (byte)v;
        }
    }
}
'@,
@'
using System;
using System.Drawing;
using System.Windows.Forms;

namespace Twinphone
{
    internal static class Dialogs
    {
        public static bool Confirm(IWin32Window owner, string title, string text, string action, bool danger)
        {
            using (Form f = Build(owner, title, text, action, L.T("cancel"), danger))
            {
                if (owner == null) { f.StartPosition = FormStartPosition.CenterScreen; f.ShowInTaskbar = true; }
                return f.ShowDialog(owner) == DialogResult.OK;
            }
        }

        public static void Info(IWin32Window owner, string title, string text)
        {
            using (Form f = Build(owner, title, text, "OK", null, false))
            {
                if (owner == null) { f.StartPosition = FormStartPosition.CenterScreen; f.ShowInTaskbar = true; }
                f.ShowDialog(owner);
            }
        }

        public static Form Build(IWin32Window owner, string title, string text, string action, string cancel, bool danger)
        {
            MonitorInfo m = Monitors.AtCursor();
            float sc = m == null ? 1f : m.Dpi / 96f;
            Func<float, int> D = delegate(float v) { return (int)Math.Round(v * sc); };
            Palette p = Theme.P;
            Form f = new DialogShell();
            f.Text = "Twinphone";
            f.BackColor = p.Bg;
            f.Icon = Icons.MakeIcon(Math.Max(32, D(32)), Mark.Ready);
            int w = D(440), pad = D(26);
            Label t = Ui.Text(title, Fonts.Head(19f * sc), p.Text, p.Bg);
            t.Location = new Point(pad, D(24));
            t.MaximumSize = new Size(w - 2 * pad, 0);
            f.Controls.Add(t);
            Label b = Ui.Text(text, Fonts.Body(14f * sc), p.Muted, p.Bg);
            b.Location = new Point(pad, t.Top + t.PreferredHeight + D(10));
            b.MaximumSize = new Size(w - 2 * pad, 0);
            f.Controls.Add(b);
            int y = b.Top + b.PreferredHeight + D(26);
            PillButton ok = new PillButton(sc, action, true, delegate { f.DialogResult = DialogResult.OK; f.Close(); });
            if (danger) ok.Danger = true;
            ok.Location = new Point(w - pad - ok.Width, y);
            f.Controls.Add(ok);
            if (cancel != null)
            {
                PillButton no = new PillButton(sc, cancel, false, delegate { f.DialogResult = DialogResult.Cancel; f.Close(); });
                no.Location = new Point(ok.Left - D(10) - no.Width, y);
                f.Controls.Add(no);
            }
            f.ClientSize = new Size(w, ok.Bottom + D(24));
            f.StartPosition = owner == null ? FormStartPosition.CenterScreen : FormStartPosition.CenterParent;
            f.ActiveControl = ok;
            return f;
        }
    }

    internal sealed class TextDialog : DialogShell
    {
        public readonly RichTextBox Box;

        public TextDialog(string title, string hint, string text, int height, string action, Action<TextDialog> run)
        {
            MonitorInfo m = Monitors.AtCursor();
            float sc = Monitors.Scale(m, height + 260);
            Func<float, int> D = delegate(float v) { return (int)Math.Round(v * sc); };
            Palette p = Theme.P;
            Text = "Twinphone";
            BackColor = p.Bg;
            Icon = Icons.MakeIcon(Math.Max(32, D(32)), Mark.Ready);
            int w = D(540), pad = D(26);
            Label t = Ui.Text(title, Fonts.Head(19f * sc), p.Text, p.Bg);
            t.Location = new Point(pad, D(24));
            Controls.Add(t);
            Label h = Ui.Text(hint, Fonts.Body(13.5f * sc), p.Muted, p.Bg);
            h.MaximumSize = new Size(w - 2 * pad, 0);
            h.Location = new Point(pad, t.Top + t.PreferredHeight + D(8));
            Controls.Add(h);
            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, h.Top + h.PreferredHeight + D(16), w - 2 * pad, D(height));
            Box = new RichTextBox();
            Box.BorderStyle = BorderStyle.None;
            Box.ReadOnly = true;
            Box.DetectUrls = false;
            Box.BackColor = p.Surface;
            Box.ForeColor = p.Text;
            Box.Font = Fonts.Body(13f * sc);
            Box.Text = text;
            Box.Bounds = new Rectangle(D(16), D(14), card.Width - D(26), card.Height - D(28));
            Box.HandleCreated += delegate { if (p.Dark) Frame.DarkScroll(Box.Handle); };
            card.Controls.Add(Box);
            Controls.Add(card);
            PillButton close = new PillButton(sc, L.T("close"), action == null, delegate { Close(); });
            int right = w - pad;
            if (action != null)
            {
                PillButton go = new PillButton(sc, action, true, delegate { run(this); });
                go.Location = new Point(right - go.Width, card.Bottom + D(20));
                Controls.Add(go);
                right = go.Left - D(10);
                ActiveControl = go;
            }
            close.Location = new Point(right - close.Width, card.Bottom + D(20));
            Controls.Add(close);
            if (action == null) ActiveControl = close;
            ClientSize = new Size(w, close.Bottom + D(24));
            StartPosition = FormStartPosition.CenterParent;
        }
    }

    internal class DialogShell : Form
    {
        public DialogShell()
        {
            FormBorderStyle = FormBorderStyle.None;
            AutoScaleMode = AutoScaleMode.None;
            ShowInTaskbar = false;
            KeyPreview = true;
            DoubleBuffered = true;
        }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                cp.ClassStyle |= 0x20000;
                return cp;
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            Frame.Apply(Handle);
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            if (keyData == Keys.Escape) { DialogResult = DialogResult.Cancel; Close(); return true; }
            return base.ProcessCmdKey(ref msg, keyData);
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            if (e.Button != MouseButtons.Left) return;
            Native.ReleaseCapture();
            Native.SendMessage(Handle, Native.WM_NCLBUTTONDOWN, new IntPtr(Native.HTCAPTION), IntPtr.Zero);
        }
    }

    internal static class Frame
    {
        [System.Runtime.InteropServices.DllImport("uxtheme.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
        private static extern int SetWindowTheme(IntPtr hwnd, string app, string id);

        public static void DarkScroll(IntPtr hwnd) { try { SetWindowTheme(hwnd, "DarkMode_Explorer", null); } catch { } }

        public static void Apply(IntPtr hwnd)
        {
            try
            {
                int round = 2;
                Native.DwmSetWindowAttribute(hwnd, 33, ref round, 4);
                Color c = Theme.P.Border;
                int colorRef = c.R | (c.G << 8) | (c.B << 16);
                Native.DwmSetWindowAttribute(hwnd, 34, ref colorRef, 4);
            }
            catch { }
        }
    }
}
'@,
@'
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
'@,
@'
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
'@,
@'
using System;
using System.Collections;
using System.Collections.Generic;
using System.Globalization;
using System.Text;

namespace Twinphone
{
    internal sealed class JObj : Dictionary<string, object>
    {
        public string Str(string key)
        {
            object v;
            return TryGetValue(key, out v) && v != null ? Convert.ToString(v, CultureInfo.InvariantCulture) : null;
        }

        public int Int(string key, int fallback)
        {
            object v;
            if (!TryGetValue(key, out v) || v == null) return fallback;
            if (v is double) return (int)(double)v;
            int r;
            return int.TryParse(Convert.ToString(v, CultureInfo.InvariantCulture), out r) ? r : fallback;
        }

        public bool Bool(string key, bool fallback)
        {
            object v;
            if (!TryGetValue(key, out v) || v == null) return fallback;
            return v is bool ? (bool)v : fallback;
        }

        public JObj Put(string key, object value) { this[key] = value; return this; }
    }

    internal static class Json
    {
        public static string Write(object value)
        {
            StringBuilder sb = new StringBuilder();
            Emit(sb, value);
            return sb.ToString();
        }

        private static void Emit(StringBuilder sb, object v)
        {
            if (v == null) { sb.Append("null"); return; }
            if (v is string) { Quote(sb, (string)v); return; }
            if (v is bool) { sb.Append((bool)v ? "true" : "false"); return; }
            if (v is int || v is long || v is double || v is float)
            {
                sb.Append(Convert.ToString(v, CultureInfo.InvariantCulture));
                return;
            }
            IDictionary d = v as IDictionary;
            if (d != null)
            {
                sb.Append('{');
                bool first = true;
                foreach (DictionaryEntry e in d)
                {
                    if (!first) sb.Append(',');
                    first = false;
                    Quote(sb, Convert.ToString(e.Key, CultureInfo.InvariantCulture));
                    sb.Append(':');
                    Emit(sb, e.Value);
                }
                sb.Append('}');
                return;
            }
            IEnumerable list = v as IEnumerable;
            if (list != null)
            {
                sb.Append('[');
                bool first = true;
                foreach (object o in list)
                {
                    if (!first) sb.Append(',');
                    first = false;
                    Emit(sb, o);
                }
                sb.Append(']');
                return;
            }
            Quote(sb, v.ToString());
        }

        private static void Quote(StringBuilder sb, string s)
        {
            sb.Append('"');
            foreach (char c in s)
            {
                switch (c)
                {
                    case '"': sb.Append("\\\""); break;
                    case '\\': sb.Append("\\\\"); break;
                    case '\n': sb.Append("\\n"); break;
                    case '\r': sb.Append("\\r"); break;
                    case '\t': sb.Append("\\t"); break;
                    default:
                        if (c < 32) sb.Append("\\u").Append(((int)c).ToString("x4"));
                        else sb.Append(c);
                        break;
                }
            }
            sb.Append('"');
        }

        public static JObj Parse(string text)
        {
            int i = 0;
            return Value(text, ref i) as JObj;
        }

        private static void Skip(string s, ref int i)
        {
            while (i < s.Length && char.IsWhiteSpace(s[i])) i++;
        }

        private static object Value(string s, ref int i)
        {
            Skip(s, ref i);
            if (i >= s.Length) throw new FormatException("Unexpected end");
            char c = s[i];
            if (c == '{')
            {
                JObj o = new JObj();
                i++;
                Skip(s, ref i);
                if (s[i] == '}') { i++; return o; }
                while (true)
                {
                    Skip(s, ref i);
                    string key = (string)Value(s, ref i);
                    Skip(s, ref i);
                    if (s[i] != ':') throw new FormatException("Expected :");
                    i++;
                    o[key] = Value(s, ref i);
                    Skip(s, ref i);
                    if (s[i] == ',') { i++; continue; }
                    if (s[i] == '}') { i++; return o; }
                    throw new FormatException("Expected , or }");
                }
            }
            if (c == '[')
            {
                List<object> list = new List<object>();
                i++;
                Skip(s, ref i);
                if (s[i] == ']') { i++; return list; }
                while (true)
                {
                    list.Add(Value(s, ref i));
                    Skip(s, ref i);
                    if (s[i] == ',') { i++; continue; }
                    if (s[i] == ']') { i++; return list; }
                    throw new FormatException("Expected , or ]");
                }
            }
            if (c == '"')
            {
                StringBuilder sb = new StringBuilder();
                i++;
                while (s[i] != '"')
                {
                    if (s[i] == '\\')
                    {
                        i++;
                        char e = s[i];
                        if (e == 'n') sb.Append('\n');
                        else if (e == 'r') sb.Append('\r');
                        else if (e == 't') sb.Append('\t');
                        else if (e == 'b') sb.Append('\b');
                        else if (e == 'f') sb.Append('\f');
                        else if (e == 'u') { sb.Append((char)Convert.ToInt32(s.Substring(i + 1, 4), 16)); i += 4; }
                        else sb.Append(e);
                        i++;
                    }
                    else sb.Append(s[i++]);
                }
                i++;
                return sb.ToString();
            }
            if (s.Length - i >= 4 && s.Substring(i, 4) == "true") { i += 4; return true; }
            if (s.Length - i >= 5 && s.Substring(i, 5) == "false") { i += 5; return false; }
            if (s.Length - i >= 4 && s.Substring(i, 4) == "null") { i += 4; return null; }
            int start = i;
            while (i < s.Length && "+-0123456789.eE".IndexOf(s[i]) >= 0) i++;
            if (i == start) throw new FormatException("Bad value");
            return double.Parse(s.Substring(start, i - start), CultureInfo.InvariantCulture);
        }
    }
}
'@,
@'
using System.Collections.Generic;

namespace Twinphone
{
    internal static class L
    {
        public static string Lang = "en";

        private static readonly Dictionary<string, string[]> texts = new Dictionary<string, string[]>
        {
            { "tabHome", new[] { "Home", "Accueil" } },
            { "tabSettings", new[] { "Settings", "Paramètres" } },
            { "tabAbout", new[] { "About", "À propos" } },
            { "wTitle", new[] { "Install Twinphone", "Installer Twinphone" } },
            { "wSub", new[] { "Your Android phone, running on this PC.", "Ton téléphone Android, sur ce PC." } },
            { "wInstall", new[] { "Install on this PC", "Installer sur ce PC" } },
            { "wInstallText", new[] { "Recommended. Adds Twinphone to the Start menu and to Apps.", "Recommandé. Ajouté au menu Démarrer et aux applications." } },
            { "wInstallMove", new[] { "Your virtual phones move there with it.", "Tes téléphones virtuels y sont déplacés aussi." } },
            { "wHere", new[] { "Run from this folder", "Lancer depuis ce dossier" } },
            { "wHereText", new[] { "Nothing is copied. You can install later in Settings.", "Rien n'est copié. Tu pourras installer plus tard dans les paramètres." } },
            { "wDesktop", new[] { "Shortcut on the desktop", "Raccourci sur le bureau" } },
            { "wStartMenu", new[] { "Shortcut in the Start menu", "Raccourci dans le menu Démarrer" } },
            { "wContinue", new[] { "Install and start", "Installer et démarrer" } },
            { "wStart", new[] { "Start Twinphone", "Démarrer Twinphone" } },
            { "wBusy", new[] { "Installing...", "Installation..." } },
            { "wError", new[] { "Twinphone could not be installed: {0}", "Twinphone n'a pas pu être installé : {0}" } },
            { "wDrive", new[] { "Your virtual phones are on {0}. Choose a folder on the same drive so they can move with Twinphone.", "Tes téléphones virtuels sont sur {0}. Choisis un dossier sur le même disque pour les déplacer avec Twinphone." } },
            { "wTaken", new[] { "This folder already has virtual phones from another Twinphone. Choose another folder.", "Ce dossier contient déjà les téléphones virtuels d'un autre Twinphone. Choisis un autre dossier." } },
            { "wInside", new[] { "Choose a folder outside the data folder of Twinphone.", "Choisis un dossier hors du dossier de données de Twinphone." } },
            { "pickInstall", new[] { "Where should Twinphone be installed?", "Où installer Twinphone ?" } },
            { "change", new[] { "Change", "Changer" } },
            { "installTitle", new[] { "Install on this PC", "Installer sur ce PC" } },
            { "installHint", new[] { "Runs from this folder for now", "Lancé depuis ce dossier pour l'instant" } },
            { "uninstallTitle", new[] { "Uninstall Twinphone", "Désinstaller Twinphone" } },
            { "uninstallHint", new[] { "Also deletes your virtual phones", "Supprime aussi tes téléphones virtuels" } },
            { "uninstall", new[] { "Uninstall", "Désinstaller" } },
            { "uninstallAsk", new[] { "Remove Twinphone from this PC? Your virtual phones, with their apps and data, are deleted too.", "Retirer Twinphone de ce PC ? Tes téléphones virtuels, avec leurs applis et données, sont aussi supprimés." } },
            { "uninstallDone", new[] { "Twinphone was removed.", "Twinphone a été retiré." } },
            { "stEmpty", new[] { "Create your virtual phone", "Crée ton téléphone virtuel" } },
            { "hintEmpty", new[] { "Choose New below and pick an Android version.", "Choisis Nouveau ci-dessous et une version d'Android." } },
            { "stReady", new[] { "Waiting for your phone", "En attente de ton téléphone" } },
            { "hintReady", new[] { "Open Twinphone on your phone and choose {0}.", "Ouvre Twinphone sur ton téléphone et choisis {0}." } },
            { "stLive", new[] { "{0} is connected", "{0} est connecté" } },
            { "hintLive", new[] { "Showing {0} on the phone.", "Affiche {0} sur le téléphone." } },
            { "hintLiveMany", new[] { "{0} phones are connected.", "{0} téléphones sont connectés." } },
            { "stPortBusy", new[] { "Phones cannot connect", "Les téléphones ne peuvent pas se connecter" } },
            { "hintPortBusy", new[] { "Port {0} is used by another program.", "Le port {0} est utilisé par un autre programme." } },
            { "pairCode", new[] { "Pairing code", "Code d'appairage" } },
            { "newCode", new[] { "New code", "Nouveau code" } },
            { "thisPc", new[] { "This PC: {0}", "Ce PC : {0}" } },
            { "noNetwork", new[] { "No network found", "Aucun réseau trouvé" } },
            { "phones", new[] { "Virtual phones", "Téléphones virtuels" } },
            { "new", new[] { "New", "Nouveau" } },
            { "empty", new[] { "No virtual phone yet", "Aucun téléphone virtuel" } },
            { "stateOff", new[] { "Off", "Éteint" } },
            { "stateStarting", new[] { "Starting", "Démarrage" } },
            { "stateOn", new[] { "Running", "Allumé" } },
            { "stateStopping", new[] { "Stopping", "Arrêt" } },
            { "stateInUse", new[] { "On your phone", "Sur ton téléphone" } },
            { "start", new[] { "Start", "Démarrer" } },
            { "stop", new[] { "Stop", "Arrêter" } },
            { "cancel", new[] { "Cancel", "Annuler" } },
            { "delete", new[] { "Delete", "Supprimer" } },
            { "openFolder", new[] { "Open its folder", "Ouvrir son dossier" } },
            { "confirmDelete", new[] { "Delete {0}? Its apps and data will be erased.", "Supprimer {0} ? Ses applis et données seront effacées." } },
            { "otherEmulator", new[] { "Found on this PC", "Trouvé sur ce PC" } },
            { "playStore", new[] { "Play Store", "Play Store" } },
            { "createTitle", new[] { "New virtual phone", "Nouveau téléphone virtuel" } },
            { "name", new[] { "Name", "Nom" } },
            { "version", new[] { "Android version", "Version d'Android" } },
            { "withPlay", new[] { "Google Play Store", "Google Play Store" } },
            { "withPlayHint", new[] { "Install apps from the Play Store.", "Installe des applis depuis le Play Store." } },
            { "power", new[] { "Power", "Puissance" } },
            { "light", new[] { "Light", "Léger" } },
            { "balanced", new[] { "Balanced", "Équilibré" } },
            { "strong", new[] { "Strong", "Puissant" } },
            { "storage", new[] { "Storage", "Stockage" } },
            { "download", new[] { "Downloads {0}. Needs {1} free.", "Télécharge {0}. Il faut {1} libres." } },
            { "noDownload", new[] { "Ready to create, nothing to download.", "Prêt, rien à télécharger." } },
            { "create", new[] { "Create", "Créer" } },
            { "install", new[] { "Install", "Installer" } },
            { "readLicense", new[] { "Read", "Lire" } },
            { "errNoTools", new[] { "The Android emulator is not installed.", "L'émulateur Android n'est pas installé." } },
            { "errNoImage", new[] { "The Android system for this phone is missing.", "Le système Android de ce téléphone est manquant." } },
            { "errEmulator", new[] { "The emulator stopped while starting. Details are in the logs.", "L'émulateur s'est arrêté au démarrage. Détails dans les logs." } },
            { "errTimeout", new[] { "The virtual phone took too long to start.", "Le téléphone virtuel a mis trop de temps à démarrer." } },
            { "errOffline", new[] { "This phone is not running.", "Ce téléphone n'est pas allumé." } },
            { "language", new[] { "Language", "Langue" } },
            { "theme", new[] { "Theme", "Thème" } },
            { "themeLight", new[] { "Light", "Clair" } },
            { "themeSystem", new[] { "System", "Système" } },
            { "themeDark", new[] { "Dark", "Sombre" } },
            { "startup", new[] { "Start with Windows", "Démarrer avec Windows" } },
            { "startLast", new[] { "Start the last used phone", "Démarrer le dernier téléphone utilisé" } },
            { "stopOnQuit", new[] { "Turn phones off when quitting", "Éteindre les téléphones en quittant" } },
            { "showWindow", new[] { "Show Android on this PC too", "Afficher Android aussi sur ce PC" } },
            { "findOthers", new[] { "Find other emulators", "Trouver les autres émulateurs" } },
            { "logs", new[] { "Logs", "Logs" } },
            { "firewall", new[] { "Allow phones in the firewall", "Autoriser dans le pare-feu" } },
            { "firewallOk", new[] { "Ready", "Prêt" } },
            { "versionLabel", new[] { "Version {0}", "Version {0}" } },
            { "about", new[] { "Your Android phone, running on this PC. Open it from your phone like a second phone.", "Ton téléphone Android, sur ce PC. Ouvre-le depuis ton téléphone comme un second téléphone." } },
            { "menuOpen", new[] { "Open Twinphone", "Ouvrir Twinphone" } },
            { "menuQuit", new[] { "Quit", "Quitter" } },
            { "menuStart", new[] { "Start {0}", "Démarrer {0}" } },
            { "menuStop", new[] { "Stop {0}", "Arrêter {0}" } },
            { "balloonPaired", new[] { "{0} is now paired.", "{0} est maintenant appairé." } },
            { "stateChecking", new[] { "Checking", "Vérification" } },
            { "quitting", new[] { "Turning off the virtual phones", "Extinction des téléphones virtuels" } },
            { "gb", new[] { "GB", "Go" } },
            { "mb", new[] { "MB", "Mo" } },
            { "stepsTitle", new[] { "Set up your second phone", "Prépare ton second téléphone" } },
            { "stepsHint", new[] { "Three steps, about ten minutes with a good connection.", "Trois étapes, environ dix minutes avec une bonne connexion." } },
            { "stepsDone", new[] { "Your second phone is ready", "Ton second téléphone est prêt" } },
            { "step1", new[] { "Choose your Android", "Choisis ton Android" } },
            { "step1Hint", new[] { "Pick a version and download it from Google.", "Prends une version et télécharge-la chez Google." } },
            { "step2", new[] { "Get the phone app", "Installe l'appli du téléphone" } },
            { "step2Hint", new[] { "Scan a code with your Android phone.", "Scanne un code avec ton téléphone Android." } },
            { "step3", new[] { "Type this code on your phone", "Tape ce code sur ton téléphone" } },
            { "step3Hint", new[] { "In the phone app, choose {0}.", "Dans l'appli du téléphone, choisis {0}." } },
            { "step3Done", new[] { "Paired with {0}.", "Appairé avec {0}." } },
            { "choose", new[] { "Choose", "Choisir" } },
            { "showCode", new[] { "Show the code", "Voir le code" } },
            { "showMe", new[] { "Show me", "Me montrer" } },
            { "done", new[] { "Done", "Terminé" } },
            { "skip", new[] { "Skip", "Passer" } },
            { "retry", new[] { "Retry", "Réessayer" } },
            { "close", new[] { "Close", "Fermer" } },
            { "open", new[] { "Open", "Ouvrir" } },
            { "save", new[] { "Save", "Enregistrer" } },
            { "apply", new[] { "Apply", "Appliquer" } },
            { "move", new[] { "Move", "Déplacer" } },
            { "manage", new[] { "Manage", "Gérer" } },
            { "allow", new[] { "Allow", "Autoriser" } },
            { "help", new[] { "Help", "Aide" } },
            { "later", new[] { "Not now", "Plus tard" } },
            { "itemEmulator", new[] { "the emulator", "l'émulateur" } },
            { "jobPrepare", new[] { "Getting ready", "Préparation" } },
            { "jobDownload", new[] { "Downloading {0}", "Téléchargement : {0}" } },
            { "jobVerify", new[] { "Checking {0}", "Vérification : {0}" } },
            { "jobUnpack", new[] { "Unpacking {0}", "Décompression : {0}" } },
            { "jobCreate", new[] { "Creating your phone", "Création de ton téléphone" } },
            { "jobFailed", new[] { "The download stopped", "Le téléchargement s'est arrêté" } },
            { "jobWait", new[] { "One moment.", "Un instant." } },
            { "jobOf", new[] { "{0} of {1}", "{0} sur {1}" } },
            { "leftSoon", new[] { "less than a minute left", "moins d'une minute" } },
            { "leftMin", new[] { "{0} min left", "encore {0} min" } },
            { "leftHours", new[] { "{0} h left", "encore {0} h" } },
            { "errNetwork", new[] { "Couldn't reach Google's server. Check your connection, then retry: the download continues where it stopped.", "Impossible de joindre le serveur de Google. Vérifie ta connexion puis réessaie : le téléchargement reprend où il s'est arrêté." } },
            { "errDamaged", new[] { "The download was damaged. Retry to get it again.", "Le téléchargement était abîmé. Réessaie pour le reprendre." } },
            { "errDisk", new[] { "The disk is full. Free some space, then retry.", "Le disque est plein. Libère de l'espace puis réessaie." } },
            { "errSpace", new[] { "Needs {0} free, only {1} left on this disk.", "Il faut {0} libres, il reste {1} sur ce disque." } },
            { "errOther", new[] { "Something stopped it. Details are in the logs.", "Un problème l'a arrêté. Détails dans les logs." } },
            { "sizeChecking", new[] { "Checking the download size.", "Calcul de la taille du téléchargement." } },
            { "sizeUnknown", new[] { "Couldn't reach Google's server.", "Impossible de joindre le serveur de Google." } },
            { "accept", new[] { "I accept the Android SDK License", "J'accepte la licence du SDK Android" } },
            { "acceptHint", new[] { "Google's terms for Android and its emulator.", "Conditions de Google pour Android et l'émulateur." } },
            { "licenseTitle", new[] { "Android SDK License", "Licence du SDK Android" } },
            { "licenseHint", new[] { "Written by Google, in English only. It is between you and Google.", "Écrite par Google, en anglais seulement. Elle est entre toi et Google." } },
            { "virtTitle", new[] { "Turn on virtualization", "Activer la virtualisation" } },
            { "virtOff", new[] { "Windows Hypervisor Platform is off. Android needs it to run.", "La Plateforme de l'hyperviseur Windows est désactivée. Android en a besoin." } },
            { "virtArm", new[] { "This PC has an ARM processor. Twinphone needs an Intel or AMD one.", "Ce PC a un processeur ARM. Il faut un processeur Intel ou AMD." } },
            { "virtSteps", new[] { "1. Open Windows Features with the button below.\n2. Tick Windows Hypervisor Platform and press OK.\n3. Restart your PC and open Twinphone again.\n\nStill off? Turn on virtualization (Intel VT-x or AMD-V) in the BIOS of your PC.", "1. Ouvre les fonctionnalités Windows avec le bouton ci-dessous.\n2. Coche Plateforme de l'hyperviseur Windows et valide.\n3. Redémarre ton PC et rouvre Twinphone.\n\nToujours désactivée ? Active la virtualisation (Intel VT-x ou AMD-V) dans le BIOS de ton PC." } },
            { "virtOpen", new[] { "Open Windows Features", "Ouvrir les fonctionnalités" } },
            { "phoneApp", new[] { "Phone app", "Appli du téléphone" } },
            { "phoneTitle", new[] { "Get the phone app", "Installe l'appli du téléphone" } },
            { "phoneHint", new[] { "For Android 11 or later.", "Pour Android 11 ou plus récent." } },
            { "phone1", new[] { "Scan this code with your phone's camera.", "Scanne ce code avec l'appareil photo de ton téléphone." } },
            { "phone2", new[] { "Download the Android app and install it.", "Télécharge l'appli Android et installe-la." } },
            { "phone3", new[] { "Open it on the same Wi-Fi as this PC.", "Ouvre-la sur le même Wi-Fi que ce PC." } },
            { "openPage", new[] { "Open the page", "Ouvrir la page" } },
            { "copyLink", new[] { "Copy the link", "Copier le lien" } },
            { "copied", new[] { "Copied", "Copié" } },
            { "copyCommand", new[] { "Copy the command", "Copier la commande" } },
            { "editPhone", new[] { "Name and power", "Nom et puissance" } },
            { "editTitle", new[] { "Name and power", "Nom et puissance" } },
            { "deleteTitle", new[] { "Delete this phone?", "Supprimer ce téléphone ?" } },
            { "pairOff", new[] { "Pairing is off", "Appairage désactivé" } },
            { "setGeneral", new[] { "General", "Général" } },
            { "setPhones", new[] { "Phones", "Téléphones" } },
            { "setConnection", new[] { "Connection", "Connexion" } },
            { "logsHint", new[] { "One file per day, kept 14 days", "Un fichier par jour, gardé 14 jours" } },
            { "nextStart", new[] { "Applies the next time a phone starts", "Appliqué au prochain démarrage du téléphone" } },
            { "findOthersHint", new[] { "MuMu Player and similar", "MuMu Player et similaires" } },
            { "graphics", new[] { "Graphics", "Graphismes" } },
            { "gfxCard", new[] { "Graphics card", "Carte graphique" } },
            { "gfxCpu", new[] { "Processor", "Processeur" } },
            { "storageFolder", new[] { "Phones folder", "Dossier des téléphones" } },
            { "pickStorage", new[] { "Where should virtual phones be stored?", "Où ranger les téléphones virtuels ?" } },
            { "storageAsk", new[] { "Move your virtual phones to {0}? They turn off during the move.", "Déplacer tes téléphones virtuels vers {0} ? Ils sont éteints pendant le déplacement." } },
            { "storageAskStore", new[] { "Move your virtual phones to {0}? They turn off during the move. Windows does not delete this folder if you uninstall Twinphone.", "Déplacer tes téléphones virtuels vers {0} ? Ils sont éteints pendant le déplacement. Windows ne supprime pas ce dossier si tu désinstalles Twinphone." } },
            { "storageMoving", new[] { "Moving, {0}", "Déplacement, {0}" } },
            { "storageFailed", new[] { "The move stopped and your phones stayed in place. Details are in the logs.", "Le déplacement s'est arrêté et tes téléphones sont restés en place. Détails dans les logs." } },
            { "storageDenied", new[] { "Twinphone cannot write in this folder. Choose another one.", "Twinphone ne peut pas écrire dans ce dossier. Choisis-en un autre." } },
            { "port", new[] { "Port", "Port" } },
            { "portHint", new[] { "Your phones find it on the same Wi-Fi", "Tes téléphones le trouvent en Wi-Fi" } },
            { "portInvalid", new[] { "Choose a number between 1025 and 64999 that Twinphone does not already use (5137, 5554 to 5585, 27191, 27300 to 27315).", "Choisis un nombre entre 1025 et 64999 que Twinphone n'utilise pas déjà (5137, 5554 à 5585, 27191, 27300 à 27315)." } },
            { "allowPairing", new[] { "Allow new phones", "Autoriser de nouveaux téléphones" } },
            { "allowPairingHint", new[] { "Phones already paired still connect", "Les téléphones déjà appairés marchent toujours" } },
            { "paired", new[] { "Paired phones", "Téléphones appairés" } },
            { "pairedNone", new[] { "None yet", "Aucun pour l'instant" } },
            { "pairedOne", new[] { "{0} phone", "{0} téléphone" } },
            { "pairedMany", new[] { "{0} phones", "{0} téléphones" } },
            { "forgetOne", new[] { "Forget {0}", "Oublier {0}" } },
            { "forgetAll", new[] { "Forget all", "Tout oublier" } },
            { "forgetAsk", new[] { "They will need a new pairing code to connect again.", "Il leur faudra un nouveau code d'appairage pour se reconnecter." } },
            { "firewallTitle", new[] { "Windows Firewall", "Pare-feu Windows" } },
            { "firewallHint", new[] { "Lets your phones reach this PC", "Laisse tes téléphones joindre ce PC" } },
            { "firewallStore", new[] { "Opened when Twinphone was installed", "Ouvert à l'installation de Twinphone" } },
            { "firewallSteps", new[] { "Only if your phone cannot find this PC: copy this command and run it in PowerShell as administrator.", "Seulement si ton téléphone ne trouve pas ce PC : copie cette commande et lance-la dans PowerShell en administrateur." } },
            { "novaSub", new[] { "More apps and games on novafox.fr", "Plus d'applis et de jeux sur novafox.fr" } },
            { "legal", new[] { "Android is a trademark of Google LLC. Screen streaming uses the scrcpy server (Apache 2.0).", "Android est une marque de Google LLC. L'affichage utilise le serveur scrcpy (Apache 2.0)." } },
            { "updateTitle", new[] { "Update available", "Mise à jour disponible" } },
            { "updateText", new[] { "A new version of Twinphone is ready in the Microsoft Store.", "Une nouvelle version de Twinphone est prête dans le Microsoft Store." } },
            { "updateNow", new[] { "Update", "Mettre à jour" } },
        };

        public static string T(string key)
        {
            string[] v;
            if (!texts.TryGetValue(key, out v)) return key;
            return Lang == "fr" ? v[1] : v[0];
        }

        public static string F(string key, params object[] args)
        {
            return string.Format(T(key), args);
        }
    }
}
'@,
@'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;

namespace Twinphone
{
    internal sealed partial class MainForm : Form
    {
        private const int W = 600, H = 660, HeaderH = 64, PageCreate = 3, PagePhone = 4;
        private readonly TrayApp app;
        private float sc;
        private int tab;
        private Pane header, content;
        private Bitmap logo;
        private Label statusTitle, statusHint, jobTitle, jobDetail, storageHint;
        private Glyph glyph;
        private ProgressLine jobBar;
        private string signature = "";
        private readonly Dictionary<string, Label> rowDetails = new Dictionary<string, Label>();

        public MainForm(TrayApp app, int tab)
        {
            this.app = app;
            this.tab = tab;
            MonitorInfo m = Monitors.AtCursor();
            sc = Forced > 0 ? Forced : Monitors.Scale(m, H);
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.Manual;
            AutoScaleMode = AutoScaleMode.None;
            DoubleBuffered = true;
            KeyPreview = true;
            ShowInTaskbar = true;
            Text = "Twinphone";
            Icon = Icons.MakeIcon(Math.Max(32, D(32)), Mark.Ready);
            Size = new Size(D(W), D(H));
            if (m != null) Location = new Point(m.Work.Left + (m.Work.Width - Width) / 2, m.Work.Top + (m.Work.Height - Height) / 2);
            Build();
        }

        public static float Forced;

        private int D(float v) { return (int)Math.Round(v * sc); }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                cp.ClassStyle |= 0x20000;
                cp.Style |= 0x20000 | 0x80000;
                return cp;
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            ApplyFrame();
        }

        private void ApplyFrame()
        {
            try
            {
                int round = 2;
                Native.DwmSetWindowAttribute(Handle, 33, ref round, 4);
                Color c = Theme.P.Border;
                int colorRef = c.R | (c.G << 8) | (c.B << 16);
                Native.DwmSetWindowAttribute(Handle, 34, ref colorRef, 4);
            }
            catch { }
        }

        protected override void WndProc(ref Message m)
        {
            if (m.Msg == Native.WM_DPICHANGED)
            {
                RECT r = (RECT)Marshal.PtrToStructure(m.LParam, typeof(RECT));
                MonitorInfo at = Monitors.AtCursor();
                float want = (m.WParam.ToInt32() & 0xFFFF) / 96f;
                sc = at == null ? want : Math.Max(0.75f, Math.Min(want, (at.Work.Height - 8) / (float)H));
                Bounds = new Rectangle(r.Left, r.Top, D(W), D(H));
                Build();
                m.Result = IntPtr.Zero;
                return;
            }
            base.WndProc(ref m);
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            if (keyData == Keys.Escape)
            {
                if (tab >= PageCreate) GoHome(); else Close();
                return true;
            }
            return base.ProcessCmdKey(ref msg, keyData);
        }

        public void Rebuild()
        {
            if (IsDisposed) return;
            if (IsHandleCreated) BeginInvoke((Action)Build); else Build();
        }

        private void SelectTab(int i)
        {
            if (i == tab) return;
            tab = i;
            Rebuild();
        }

        private void GoHome()
        {
            editing = null;
            SelectTab(0);
        }

        private void Build()
        {
            if (IsDisposed) return;
            SuspendLayout();
            Control[] old = new Control[Controls.Count];
            Controls.CopyTo(old, 0);
            Controls.Clear();
            foreach (Control c in old) c.Dispose();
            statusTitle = statusHint = jobTitle = jobDetail = storageHint = createHint = null;
            glyph = null;
            jobBar = null;
            createName = null;
            rowDetails.Clear();

            Palette p = Theme.P;
            BackColor = p.Bg;
            if (logo != null) logo.Dispose();
            logo = Icons.App(D(30), Mark.Ready);

            header = new Pane();
            header.Bounds = new Rectangle(0, 0, ClientSize.Width, D(HeaderH));
            header.BackColor = p.Bg;
            header.Paint += PaintHeader;
            header.MouseDown += Drag;

            Font hf = Fonts.Head(18f * sc);
            int x = D(60) + TextRenderer.MeasureText("Twinphone", hf, Size.Empty, TextFormatFlags.NoPadding).Width + D(12);
            string[] names = { L.T("tabHome"), L.T("tabSettings"), L.T("tabAbout") };
            for (int i = 0; i < names.Length; i++)
            {
                int index = i;
                TabPill t = new TabPill(sc, names[i], i == tab || (i == 0 && tab >= PageCreate));
                t.Location = new Point(x, (header.Height - t.Height) / 2);
                t.Click += delegate { editing = null; SelectTab(index); };
                header.Controls.Add(t);
                x = t.Right + D(2);
            }
            CloseButton close = new CloseButton(sc);
            close.Location = new Point(header.Width - D(15) - close.Width, (header.Height - close.Height) / 2);
            close.Click += delegate { Close(); };
            header.Controls.Add(close);
            MinimizeButton min = new MinimizeButton(sc);
            min.Location = new Point(close.Left - D(2) - min.Width, close.Top);
            min.Click += delegate { WindowState = FormWindowState.Minimized; };
            header.Controls.Add(min);

            content = new Pane();
            content.Bounds = new Rectangle(0, header.Bottom, ClientSize.Width, ClientSize.Height - header.Bottom);
            content.BackColor = p.Bg;
            content.MouseDown += Drag;

            signature = Signature();
            if (tab == 0) { if (ShowSteps) BuildSteps(); else BuildHome(); }
            else if (tab == 1) BuildSettings();
            else if (tab == 2) BuildAbout();
            else if (tab == PagePhone) BuildPhoneApp();
            else BuildCreate();

            Controls.Add(content);
            Controls.Add(header);
            ResumeLayout();
            if (IsHandleCreated) ApplyFrame();
            UpdateTexts();
            ActiveControl = null;
        }

        private void PaintHeader(object sender, PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            Palette p = Theme.P;
            Icons.Smooth(g);
            g.DrawImage(logo, D(20), (header.Height - logo.Height) / 2);
            TextRenderer.DrawText(g, "Twinphone", Fonts.Head(18f * sc), new Rectangle(D(60), 0, D(200), header.Height), p.Text,
                TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine);
            using (Pen pen = new Pen(p.Border, Math.Max(1f, (float)Math.Floor(sc))))
                g.DrawLine(pen, 0, header.Height - 1, header.Width, header.Height - 1);
        }

        private void Drag(object sender, MouseEventArgs e)
        {
            if (e.Button != MouseButtons.Left) return;
            Native.ReleaseCapture();
            Native.SendMessage(Handle, Native.WM_NCLBUTTONDOWN, new IntPtr(Native.HTCAPTION), IntPtr.Zero);
        }

        private void AddRow(Control card, int top, int height, string title, string hint, Control control)
        {
            Palette p = Theme.P;
            control.Location = new Point(card.Width - D(20) - control.Width, top + (height - control.Height) / 2);
            Label t = Ui.Text(title, Fonts.Strong(14.5f * sc), p.Text, p.Surface);
            card.Controls.Add(t);
            card.Controls.Add(control);
            if (hint == null)
            {
                t.Location = new Point(D(20), top + (height - t.PreferredHeight) / 2);
                return;
            }
            Label h = Ui.Text(hint, Fonts.Body(13f * sc), p.Muted, p.Surface);
            h.MaximumSize = new Size(control.Left - D(36), 0);
            int block = t.PreferredHeight + D(3) + h.PreferredHeight;
            t.Location = new Point(D(20), top + (height - block) / 2);
            h.Location = new Point(D(20), t.Top + t.PreferredHeight + D(3));
            card.Controls.Add(h);
        }

        private void Uninstall()
        {
            if (!Dialogs.Confirm(this, L.T("uninstallTitle"), L.T("uninstallAsk"), L.T("uninstall"), true)) return;
            app.Cfg.StopOnQuit = true;
            Install.Uninstall();
            Dialogs.Info(this, L.T("uninstallTitle"), L.T("uninstallDone"));
            app.ExitApp();
        }

        private void InstallNow()
        {
            string installed;
            bool stopped;
            DialogResult r;
            using (WelcomeForm w = new WelcomeForm(app.Cfg, app.StopEverything))
            {
                w.StartPosition = FormStartPosition.CenterParent;
                r = w.ShowDialog(this);
                installed = w.InstalledScript;
                stopped = w.Prepared;
            }
            if (installed == null && !stopped)
            {
                if (r == DialogResult.OK) { app.SetStartup(app.Cfg.StartWithWindows); Rebuild(); }
                return;
            }
            Install.Launch(installed ?? Program.Script);
            app.ExitApp();
        }

        private void UpdateTexts()
        {
            if (statusTitle != null)
            {
                statusTitle.Text = app.StatusTitle();
                statusHint.Text = app.StatusHint();
                glyph.Mark = app.CurrentMark;
                int block = statusTitle.PreferredHeight + D(4) + statusHint.PreferredHeight;
                int top = (statusTitle.Parent.Height - block) / 2;
                statusTitle.Top = top;
                statusHint.Top = top + statusTitle.PreferredHeight + D(4);
            }
            SetupJob job = app.Job;
            if (job != null)
            {
                if (jobBar != null) jobBar.Value = job.Progress;
                if (jobTitle != null) jobTitle.Text = job.Title;
                if (jobDetail != null) jobDetail.Text = job.Detail;
            }
            if (storageHint != null && app.StorageProgress >= 0) storageHint.Text = L.F("storageMoving", Format.Percent(app.StorageProgress));
            Label step;
            VirtualPhone ready = rowDetails.TryGetValue("step", out step) ? FirstPhone() : null;
            if (ready != null) step.Text = ready.Name + ", " + DetailText(ready);
            foreach (VirtualPhone v in app.Dm.Snapshot())
            {
                Label l;
                if (rowDetails.TryGetValue(v.Id, out l)) l.Text = DetailText(v);
            }
        }

        public void RefreshState()
        {
            if (IsDisposed) return;
            if (tab < 2 && Signature() != signature) { Build(); return; }
            UpdateTexts();
        }

        protected override void Dispose(bool disposing)
        {
            if (disposing && logo != null) logo.Dispose();
            base.Dispose(disposing);
        }
    }
}
'@,
@'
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
'@,
@'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.IO;
using System.Text;
using System.Windows.Forms;

namespace Twinphone
{
    internal sealed partial class MainForm
    {
        private static int group;
        private Label createHint;
        private TextField createName;
        private Segmented createVersion, createPower, createStorage;
        private Toggle createPlay, createAccept;
        private PillButton createButton;
        private VirtualPhone editing;
        private static readonly Dictionary<string, long> sizes = new Dictionary<string, long>();
        private static readonly int[] Ram = { 2048, 3072, 4096 };
        private static readonly int[] StorageSizes = { 8, 16, 32 };

        public static int Group { set { group = value; } }

        private bool ShowSteps { get { return Program.Demo ? DevTools.Steps : !app.Cfg.SetupDone; } }

        private static int CoresFor(int power)
        {
            int cpus = Math.Max(2, Environment.ProcessorCount);
            return power == 0 ? 2 : Math.Min(power == 1 ? 4 : 6, cpus);
        }

        private string Signature()
        {
            StringBuilder sb = new StringBuilder();
            sb.Append(app.Dm.Checked).Append(app.FirewallReady).Append(app.VirtProblem).Append(app.StorageProgress >= 0).Append(L.Lang).Append(app.Cfg.SetupDone).Append(app.Cfg.Port);
            SetupJob job = app.Job;
            sb.Append(job == null ? "-" : job.Phase == JobPhase.Failed ? "failed" : "job").Append(Phones.All().Count);
            if (tab == 1) return sb.ToString();
            sb.Append(app.Br.PairCode);
            foreach (VirtualPhone v in app.Dm.Snapshot())
                sb.Append('|').Append(v.Id).Append(v.Name).Append(v.State).Append(v.InUse).Append(v.Pending).Append(v.Error);
            foreach (Session s in app.Br.Sessions()) sb.Append('#').Append(s.Sid);
            return sb.ToString();
        }

        private VirtualPhone FirstPhone()
        {
            VirtualPhone other = null;
            foreach (VirtualPhone v in app.Dm.Snapshot())
            {
                if (v.Pending) continue;
                if (v.Avd != null) return v;
                other = v;
            }
            return other;
        }

        private void BuildSteps()
        {
            Palette p = Theme.P;
            int pad = D(24), cw = content.Width - 2 * pad;
            SetupJob job = app.Job;
            VirtualPhone phone = FirstPhone();
            bool first = phone != null, paired = Program.Demo ? DevTools.Paired : Phones.All().Count > 0, all = first && paired;

            Label title = Ui.Text(L.T(all ? "stepsDone" : "stepsTitle"), Fonts.Head(21f * sc), p.Text, p.Bg);
            title.Location = new Point(pad + D(2), D(20));
            content.Controls.Add(title);
            Label sub = Ui.Text(all ? L.F("hintReady", Bridge.PcName) : L.T("stepsHint"), Fonts.Body(14f * sc), p.Muted, p.Bg);
            sub.MaximumSize = new Size(cw - D(4), 0);
            sub.Location = new Point(pad + D(3), title.Top + title.PreferredHeight + D(4));
            content.Controls.Add(sub);

            int h1 = D(job != null ? 128 : 96), h2 = D(96), h3 = D(paired ? 96 : app.FirewallReady ? 120 : 166);
            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, sub.Top + sub.PreferredHeight + D(18), cw, h1 + h2 + h3);
            card.Dividers.Add(h1);
            card.Dividers.Add(h1 + h2);
            content.Controls.Add(card);

            string virt = first || job != null ? null : app.VirtProblem;
            if (job != null) BuildJob(card, job, h1);
            else
            {
                string hint = first ? phone.Name + ", " + DetailText(phone) : virt != null ? L.T(virt == "arm" ? "virtArm" : "virtOff") : L.T("step1Hint");
                PillButton go = null;
                if (virt == "off") go = new PillButton(sc, L.T("showMe"), true, delegate { ShowVirtHelp(); });
                else if (!first && virt == null) go = new PillButton(sc, L.T("choose"), true, delegate { SelectTab(PageCreate); });
                Label d = Step(card, 0, h1, 1, first, !first, L.T("step1"), hint, go);
                if (first) rowDetails["step"] = d;
            }

            bool second = (first || job != null && job.Phase != JobPhase.Failed) && !paired;
            Step(card, h1, h2, 2, paired, second, L.T("step2"), L.T("step2Hint"),
                paired ? null : new PillButton(sc, L.T("showCode"), second, delegate { SelectTab(PagePhone); }));

            int y = h1 + h2;
            if (paired) Step(card, y, h3, 3, true, false, L.T("step3"), L.F("step3Done", PairedNames()), null);
            else
            {
                StepDot dot = new StepDot(sc, 3, false, false);
                dot.Location = new Point(D(20), y + D(20));
                card.Controls.Add(dot);
                string code = app.Br.PairCode;
                Label c = Ui.Text(code.Substring(0, 3) + " " + code.Substring(3), Fonts.Head(26f * sc), p.Text, p.Surface);
                c.Location = new Point(cw - D(18) - c.PreferredWidth, y + D(16));
                card.Controls.Add(c);
                Label t = Ui.Text(L.T("step3"), Fonts.Strong(15f * sc), p.Text, p.Surface);
                t.Location = new Point(D(72), y + D(18));
                card.Controls.Add(t);
                List<string> ips = Bridge.Addresses();
                Label hint = Ui.Text(app.Br.ListenError != null ? L.F("hintPortBusy", app.Cfg.Port) : L.F("step3Hint", Bridge.PcName) + "\n" + (ips.Count > 0 ? L.F("thisPc", ips[0]) : L.T("noNetwork")), Fonts.Body(13f * sc), app.Br.ListenError != null ? p.Danger : p.Muted, p.Surface);
                hint.MaximumSize = new Size(c.Left - D(84), 0);
                hint.Location = new Point(D(72), t.Top + t.PreferredHeight + D(4));
                card.Controls.Add(hint);
                if (!app.FirewallReady)
                {
                    PillButton fw = new PillButton(sc, L.T("firewall"), false, delegate { app.AllowFirewall(); }, 34);
                    fw.Location = new Point(D(72), y + h3 - fw.Height - D(16));
                    card.Controls.Add(fw);
                }
            }

            PillButton end = all ? new PillButton(sc, L.T("done"), true, delegate { app.FinishSetup(); }) : new PillButton(sc, L.T("skip"), false, delegate { app.FinishSetup(); });
            end.Location = new Point(pad + cw - end.Width, card.Bottom + D(18));
            content.Controls.Add(end);
        }

        private static string PairedNames()
        {
            if (Program.Demo) return "Pixel 9";
            List<string> names = new List<string>();
            foreach (PairedPhone x in Phones.All()) names.Add(x.Name);
            return string.Join(", ", names.ToArray());
        }

        private Label Step(Card card, int y, int h, int number, bool done, bool current, string title, string hint, PillButton button)
        {
            Palette p = Theme.P;
            StepDot dot = new StepDot(sc, number, done, current);
            dot.Location = new Point(D(20), y + (h - dot.Height) / 2);
            card.Controls.Add(dot);
            int right = card.Width - D(20);
            if (button != null)
            {
                button.Location = new Point(right - button.Width, y + (h - button.Height) / 2);
                card.Controls.Add(button);
                right = button.Left - D(14);
            }
            Label t = Ui.Text(title, Fonts.Strong(15f * sc), p.Text, p.Surface);
            Label d = Ui.Text(hint, Fonts.Body(13f * sc), p.Muted, p.Surface);
            t.MaximumSize = d.MaximumSize = new Size(right - D(72), 0);
            int block = t.PreferredHeight + D(4) + d.PreferredHeight;
            t.Location = new Point(D(72), y + (h - block) / 2);
            d.Location = new Point(D(72), t.Top + t.PreferredHeight + D(4));
            card.Controls.Add(t);
            card.Controls.Add(d);
            return d;
        }

        private void BuildJob(Card card, SetupJob job, int h)
        {
            Palette p = Theme.P;
            bool failed = job.Phase == JobPhase.Failed;
            StepDot dot = new StepDot(sc, 1, false, true);
            dot.Location = new Point(D(20), D(20));
            card.Controls.Add(dot);
            PillButton cancel = new PillButton(sc, L.T("cancel"), false, delegate { app.CancelJob(); }, 34);
            cancel.Location = new Point(card.Width - D(20) - cancel.Width, D(18));
            card.Controls.Add(cancel);
            int right = cancel.Left;
            if (failed)
            {
                PillButton retry = new PillButton(sc, L.T("retry"), true, delegate { app.RetryJob(); }, 34);
                retry.Location = new Point(cancel.Left - D(8) - retry.Width, D(18));
                card.Controls.Add(retry);
                right = retry.Left;
            }
            jobTitle = Ui.Text(job.Title, Fonts.Strong(15f * sc), p.Text, p.Surface);
            jobTitle.AutoSize = false;
            jobTitle.AutoEllipsis = true;
            jobTitle.Bounds = new Rectangle(D(72), D(24), right - D(84), jobTitle.PreferredHeight);
            card.Controls.Add(jobTitle);
            jobDetail = Ui.Text(job.Detail, Fonts.Body(13f * sc), failed ? p.Danger : p.Muted, p.Surface);
            jobDetail.AutoSize = false;
            jobDetail.Bounds = new Rectangle(D(72), D(failed ? 60 : 56), card.Width - D(92), D(failed ? 56 : 22));
            card.Controls.Add(jobDetail);
            if (failed) return;
            jobBar = new ProgressLine(sc, card.Width - D(92));
            jobBar.Location = new Point(D(72), D(90));
            jobBar.Value = job.Progress;
            card.Controls.Add(jobBar);
        }

        private void ShowVirtHelp()
        {
            using (TextDialog d = new TextDialog(L.T("virtTitle"), L.T("virtOff"), L.T("virtSteps"), 170, L.T("virtOpen"), delegate { Program.OpenPath(Path.Combine(Environment.SystemDirectory, "OptionalFeatures.exe")); }))
                d.ShowDialog(this);
        }

        private void BuildHome()
        {
            Palette p = Theme.P;
            int pad = D(24), cw = content.Width - 2 * pad;

            Card status = new Card(sc);
            status.Bounds = new Rectangle(pad, pad, cw, D(104));
            glyph = new Glyph(sc, 56, app.CurrentMark);
            glyph.Location = new Point(D(22), (status.Height - glyph.Height) / 2);
            statusTitle = Ui.Text("", Fonts.Head(18.5f * sc), p.Text, p.Surface);
            statusTitle.Location = new Point(D(96), D(24));
            statusTitle.MaximumSize = new Size(cw - D(116), 0);
            statusHint = Ui.Text("", Fonts.Body(13.5f * sc), p.Muted, p.Surface);
            statusHint.Location = new Point(D(96), D(56));
            statusHint.MaximumSize = new Size(cw - D(116), 0);
            status.Controls.Add(glyph);
            status.Controls.Add(statusTitle);
            status.Controls.Add(statusHint);
            content.Controls.Add(status);

            Card pair = new Card(sc);
            pair.Bounds = new Rectangle(pad, status.Bottom + D(14), cw, D(app.FirewallReady ? 108 : 152));
            if (app.Cfg.AllowPairing)
            {
                Label pl = Ui.Text(L.T("pairCode"), Fonts.Body(13f * sc), p.Muted, p.Surface);
                pl.Location = new Point(D(20), D(16));
                pair.Controls.Add(pl);
                string code = app.Br.PairCode;
                Label pc = Ui.Text(code.Substring(0, 3) + " " + code.Substring(3), Fonts.Head(24f * sc), p.Text, p.Surface);
                pc.Location = new Point(D(18), D(36));
                pair.Controls.Add(pc);
            }
            else
            {
                Label off = Ui.Text(L.T("pairOff"), Fonts.Strong(14.5f * sc), p.Text, p.Surface);
                off.Location = new Point(D(20), D(34));
                pair.Controls.Add(off);
            }
            PillButton getApp = new PillButton(sc, L.T("phoneApp"), false, delegate { SelectTab(PagePhone); }, 34);
            getApp.Location = new Point(pair.Width - D(20) - getApp.Width, D(18));
            pair.Controls.Add(getApp);
            if (app.Cfg.AllowPairing)
            {
                PillButton newCode = new PillButton(sc, L.T("newCode"), false, delegate { app.Br.NewCode(); }, 34);
                newCode.Location = new Point(getApp.Left - D(8) - newCode.Width, getApp.Top);
                pair.Controls.Add(newCode);
            }
            List<string> ips = Bridge.Addresses();
            Label ip = Ui.Text(ips.Count > 0 ? L.F("thisPc", string.Join(", ", ips.ToArray())) : L.T("noNetwork"), Fonts.Body(13f * sc), p.Muted, p.Surface);
            ip.AutoSize = false;
            ip.AutoEllipsis = true;
            ip.Bounds = new Rectangle(D(20), D(74), pair.Width - D(40), ip.PreferredHeight);
            pair.Controls.Add(ip);
            if (!app.FirewallReady)
            {
                PillButton fw = new PillButton(sc, L.T("firewall"), true, delegate { app.AllowFirewall(); }, 34);
                fw.Location = new Point(D(20), D(102));
                pair.Controls.Add(fw);
            }
            content.Controls.Add(pair);

            int top = pair.Bottom + D(20);
            Label head = Ui.Text(L.T("phones"), Fonts.Head(16f * sc), p.Text, p.Bg);
            PillButton add = new PillButton(sc, L.T("new"), app.FirewallReady, delegate { if (app.VirtProblem == "off") ShowVirtHelp(); SelectTab(PageCreate); }, 34);
            add.Enabled = app.Job == null && app.StorageProgress < 0 && app.VirtProblem != "arm";
            add.Location = new Point(pad + cw - add.Width, top);
            head.Location = new Point(pad + D(2), top + (add.Height - head.PreferredHeight) / 2);
            content.Controls.Add(head);
            content.Controls.Add(add);

            Card list = new Card(sc);
            list.Bounds = new Rectangle(pad, add.Bottom + D(12), cw, content.Height - add.Bottom - D(12) - pad);
            content.Controls.Add(list);
            List<VirtualPhone> phones = app.Dm.Snapshot();
            if (phones.Count == 0)
            {
                NovaBox nova = new NovaBox(sc, 52);
                Label e = Ui.Centered(L.T("empty"), Fonts.Body(14f * sc), p.Muted, p.Surface, list.Width - D(8), 0);
                int block = nova.Height + D(12) + e.Height;
                nova.Location = new Point((list.Width - nova.Width) / 2, (list.Height - block) / 2);
                e.Location = new Point(D(4), nova.Bottom + D(12));
                list.Controls.Add(nova);
                list.Controls.Add(e);
                return;
            }
            Pane host = new Pane();
            host.BackColor = p.Surface;
            host.Bounds = new Rectangle(D(5), D(5), list.Width - D(10), list.Height - D(10));
            host.AutoScroll = true;
            host.HandleCreated += delegate { if (p.Dark) Frame.DarkScroll(host.Handle); };
            list.Controls.Add(host);
            int rowH = D(66), y = 0;
            int inner = phones.Count * rowH > host.Height ? host.Width - SystemInformation.VerticalScrollBarWidth : host.Width;
            for (int i = 0; i < phones.Count; i++)
            {
                AddPhoneRow(host, phones[i], y, inner, rowH, i > 0);
                y += rowH;
            }
        }

        private void AddPhoneRow(Pane host, VirtualPhone v, int y, int width, int h, bool divider)
        {
            Palette p = Theme.P;
            Pane row = new Pane();
            row.BackColor = p.Surface;
            row.Bounds = new Rectangle(0, y, width, h);
            if (divider)
                row.Paint += delegate(object s, PaintEventArgs e)
                {
                    using (Pen pen = new Pen(p.Border, Math.Max(1f, (float)Math.Floor(sc))))
                        e.Graphics.DrawLine(pen, D(18), 0, row.Width - D(18), 0);
                };
            host.Controls.Add(row);

            Mark mk = v.InUse ? Mark.Live : v.State == DevState.On ? Mark.Ready : Mark.Off;
            Glyph g = new Glyph(sc, 40, mk);
            g.Location = new Point(D(16), (h - g.Height) / 2);
            row.Controls.Add(g);

            int right = width - D(14);
            SetupJob job = v.Pending ? app.Job : null;
            bool failed = job != null && job.Phase == JobPhase.Failed;
            if (job != null)
            {
                PillButton cancel = new PillButton(sc, L.T("cancel"), false, delegate { app.CancelJob(); }, 34);
                cancel.Location = new Point(right - cancel.Width, (h - cancel.Height) / 2);
                row.Controls.Add(cancel);
                right = cancel.Left - D(10);
                if (failed)
                {
                    PillButton retry = new PillButton(sc, L.T("retry"), false, delegate { app.RetryJob(); }, 34);
                    retry.Location = new Point(cancel.Left - D(8) - retry.Width, cancel.Top);
                    row.Controls.Add(retry);
                    right = retry.Left - D(10);
                }
            }
            else if (!v.External && !v.Pending)
            {
                MoreButton more = new MoreButton(sc);
                more.Location = new Point(right - more.Width, (h - more.Height) / 2);
                more.Click += delegate { ShowRowMenu(v, more); };
                row.Controls.Add(more);
                right = more.Left - D(6);
                bool on = v.State == DevState.On || v.State == DevState.Starting;
                PillButton act = new PillButton(sc, on ? L.T("stop") : L.T("start"), false, delegate
                {
                    if (v.State == DevState.Off) app.Dm.StartAsync(v);
                    else if (v.State == DevState.On || v.State == DevState.Starting) app.Dm.StopAsync(v);
                }, 34);
                act.Enabled = app.Dm.Checked && app.StorageProgress < 0 && (v.State == DevState.Off || v.State == DevState.On);
                act.Location = new Point(right - act.Width, (h - act.Height) / 2);
                row.Controls.Add(act);
                right = act.Left - D(10);
            }

            Label name = Ui.Text(v.Name, Fonts.Strong(14.5f * sc), p.Text, p.Surface);
            name.AutoEllipsis = true;
            name.AutoSize = false;
            int tx = g.Right + D(14);
            name.Size = new Size(Math.Max(D(40), right - tx), name.PreferredHeight);
            Label detail = Ui.Text(DetailText(v), Fonts.Body(13f * sc), v.Error != null && v.State == DevState.Off ? p.Danger : p.Muted, p.Surface);
            detail.AutoEllipsis = true;
            detail.AutoSize = false;
            detail.Size = new Size(Math.Max(D(40), right - tx), detail.PreferredHeight);
            bool bar = job != null && !failed;
            int block = name.Height + D(2) + detail.Height + (bar ? D(8) : 0);
            name.Location = new Point(tx, (h - block) / 2);
            detail.Location = new Point(tx, name.Bottom + D(2));
            row.Controls.Add(name);
            row.Controls.Add(detail);
            new ToolTip().SetToolTip(detail, v.Error);
            rowDetails[v.Id] = detail;
            if (!bar) return;
            jobBar = new ProgressLine(sc, Math.Max(D(40), right - tx));
            jobBar.Location = new Point(tx, detail.Bottom + D(4));
            jobBar.Value = job.Progress;
            row.Controls.Add(jobBar);
        }

        private string DetailText(VirtualPhone v)
        {
            SetupJob job = v.Pending ? app.Job : null;
            if (job != null) return job.Phase == JobPhase.Download ? job.Detail : job.Title;
            if (v.InUse) return v.Detail() + ", " + L.T("stateInUse");
            if (v.External) return v.Detail();
            string st = v.State == DevState.On ? L.T("stateOn") : v.State == DevState.Starting ? L.T("stateStarting") : v.State == DevState.Stopping ? L.T("stateStopping") : L.T("stateOff");
            if (v.State == DevState.Off && v.Error != null) return v.Error;
            if (v.State == DevState.Off && !app.Dm.Checked) st = L.T("stateChecking");
            return v.Detail() + ", " + st;
        }

        private ContextMenuStrip NewMenu()
        {
            ContextMenuStrip m = new ContextMenuStrip();
            m.ShowImageMargin = false;
            m.Renderer = new MenuRenderer();
            m.BackColor = Theme.P.Surface;
            m.Font = Fonts.Body(14f * sc);
            m.Padding = new Padding(2, 4, 2, 4);
            m.Closed += delegate { BeginInvoke((Action)delegate { m.Dispose(); }); };
            return m;
        }

        private void ShowRowMenu(VirtualPhone v, Control anchor)
        {
            ContextMenuStrip m = NewMenu();
            ToolStripMenuItem change = new ToolStripMenuItem(L.T("editPhone"), null, delegate { editing = v; SelectTab(PageCreate); });
            change.Enabled = v.State == DevState.Off;
            m.Items.Add(change);
            m.Items.Add(new ToolStripMenuItem(L.T("openFolder"), null, delegate
            {
                try { using (Process.Start("explorer.exe", "\"" + Path.Combine(Sdk.AvdHome, v.Avd + ".avd") + "\"")) { } } catch { }
            }));
            ToolStripMenuItem del = new ToolStripMenuItem(L.T("delete"), null, delegate
            {
                if (Dialogs.Confirm(this, L.T("deleteTitle"), L.F("confirmDelete", v.Name), L.T("delete"), true)) app.Dm.Delete(v);
            });
            del.Enabled = v.State == DevState.Off;
            m.Items.Add(del);
            m.Show(anchor, new Point(anchor.Width - m.PreferredSize.Width, anchor.Height));
        }

        private void BuildCreate()
        {
            Palette p = Theme.P;
            bool edit = editing != null;
            int pad = D(24), cw = content.Width - 2 * pad, row = D(62);
            Label title = Ui.Text(L.T(edit ? "editTitle" : "createTitle"), Fonts.Head(19f * sc), p.Text, p.Bg);
            title.Location = new Point(pad + D(2), pad - D(4));
            content.Controls.Add(title);
            bool license = !edit && !Sdk.LicenseAccepted;
            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, title.Bottom + D(14), cw, edit ? row * 2 : row * 4 + D(74) + (license ? D(74) : 0));
            int y = 0, n = 1;
            foreach (VirtualPhone v in app.Dm.Snapshot()) if (v.Name.StartsWith("Twinphone")) n++;
            createName = new TextField(sc, edit ? editing.Name : n == 1 ? "Twinphone" : "Twinphone " + n, D(220));
            AddRow(card, y, row, L.T("name"), null, createName);
            y += row; card.Dividers.Add(y);
            createAccept = null;
            if (!edit)
            {
                string[] versions = new string[Sdk.Apis.Length];
                for (int i = 0; i < versions.Length; i++) versions[i] = Sdk.AndroidName(Sdk.Apis[i]);
                createVersion = new Segmented(sc, versions, 0);
                AddRow(card, y, row, L.T("version"), null, createVersion);
                y += row; card.Dividers.Add(y);
                createPlay = new Toggle(sc, true);
                AddRow(card, y, D(74), L.T("withPlay"), L.T("withPlayHint"), createPlay);
                y += D(74); card.Dividers.Add(y);
            }
            int power = 1;
            if (edit) power = editing.RamMb <= 2048 ? 0 : editing.RamMb <= 3072 ? 1 : 2;
            createPower = new Segmented(sc, new[] { L.T("light"), L.T("balanced"), L.T("strong") }, power);
            AddRow(card, y, row, L.T("power"), null, createPower);
            y += row;
            if (!edit)
            {
                card.Dividers.Add(y);
                string[] names = new string[StorageSizes.Length];
                for (int i = 0; i < names.Length; i++) names[i] = StorageSizes[i] + "\u00A0" + L.T("gb");
                createStorage = new Segmented(sc, names, 1);
                AddRow(card, y, row, L.T("storage"), null, createStorage);
                y += row;
            }
            if (license)
            {
                card.Dividers.Add(y);
                createAccept = new Toggle(sc, false);
                createAccept.Changed += delegate { UpdateCreate(); };
                PillButton read = new PillButton(sc, L.T("readLicense"), false, null, 34);
                read.Click += delegate { ShowLicense(read); };
                AddRow(card, y, D(74), L.T("accept"), L.T("acceptHint"), createAccept);
                read.Location = new Point(createAccept.Left - D(12) - read.Width, y + (D(74) - read.Height) / 2);
                card.Controls.Add(read);
                foreach (Control c in card.Controls) if (c is Label && c.Top >= y) c.MaximumSize = new Size(read.Left - D(32), 0);
            }
            content.Controls.Add(card);

            createButton = new PillButton(sc, L.T(edit ? "save" : "create"), true, delegate { if (edit) SaveEdit(); else DoCreate(); });
            createButton.Location = new Point(pad + cw - createButton.Width, card.Bottom + D(18));
            PillButton cancel = new PillButton(sc, L.T("cancel"), false, delegate { GoHome(); });
            cancel.Location = new Point(createButton.Left - D(10) - cancel.Width, createButton.Top);
            content.Controls.Add(createButton);
            content.Controls.Add(cancel);
            createHint = Ui.Text("", Fonts.Body(13f * sc), p.Muted, p.Bg);
            createHint.MaximumSize = new Size(cancel.Left - pad - D(16), 0);
            createHint.Location = new Point(pad + D(2), createButton.Top + D(10));
            content.Controls.Add(createHint);
            createName.Changed += delegate { UpdateCreate(); };
            if (!edit)
            {
                createVersion.Changed += delegate { UpdateCreate(); };
                createPlay.Changed += delegate { UpdateCreate(); };
            }
            UpdateCreate();
        }

        private void ShowLicense(PillButton from)
        {
            from.Enabled = false;
            app.LoadLicense(delegate(string text)
            {
                if (IsDisposed) return;
                if (!from.IsDisposed) from.Enabled = true;
                if (text == null) { Dialogs.Info(this, L.T("licenseTitle"), L.T("errNetwork")); return; }
                using (TextDialog d = new TextDialog(L.T("licenseTitle"), L.T("licenseHint"), text, 340, null, null)) d.ShowDialog(this);
            });
        }

        private void UpdateCreate()
        {
            if (createHint == null) return;
            bool ok = createName.Value.Trim().Length > 0;
            string hint = "";
            bool bad = false;
            if (editing == null)
            {
                int api = Sdk.Apis[createVersion.SelectedIndex];
                bool play = createPlay.Checked;
                List<string> missing = Sdk.Missing(api, play);
                if (createAccept != null && !createAccept.Checked && missing.Count > 0) ok = false;
                if (app.Job != null) ok = false;
                if (missing.Count == 0) hint = L.T("noDownload");
                else
                {
                    string key = string.Join("|", missing.ToArray());
                    long size;
                    if (Program.Demo) sizes[key] = 2390000000;
                    if (!sizes.TryGetValue(key, out size))
                    {
                        hint = L.T("sizeChecking");
                        sizes[key] = -1;
                        app.LoadSize(api, play, delegate(long v)
                        {
                            if (v > 0) sizes[key] = v; else sizes.Remove(key);
                            if (IsDisposed || createHint == null) return;
                            if (v > 0) UpdateCreate(); else SetCreateHint(L.T("sizeUnknown"), false);
                        });
                    }
                    else if (size < 0) hint = L.T("sizeChecking");
                    else
                    {
                        long need = Sdk.SpaceNeeded(size), free = Program.Demo ? long.MaxValue : Sdk.FreeSpace();
                        bad = free < need;
                        if (bad) ok = false;
                        hint = bad ? L.F("errSpace", Format.Size(need), Format.Size(free)) : L.F("download", Format.Size(size), Format.Size(need));
                    }
                }
            }
            SetCreateHint(hint, bad);
            createButton.Enabled = ok;
            createButton.Invalidate();
        }

        private void SetCreateHint(string text, bool bad)
        {
            createHint.Text = text;
            createHint.ForeColor = bad ? Theme.P.Danger : Theme.P.Muted;
            createHint.Top = createButton.Top + (createButton.Height - createHint.PreferredHeight) / 2;
        }

        private void DoCreate()
        {
            string name = createName.Value.Trim();
            if (name.Length == 0 || app.Job != null) return;
            int pi = createPower.SelectedIndex;
            SetupJob job = new SetupJob();
            job.Name = name;
            job.Api = Sdk.Apis[createVersion.SelectedIndex];
            job.PlayStore = createPlay.Checked;
            job.RamMb = Ram[pi];
            job.Cores = CoresFor(pi);
            job.StorageGb = StorageSizes[createStorage.SelectedIndex];
            app.CreatePhone(job);
            SelectTab(0);
        }

        private void SaveEdit()
        {
            VirtualPhone v = editing;
            string name = createName.Value.Trim();
            if (name.Length == 0) return;
            try
            {
                if (v.State == DevState.Off) DeviceManager.Change(v, name, Ram[createPower.SelectedIndex], CoresFor(createPower.SelectedIndex));
            }
            catch (Exception ex)
            {
                Log.Error("Change phone: " + ex);
                Dialogs.Info(this, L.T("editTitle"), L.T("errOther"));
                return;
            }
            System.Threading.ThreadPool.QueueUserWorkItem(delegate { app.Dm.Refresh(); });
            GoHome();
        }

        private void BuildPhoneApp()
        {
            Palette p = Theme.P;
            int pad = D(24), cw = content.Width - 2 * pad;
            Label title = Ui.Text(L.T("phoneTitle"), Fonts.Head(21f * sc), p.Text, p.Bg);
            title.Location = new Point(pad + D(2), D(20));
            content.Controls.Add(title);
            Label sub = Ui.Text(L.T("phoneHint"), Fonts.Body(14f * sc), p.Muted, p.Bg);
            sub.MaximumSize = new Size(cw, 0);
            sub.Location = new Point(pad + D(3), title.Top + title.PreferredHeight + D(4));
            content.Controls.Add(sub);

            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, sub.Top + sub.PreferredHeight + D(18), cw, D(300));
            QrBox qr = new QrBox(sc, Program.PhonePage, 236);
            qr.Location = new Point(D(24), (card.Height - qr.Height) / 2);
            card.Controls.Add(qr);
            int x = qr.Right + D(24), y = D(36), width = card.Width - x - D(20);
            string[] steps = { "phone1", "phone2", "phone3" };
            for (int i = 0; i < steps.Length; i++)
            {
                StepDot dot = new StepDot(sc, i + 1, false, true);
                dot.Location = new Point(x, y + i * D(80));
                card.Controls.Add(dot);
                Label t = Ui.Text(L.T(steps[i]), Fonts.Body(14f * sc), p.Text, p.Surface);
                t.MaximumSize = new Size(width - dot.Width - D(14), 0);
                t.Location = new Point(dot.Right + D(14), dot.Top + Math.Max(0, (dot.Height - t.PreferredHeight) / 2));
                card.Controls.Add(t);
            }
            content.Controls.Add(card);

            PillButton done = new PillButton(sc, L.T("done"), true, delegate { GoHome(); });
            done.Location = new Point(pad + cw - done.Width, card.Bottom + D(18));
            content.Controls.Add(done);
            PillButton open = new PillButton(sc, L.T("openPage"), false, delegate { Program.OpenPath(Program.PhonePage); });
            open.Location = new Point(pad, done.Top);
            content.Controls.Add(open);
            PillButton copy = null;
            copy = new PillButton(sc, L.T("copyLink"), false, delegate
            {
                try { Clipboard.SetText(Program.PhonePage); copy.Say(L.T("copied")); } catch (Exception ex) { Log.Warn("Clipboard: " + ex.Message); }
            });
            copy.Location = new Point(open.Right + D(10), done.Top);
            content.Controls.Add(copy);
        }

        private void BuildSettings()
        {
            int pad = D(24);
            Segmented tabs = new Segmented(sc, new[] { L.T("setGeneral"), L.T("setPhones"), L.T("setConnection") }, group);
            tabs.Location = new Point(pad, D(20));
            tabs.Changed += delegate { group = tabs.SelectedIndex; Rebuild(); };
            content.Controls.Add(tabs);
            int top = tabs.Bottom + D(16);
            if (group == 1) BuildPhoneSettings(top);
            else if (group == 2) BuildConnectionSettings(top);
            else BuildGeneralSettings(top);
        }

        private Card SettingsCard(int top, int rows, int row)
        {
            Card card = new Card(sc);
            card.Bounds = new Rectangle(D(24), top, content.Width - D(48), rows * row);
            for (int i = 1; i < rows; i++) card.Dividers.Add(row * i);
            content.Controls.Add(card);
            return card;
        }

        private void FlagRow(Card card, int index, int row, string key, bool value, string hint)
        {
            Toggle t = new Toggle(sc, value);
            t.Changed += delegate { app.SetFlag(key, t.Checked); };
            AddRow(card, row * index, row, L.T(key), hint, t);
        }

        private void BuildGeneralSettings(int top)
        {
            int row = D(70);
            Card card = SettingsCard(top, 5, row);
            Segmented lang = new Segmented(sc, new[] { "English", "Français" }, app.Cfg.Language == "fr" ? 1 : 0);
            lang.Changed += delegate { string v = lang.SelectedIndex == 1 ? "fr" : "en"; BeginInvoke((Action)delegate { app.SetLanguage(v); }); };
            AddRow(card, 0, row, L.T("language"), null, lang);
            string[] modes = { "light", "system", "dark" };
            Segmented theme = new Segmented(sc, new[] { L.T("themeLight"), L.T("themeSystem"), L.T("themeDark") }, Array.IndexOf(modes, app.Cfg.Theme));
            theme.Changed += delegate { string v = modes[theme.SelectedIndex]; BeginInvoke((Action)delegate { app.SetTheme(v); }); };
            AddRow(card, row, row, L.T("theme"), null, theme);
            Toggle startup = new Toggle(sc, app.Cfg.StartWithWindows);
            startup.Changed += delegate { app.SetStartup(startup.Checked); };
            AddRow(card, row * 2, row, L.T("startup"), null, startup);
            AddRow(card, row * 3, row, L.T("logs"), L.T("logsHint"), new PillButton(sc, L.T("open"), false, delegate { OpenLogs(); }, 34));
            if (Program.Packaged || DevTools.StoreLook)
            {
                Toggle desk = new Toggle(sc, Install.StoreShortcut);
                desk.Changed += delegate { Install.SetStoreShortcut(desk.Checked); };
                AddRow(card, row * 4, row, L.T("wDesktop"), null, desk);
            }
            else if (Install.IsInstalledCopy)
                AddRow(card, row * 4, row, L.T("uninstallTitle"), L.T("uninstallHint"), new PillButton(sc, L.T("uninstall"), false, delegate { Uninstall(); }, 34));
            else
                AddRow(card, row * 4, row, L.T("installTitle"), L.T("installHint"), new PillButton(sc, L.T("install"), false, delegate { if (app.Job == null && app.StorageProgress < 0) InstallNow(); }, 34));
        }

        private void BuildPhoneSettings(int top)
        {
            int row = D(70);
            Card card = SettingsCard(top, 6, row);
            FlagRow(card, 0, row, "startLast", app.Cfg.StartLast, null);
            FlagRow(card, 1, row, "stopOnQuit", app.Cfg.StopOnQuit, null);
            FlagRow(card, 2, row, "showWindow", app.Cfg.ShowWindow, L.T("nextStart"));
            FlagRow(card, 3, row, "findOthers", app.Cfg.FindOthers, L.T("findOthersHint"));
            Segmented gfx = new Segmented(sc, new[] { L.T("gfxCard"), L.T("gfxCpu") }, app.Cfg.SoftwareGraphics ? 1 : 0);
            gfx.Changed += delegate { app.SetFlag("softwareGraphics", gfx.SelectedIndex == 1); };
            AddRow(card, row * 4, row, L.T("graphics"), L.T("nextStart"), gfx);
            PillButton change = new PillButton(sc, L.T("change"), false, delegate { ChangeStorage(); }, 34);
            change.Enabled = app.Job == null && app.StorageProgress < 0;
            AddRow(card, row * 5, row, L.T("storageFolder"), " ", change);
            storageHint = (Label)card.Controls[card.Controls.Count - 1];
            storageHint.MaximumSize = Size.Empty;
            storageHint.AutoSize = false;
            storageHint.AutoEllipsis = true;
            storageHint.Size = new Size(change.Left - D(36), storageHint.PreferredHeight);
            storageHint.Text = Program.Demo ? @"D:\Twinphone" : Sdk.Home;
        }

        private void ChangeStorage()
        {
            string target;
            using (FolderBrowserDialog d = new FolderBrowserDialog())
            {
                d.Description = L.T("pickStorage");
                if (d.ShowDialog(this) != DialogResult.OK) return;
                target = Path.GetFileName(d.SelectedPath).Equals("Twinphone", StringComparison.OrdinalIgnoreCase) ? d.SelectedPath : Path.Combine(d.SelectedPath, "Twinphone");
            }
            if (string.Equals(Path.GetFullPath(target).TrimEnd('\\'), Path.GetFullPath(Sdk.Home).TrimEnd('\\'), StringComparison.OrdinalIgnoreCase)) return;
            string problem = app.StorageError(target);
            if (problem != null) { Dialogs.Info(this, L.T("storageFolder"), problem); return; }
            if (!Dialogs.Confirm(this, L.T("storageFolder"), L.F(Program.Packaged ? "storageAskStore" : "storageAsk", target), L.T("move"), false)) return;
            app.MoveStorage(target, delegate(string error)
            {
                if (IsDisposed) return;
                Rebuild();
                if (error != null) Dialogs.Info(this, L.T("storageFolder"), error);
            });
        }

        private void BuildConnectionSettings(int top)
        {
            int row = D(78);
            Card card = SettingsCard(top, 4, row);
            Pane box = new Pane();
            box.BackColor = Theme.P.Surface;
            TextField port = new TextField(sc, app.Cfg.Port.ToString(), D(92));
            port.DigitsOnly(5);
            Action apply = delegate
            {
                int v;
                int.TryParse(port.Value, out v);
                string error = app.SetPort(v);
                if (error != null) Dialogs.Info(this, L.T("port"), error); else Rebuild();
            };
            PillButton save = new PillButton(sc, L.T("apply"), false, delegate { apply(); });
            save.Enabled = false;
            port.Changed += delegate { save.Enabled = port.Value != app.Cfg.Port.ToString(); save.Invalidate(); };
            port.OnEnter(apply);
            save.Location = new Point(port.Width + D(8), 0);
            box.Size = new Size(save.Right, D(40));
            box.Controls.Add(port);
            box.Controls.Add(save);
            AddRow(card, 0, row, L.T("port"), L.T("portHint"), box);
            FlagRow(card, 1, row, "allowPairing", app.Cfg.AllowPairing, L.T("allowPairingHint"));
            List<PairedPhone> phones = Phones.All();
            PillButton manage = null;
            manage = new PillButton(sc, L.T("manage"), false, delegate { ShowPaired(manage); }, 34);
            manage.Enabled = phones.Count > 0;
            AddRow(card, row * 2, row, L.T("paired"), phones.Count == 0 ? L.T("pairedNone") : L.F(phones.Count == 1 ? "pairedOne" : "pairedMany", phones.Count), manage);
            bool store = Program.Packaged || DevTools.StoreLook;
            PillButton fw = store ? new PillButton(sc, L.T("help"), false, delegate { ShowFirewallHelp(); }, 34)
                : new PillButton(sc, app.FirewallReady ? L.T("firewallOk") : L.T("allow"), !app.FirewallReady, delegate { app.AllowFirewall(); }, 34);
            fw.Enabled = store || !app.FirewallReady;
            AddRow(card, row * 3, row, L.T("firewallTitle"), L.T(store ? "firewallStore" : "firewallHint"), fw);
        }

        private void ShowFirewallHelp()
        {
            using (TextDialog d = FirewallHelp(app.Cfg.Port)) d.ShowDialog(this);
        }

        public static TextDialog FirewallHelp(int port)
        {
            string command = Firewall.Command(port);
            return new TextDialog(L.T("firewallTitle"), L.T("firewallSteps"), command, 190, L.T("copyCommand"), delegate
            {
                try { Clipboard.SetText(command); } catch (Exception ex) { Log.Warn("Clipboard: " + ex.Message); }
            });
        }

        private void ShowPaired(Control anchor)
        {
            ContextMenuStrip m = NewMenu();
            List<PairedPhone> phones = Phones.All();
            phones.Sort(delegate(PairedPhone a, PairedPhone b) { return b.LastSeen.CompareTo(a.LastSeen); });
            foreach (PairedPhone x in phones.GetRange(0, Math.Min(8, phones.Count)))
            {
                string id = x.Id;
                m.Items.Add(new ToolStripMenuItem(L.F("forgetOne", x.Name.Replace("&", "&&")), null, delegate { Phones.Forget(id); Rebuild(); }));
            }
            m.Items.Add(new ToolStripSeparator());
            m.Items.Add(new ToolStripMenuItem(L.T("forgetAll"), null, delegate
            {
                if (!Dialogs.Confirm(this, L.T("paired"), L.T("forgetAsk"), L.T("forgetAll"), true)) return;
                Phones.Forget(null);
                Rebuild();
            }));
            m.Show(anchor, new Point(anchor.Width - m.PreferredSize.Width, anchor.Height));
        }

        private void BuildAbout()
        {
            Palette p = Theme.P;
            int width = content.Width;
            ImageBox icon = new ImageBox(sc, Icons.App(D(88), Mark.Ready));
            icon.Location = new Point((width - icon.Width) / 2, D(64));
            content.Controls.Add(icon);
            Label name = Ui.Centered("Twinphone", Fonts.Head(24f * sc), p.Text, p.Bg, width, icon.Bottom + D(14));
            content.Controls.Add(name);
            Label version = Ui.Centered(L.F("versionLabel", Program.Version), Fonts.Body(13.5f * sc), p.Muted, p.Bg, width, name.Bottom + D(2));
            content.Controls.Add(version);
            int inner = width - D(120);
            Label about = Ui.Centered(L.T("about"), Fonts.Body(15f * sc), p.Text, p.Bg, inner, version.Bottom + D(18));
            about.Left = (width - inner) / 2;
            content.Controls.Add(about);
            NovaLink nova = new NovaLink(sc, "NovaFox", L.T("novaSub"));
            nova.Location = new Point((width - nova.Width) / 2, about.Bottom + D(30));
            content.Controls.Add(nova);
            Label legal = Ui.Centered(L.T("legal"), Fonts.Body(12f * sc), p.Muted, p.Bg, inner, 0);
            legal.Location = new Point((width - inner) / 2, content.Height - D(24) - legal.Height);
            content.Controls.Add(legal);
        }

        private static void OpenLogs()
        {
            try
            {
                Directory.CreateDirectory(Program.LogsDir);
                using (Process.Start("explorer.exe", "\"" + Program.LogsDir + "\"")) { }
            }
            catch (Exception ex) { Log.Error("Could not open logs folder: " + ex.Message); }
        }
    }
}
'@,
@'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Twinphone")]
[assembly: AssemblyVersion("1.3.0.0")]

namespace Twinphone
{
    public static class Program
    {
        private static string Id { get { return Test ? "Local\\Twinphone-test" : "Local\\Twinphone-6c1f2e88"; } }
        public const string ServerVersion = "5.0.1";
        internal static string Script;
        internal static string Root;
        internal static string AppDir;
        internal static bool IsExe;
        internal static string PackageFamily;
        internal static Form Splash;
        internal static Action<Form> Ready;
        internal static bool Packaged { get { return PackageFamily != null; } }
        internal static string AppRoot { get { return IsExe ? AppDir : Path.GetDirectoryName(AppDir); } }
        internal static string AssetsDir { get { return Path.Combine(AppRoot, "assets"); } }
        internal const string PhonePage = "https://novafox.fr/apps/twinphone/#phone";

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] private static extern int GetCurrentPackageFamilyName(ref uint length, StringBuilder name);

        private static string FindPackage()
        {
            try
            {
                uint len = 256;
                StringBuilder sb = new StringBuilder((int)len);
                return GetCurrentPackageFamilyName(ref len, sb) == 0 && sb.Length > 0 ? sb.ToString() : null;
            }
            catch { return null; }
        }

        internal static bool Test { get { return !string.IsNullOrEmpty(Environment.GetEnvironmentVariable("TWINPHONE_HOME")); } }
        internal static bool Demo = Environment.GetEnvironmentVariable("TWINPHONE_DEMO") == "1";

        internal static readonly bool PhoneKeyboard = Environment.GetEnvironmentVariable("TWINPHONE_PHONEKEYS") == "1";

        public static string Version
        {
            get { Version v = typeof(Program).Assembly.GetName().Version; return v.Major + "." + v.Minor + "." + v.Build; }
        }

        internal static string DataDir { get { return Path.Combine(Root, "data"); } }
        internal static string LogsDir { get { return Path.Combine(Root, "logs"); } }

        internal static string LauncherExe { get { return Path.Combine(Environment.SystemDirectory, "conhost.exe"); } }

        internal static string LauncherArgs { get { return ArgsFor(Script); } }

        internal static string ArgsFor(string script)
        {
            return "--headless \"" + Path.Combine(Environment.SystemDirectory, @"WindowsPowerShell\v1.0\powershell.exe") +
                       "\" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"" + script + "\"";
        }

        internal static string LaunchCommand { get { return "\"" + LauncherExe + "\" " + LauncherArgs; } }

        public static int RunFromExe(string exe, string[] args)
        {
            IsExe = true;
            PackageFamily = FindPackage();
            List<string> a = new List<string>(args ?? new string[0]);
            string home = null;
            if (Packaged)
            {
                home = Path.Combine(Path.Combine(Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Packages"), PackageFamily), "LocalState");
                if (Startup.LaunchedByTask()) a.Add("--autostart");
            }
            return Run(exe, a.ToArray(), null, home);
        }

        public static int RunFromScript(string scriptPath, string[] args, object splash)
        {
            return Run(scriptPath, args, splash, null);
        }

        internal static void CloseSplash()
        {
            Form s = Splash;
            Splash = null;
            if (s == null) return;
            try { s.Close(); s.Dispose(); } catch { }
        }

        internal static void OpenPath(string path)
        {
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo(path);
                psi.UseShellExecute = true;
                using (Process.Start(psi)) { }
            }
            catch (Exception ex) { Log.Warn("Open " + path + ": " + ex.Message); }
        }

        private static int Run(string scriptPath, string[] args, object splash, string fixedRoot)
        {
            Splash = splash as Form;
            Script = scriptPath;
            AppDir = Path.GetDirectoryName(scriptPath);
            string home = Environment.GetEnvironmentVariable("TWINPHONE_HOME");
            Root = fixedRoot ?? (string.IsNullOrEmpty(home) ? AppRoot : home);
            try { Native.SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch { }

            List<string> a = new List<string>(args ?? new string[0]);
            if (a.Contains("--exit")) { Signal(Id + "-exit"); return 0; }
            int render = a.IndexOf("--render-ui");
            if (render >= 0 && render + 1 < a.Count) { DevTools.Render(a[render + 1]); return 0; }
            int assets = a.IndexOf("--write-assets");
            if (assets >= 0 && assets + 1 < a.Count) { Install.WriteAssets(a[assets + 1]); return 0; }
            int tiles = a.IndexOf("--store-images");
            if (tiles >= 0 && tiles + 1 < a.Count) { Install.WriteStoreImages(a[tiles + 1]); return 0; }
            int shots = a.IndexOf("--store-shots");
            if (shots >= 0 && shots + 1 < a.Count) { DevTools.StoreShots(a[shots + 1]); return 0; }
            int serve = a.IndexOf("--servetest");
            if (serve >= 0) Environment.Exit(DevTools.ServeTest(15));
            int test = a.IndexOf("--selftest");
            if (test >= 0) Environment.Exit(DevTools.SelfTest(test + 1 < a.Count ? a[test + 1] : null));
            bool autostart = a.Contains("--autostart");

            try { Application.EnableVisualStyles(); } catch { }
            try { Application.SetCompatibleTextRenderingDefault(false); } catch { }
            try { Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException); } catch { }
            Application.ThreadException += delegate(object s, ThreadExceptionEventArgs e) { Log.Error("Unhandled: " + e.Exception); };
            AppDomain.CurrentDomain.UnhandledException += delegate(object s, UnhandledExceptionEventArgs e) { Log.Error("Fatal: " + e.ExceptionObject); };

            if (a.Contains("--uninstall") && !Packaged)
            {
                Prepare();
                if (!Dialogs.Confirm(null, L.T("uninstallTitle"), L.T("uninstallAsk"), L.T("uninstall"), true)) return 0;
                Signal(Id + "-exit");
                WaitGone(60000);
                Install.Uninstall();
                Dialogs.Info(null, L.T("uninstallTitle"), L.T("uninstallDone"));
                return 0;
            }

            if (a.Contains("--wait")) WaitGone(60000);

            if (!autostart && !IsRunning())
            {
                Settings cfg = Prepare();
                if (Install.NeedsWelcome(cfg))
                {
                    CloseSplash();
                    string installed;
                    if (WelcomeForm.Ask(cfg, out installed) != DialogResult.OK) return 0;
                    if (installed != null)
                    {
                        Install.Launch(installed);
                        return 0;
                    }
                }
            }

            bool created;
            using (Mutex mutex = new Mutex(true, Id, out created))
            {
                if (!created)
                {
                    CloseSplash();
                    if (!autostart) Signal(Id + "-show");
                    return 0;
                }
                using (EventWaitHandle show = new EventWaitHandle(false, EventResetMode.AutoReset, Id + "-show"))
                using (EventWaitHandle exit = new EventWaitHandle(false, EventResetMode.AutoReset, Id + "-exit"))
                {
                    TrayApp app = new TrayApp(!autostart, false);
                    Thread watcher = new Thread(delegate()
                    {
                        try
                        {
                            WaitHandle[] handles = { show, exit };
                            while (true)
                            {
                                int i = WaitHandle.WaitAny(handles);
                                if (i == 0) app.Post(app.OpenWindow);
                                else { app.Post(app.ExitApp); return; }
                            }
                        }
                        catch { }
                    });
                    watcher.IsBackground = true;
                    watcher.Start();
                    Application.Run(app);
                    Environment.Exit(0);
                }
            }
            return 0;
        }

        private static Settings Prepare()
        {
            Settings cfg = Settings.Load();
            L.Lang = cfg.Language;
            Theme.Apply(cfg.Theme);
            return cfg;
        }

        private static void WaitGone(int ms)
        {
            Stopwatch sw = Stopwatch.StartNew();
            while (IsRunning() && sw.ElapsedMilliseconds < ms) Thread.Sleep(150);
        }

        private static bool IsRunning()
        {
            try { using (Mutex.OpenExisting(Id)) return true; }
            catch { return false; }
        }

        private static void Signal(string name)
        {
            try { Native.AllowSetForegroundWindow(-1); } catch { }
            try
            {
                using (EventWaitHandle ev = EventWaitHandle.OpenExisting(name)) ev.Set();
            }
            catch { }
        }
    }

    internal static class Startup
    {
        private const string RunKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
        private static string Name { get { return Program.Test ? "Twinphone-Test" : "Twinphone"; } }

        private static object StoreCall(string name, object arg)
        {
            try
            {
                Type t = typeof(Program).Assembly.GetType("Twinphone.StoreTask");
                if (t == null) return null;
                MethodInfo m = t.GetMethod(name);
                return m.Invoke(null, m.GetParameters().Length == 0 ? null : new[] { arg });
            }
            catch (Exception ex) { Log.Warn("Startup task: " + (ex.InnerException ?? ex).Message); return null; }
        }

        public static bool LaunchedByTask() { object r = StoreCall("AtStartup", null); return r is bool && (bool)r; }

        public static void Set(bool on)
        {
            if (Program.Packaged) { StoreCall("Set", on); return; }
            try
            {
                using (RegistryKey k = Registry.CurrentUser.CreateSubKey(RunKey))
                {
                    if (on) k.SetValue(Name, Program.LaunchCommand + " --autostart");
                    else if (k.GetValue(Name) != null) k.DeleteValue(Name, false);
                }
                Log.Info(on ? "Start with Windows on" : "Start with Windows off");
            }
            catch (Exception ex) { Log.Error("Could not update start with Windows: " + ex.Message); }
        }

        public static bool IsSet()
        {
            if (Program.Packaged) { object r = StoreCall("IsSet", null); return r is bool && (bool)r; }
            try
            {
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(RunKey))
                {
                    string v = k == null ? null : k.GetValue(Name) as string;
                    return v != null && v.IndexOf(Program.Script, StringComparison.OrdinalIgnoreCase) >= 0;
                }
            }
            catch { return false; }
        }
    }

    internal static class Firewall
    {
        private const string Rule = "Twinphone";

        private static string Show()
        {
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo("netsh", "advfirewall firewall show rule name=" + Rule);
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                psi.RedirectStandardOutput = true;
                using (Process p = Process.Start(psi))
                {
                    string text = p.StandardOutput.ReadToEnd();
                    p.WaitForExit(8000);
                    return p.ExitCode == 0 ? text : null;
                }
            }
            catch { return null; }
        }

        public static bool Ready(int port)
        {
            if (Program.Packaged) return true;
            string text = Show();
            return text != null && Regex.IsMatch(text, @"(?<!\d)" + port + @"(?!\d)") && Regex.IsMatch(text, @"(?<!\d)" + Bridge.DiscoveryPort + @"(?!\d)");
        }

        public static string Command(int port)
        {
            return "Remove-NetFirewallRule -DisplayName " + Rule + " -ErrorAction SilentlyContinue\r\n" +
                   "New-NetFirewallRule -DisplayName " + Rule + " -Direction Inbound -Action Allow -Protocol TCP -LocalPort " + port + " -RemoteAddress LocalSubnet,100.64.0.0/10\r\n" +
                   "New-NetFirewallRule -DisplayName " + Rule + " -Direction Inbound -Action Allow -Protocol UDP -LocalPort " + Bridge.DiscoveryPort + " -RemoteAddress LocalSubnet,100.64.0.0/10";
        }

#if STORE
        public static void Remove() { }

        public static void Allow(int port) { }
#else
        public static void Remove()
        {
            if (Show() == null) return;
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo("netsh.exe", "advfirewall firewall delete rule name=" + Rule);
                psi.UseShellExecute = true;
                psi.Verb = "runas";
                psi.WindowStyle = ProcessWindowStyle.Hidden;
                using (Process p = Process.Start(psi)) p.WaitForExit(30000);
                Log.Info("Firewall rule removed");
            }
            catch (Exception ex) { Log.Warn("Firewall rule: " + ex.Message); }
        }

        public static void Allow(int port)
        {
            string remote = "remoteip=localsubnet,100.64.0.0/10";
            string cmd = "/c netsh advfirewall firewall delete rule name=" + Rule + " >nul 2>&1 & " +
                         "netsh advfirewall firewall add rule name=" + Rule + " dir=in action=allow protocol=TCP localport=" + port + " profile=any " + remote + " & " +
                         "netsh advfirewall firewall add rule name=" + Rule + " dir=in action=allow protocol=UDP localport=" + Bridge.DiscoveryPort + " profile=any " + remote;
            ProcessStartInfo psi = new ProcessStartInfo("cmd.exe", cmd);
            psi.UseShellExecute = true;
            psi.Verb = "runas";
            psi.WindowStyle = ProcessWindowStyle.Hidden;
            using (Process p = Process.Start(psi)) p.WaitForExit(30000);
            Log.Info("Firewall rule added for port " + port);
        }
#endif
    }
}
'@,
@'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Text;

namespace Twinphone
{
    internal static class Qr
    {
        private static readonly int[] EccPerBlock = { 0, 10, 16, 26, 18, 24, 16, 18, 22, 22, 26 };
        private static readonly int[] Blocks = { 0, 1, 1, 1, 2, 2, 4, 4, 4, 5, 5 };

        private static int RawModules(int ver)
        {
            int r = (16 * ver + 128) * ver + 64;
            if (ver >= 2)
            {
                int align = ver / 7 + 2;
                r -= (25 * align - 10) * align - 55;
                if (ver >= 7) r -= 36;
            }
            return r;
        }

        private static int DataWords(int ver) { return RawModules(ver) / 8 - EccPerBlock[ver] * Blocks[ver]; }

        public static bool[,] Encode(string text)
        {
            byte[] data = Encoding.UTF8.GetBytes(text);
            int ver = 1;
            while (true)
            {
                if (ver > 10) throw new ArgumentException("Text too long");
                int bits = 4 + (ver < 10 ? 8 : 16) + data.Length * 8;
                if (bits <= DataWords(ver) * 8) break;
                ver++;
            }
            List<bool> bb = new List<bool>();
            Append(bb, 4, 4);
            Append(bb, data.Length, ver < 10 ? 8 : 16);
            foreach (byte b in data) Append(bb, b, 8);
            int cap = DataWords(ver) * 8;
            Append(bb, 0, Math.Min(4, cap - bb.Count));
            Append(bb, 0, (8 - bb.Count % 8) % 8);
            for (int pad = 0xEC; bb.Count < cap; pad ^= 0xEC ^ 0x11) Append(bb, pad, 8);
            byte[] words = new byte[bb.Count / 8];
            for (int i = 0; i < bb.Count; i++) if (bb[i]) words[i >> 3] |= (byte)(1 << (7 - (i & 7)));
            return new Builder(ver, Interleave(ver, words)).Result();
        }

        private static void Append(List<bool> bb, int value, int len)
        {
            for (int i = len - 1; i >= 0; i--) bb.Add(((value >> i) & 1) != 0);
        }

        private static byte[] Interleave(int ver, byte[] data)
        {
            int blocks = Blocks[ver], ecc = EccPerBlock[ver], raw = RawModules(ver) / 8;
            int shortCount = blocks - raw % blocks, shortLen = raw / blocks;
            byte[] div = Divisor(ecc);
            byte[][] all = new byte[blocks][];
            for (int i = 0, k = 0; i < blocks; i++)
            {
                int len = shortLen - ecc + (i < shortCount ? 0 : 1);
                byte[] dat = new byte[len];
                Array.Copy(data, k, dat, 0, len);
                k += len;
                byte[] block = new byte[shortLen + 1];
                Array.Copy(dat, block, len);
                Array.Copy(Remainder(dat, div), 0, block, block.Length - ecc, ecc);
                all[i] = block;
            }
            byte[] result = new byte[raw];
            for (int i = 0, k = 0; i < all[0].Length; i++)
                for (int j = 0; j < blocks; j++)
                    if (i != shortLen - ecc || j >= shortCount) result[k++] = all[j][i];
            return result;
        }

        private static byte[] Divisor(int degree)
        {
            byte[] r = new byte[degree];
            r[degree - 1] = 1;
            int root = 1;
            for (int i = 0; i < degree; i++)
            {
                for (int j = 0; j < degree; j++)
                {
                    r[j] = Mul(r[j], root);
                    if (j + 1 < degree) r[j] ^= r[j + 1];
                }
                root = Mul(root, 2);
            }
            return r;
        }

        private static byte[] Remainder(byte[] data, byte[] div)
        {
            byte[] r = new byte[div.Length];
            foreach (byte b in data)
            {
                int f = b ^ r[0];
                Array.Copy(r, 1, r, 0, r.Length - 1);
                r[r.Length - 1] = 0;
                for (int i = 0; i < r.Length; i++) r[i] ^= Mul(div[i], f);
            }
            return r;
        }

        private static byte Mul(int x, int y)
        {
            int z = 0;
            for (int i = 7; i >= 0; i--)
            {
                z = (z << 1) ^ ((z >> 7) * 0x11D);
                z ^= ((y >> i) & 1) * x;
            }
            return (byte)z;
        }

        private sealed class Builder
        {
            private readonly int ver, size;
            private readonly bool[,] m, fixedCell;

            public Builder(int ver, byte[] words)
            {
                this.ver = ver;
                size = ver * 4 + 17;
                m = new bool[size, size];
                fixedCell = new bool[size, size];
                Patterns();
                Data(words);
                int best = 0, low = int.MaxValue;
                for (int i = 0; i < 8; i++)
                {
                    Mask(i);
                    FormatBits(i);
                    int p = Penalty();
                    if (p < low) { low = p; best = i; }
                    Mask(i);
                }
                Mask(best);
                FormatBits(best);
            }

            public bool[,] Result() { return m; }

            private void Set(int x, int y, bool on) { m[x, y] = on; fixedCell[x, y] = true; }

            private void Patterns()
            {
                for (int i = 0; i < size; i++) { Set(6, i, i % 2 == 0); Set(i, 6, i % 2 == 0); }
                Finder(3, 3); Finder(size - 4, 3); Finder(3, size - 4);
                int[] pos = Align();
                for (int i = 0; i < pos.Length; i++)
                    for (int j = 0; j < pos.Length; j++)
                    {
                        if ((i == 0 && j == 0) || (i == 0 && j == pos.Length - 1) || (i == pos.Length - 1 && j == 0)) continue;
                        for (int dy = -2; dy <= 2; dy++)
                            for (int dx = -2; dx <= 2; dx++) Set(pos[i] + dx, pos[j] + dy, Math.Max(Math.Abs(dx), Math.Abs(dy)) != 1);
                    }
                FormatBits(0);
                if (ver < 7) return;
                int rem = ver;
                for (int i = 0; i < 12; i++) rem = (rem << 1) ^ ((rem >> 11) * 0x1F25);
                int bits = ver << 12 | rem;
                for (int i = 0; i < 18; i++)
                {
                    bool on = ((bits >> i) & 1) != 0;
                    int a = size - 11 + i % 3, b = i / 3;
                    Set(a, b, on); Set(b, a, on);
                }
            }

            private int[] Align()
            {
                if (ver == 1) return new int[0];
                int n = ver / 7 + 2, step = (ver * 8 + n * 3 + 5) / (n * 4 - 4) * 2;
                int[] r = new int[n];
                r[0] = 6;
                for (int i = n - 1, p = size - 7; i >= 1; i--, p -= step) r[i] = p;
                return r;
            }

            private void Finder(int x, int y)
            {
                for (int dy = -4; dy <= 4; dy++)
                    for (int dx = -4; dx <= 4; dx++)
                    {
                        int d = Math.Max(Math.Abs(dx), Math.Abs(dy)), xx = x + dx, yy = y + dy;
                        if (xx >= 0 && xx < size && yy >= 0 && yy < size) Set(xx, yy, d != 2 && d != 4);
                    }
            }

            private void FormatBits(int mask)
            {
                int data = mask, rem = data;
                for (int i = 0; i < 10; i++) rem = (rem << 1) ^ ((rem >> 9) * 0x537);
                int bits = (data << 10 | rem) ^ 0x5412;
                Func<int, bool> b = delegate(int i) { return ((bits >> i) & 1) != 0; };
                for (int i = 0; i <= 5; i++) Set(8, i, b(i));
                Set(8, 7, b(6)); Set(8, 8, b(7)); Set(7, 8, b(8));
                for (int i = 9; i < 15; i++) Set(14 - i, 8, b(i));
                for (int i = 0; i < 8; i++) Set(size - 1 - i, 8, b(i));
                for (int i = 8; i < 15; i++) Set(8, size - 15 + i, b(i));
                Set(8, size - 8, true);
            }

            private void Data(byte[] words)
            {
                int i = 0;
                for (int right = size - 1; right >= 1; right -= 2)
                {
                    if (right == 6) right = 5;
                    for (int v = 0; v < size; v++)
                        for (int j = 0; j < 2; j++)
                        {
                            int x = right - j;
                            bool up = ((right + 1) & 2) == 0;
                            int y = up ? size - 1 - v : v;
                            if (fixedCell[x, y] || i >= words.Length * 8) continue;
                            m[x, y] = ((words[i >> 3] >> (7 - (i & 7))) & 1) != 0;
                            i++;
                        }
                }
            }

            private void Mask(int k)
            {
                for (int y = 0; y < size; y++)
                    for (int x = 0; x < size; x++)
                    {
                        if (fixedCell[x, y]) continue;
                        bool flip;
                        switch (k)
                        {
                            case 0: flip = (x + y) % 2 == 0; break;
                            case 1: flip = y % 2 == 0; break;
                            case 2: flip = x % 3 == 0; break;
                            case 3: flip = (x + y) % 3 == 0; break;
                            case 4: flip = (x / 3 + y / 2) % 2 == 0; break;
                            case 5: flip = x * y % 2 + x * y % 3 == 0; break;
                            case 6: flip = (x * y % 2 + x * y % 3) % 2 == 0; break;
                            default: flip = ((x + y) % 2 + x * y % 3) % 2 == 0; break;
                        }
                        if (flip) m[x, y] = !m[x, y];
                    }
            }

            private int Penalty()
            {
                int p = 0, dark = 0;
                for (int pass = 0; pass < 2; pass++)
                    for (int a = 0; a < size; a++)
                    {
                        int run = 0;
                        bool last = false;
                        for (int b = 0; b < size; b++)
                        {
                            bool c = pass == 0 ? m[b, a] : m[a, b];
                            if (b > 0 && c == last) run++; else { run = 1; last = c; }
                            if (run == 5) p += 3; else if (run > 5) p++;
                            if (pass == 0 && c) dark++;
                        }
                    }
                for (int y = 0; y < size - 1; y++)
                    for (int x = 0; x < size - 1; x++)
                        if (m[x, y] == m[x + 1, y] && m[x, y] == m[x, y + 1] && m[x, y] == m[x + 1, y + 1]) p += 3;
                return p + Math.Abs(dark * 20 - size * size * 10) / (size * size) * 10;
            }
        }

        public static void Draw(Graphics g, Rectangle r, string text)
        {
            bool[,] q = Encode(text);
            int n = q.GetLength(0), unit = Math.Max(1, Math.Min(r.Width, r.Height) / (n + 8));
            int x0 = r.X + (r.Width - n * unit) / 2, y0 = r.Y + (r.Height - n * unit) / 2;
            using (SolidBrush br = new SolidBrush(Theme.Charcoal))
                for (int y = 0; y < n; y++)
                    for (int x = 0; x < n; x++)
                        if (q[x, y]) g.FillRectangle(br, x0 + x * unit, y0 + y * unit, unit, unit);
        }
    }
}
'@,
@'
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
'@,
@'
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
'@,
@'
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
'@,
@'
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
'@,
@'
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
        public Color Orange, OrangeHover, OrangeSoft, OnOrange, Danger, Success;
    }

    internal static class Theme
    {
        public static Palette P = Make(false);

        public static Color C(int rgb) { return Color.FromArgb(255, (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255); }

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
            p.Success = C(0x3E9B6A);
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
        private static readonly PrivateFontCollection pfc = new PrivateFontCollection();
        private static readonly Dictionary<string, FontFamily> families = new Dictionary<string, FontFamily>(StringComparer.OrdinalIgnoreCase);
        private static string head = "Segoe UI Semibold", body = "Segoe UI", strong = "Segoe UI Semibold";
        private static bool loaded;

        [System.Runtime.InteropServices.DllImport("gdi32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
        private static extern int AddFontResourceEx(string file, uint flags, IntPtr reserved);

        public static void Load(string dir)
        {
            if (loaded) return;
            loaded = true;
            foreach (string f in new[] { "Poppins-SemiBold.ttf", "Inter-Regular.ttf", "Inter-SemiBold.ttf" })
            {
                string path = System.IO.Path.Combine(dir, f);
                if (!System.IO.File.Exists(path)) continue;
                try
                {
                    AddFontResourceEx(path, 0x10, IntPtr.Zero);
                    pfc.AddFontFile(path);
                }
                catch { }
            }
            foreach (FontFamily fam in pfc.Families) families[fam.Name] = fam;
            if (families.ContainsKey("SD Poppins SemiBold")) head = "SD Poppins SemiBold";
            if (families.ContainsKey("SD Inter")) body = "SD Inter";
            if (families.ContainsKey("SD Inter SemiBold")) strong = "SD Inter SemiBold";
        }

        public static Font Head(float px) { return Get(head, px); }
        public static Font Body(float px) { return Get(body, px); }
        public static Font Strong(float px) { return Get(strong, px); }

        private static Font Get(string family, float px)
        {
            if (!loaded && Program.AppDir != null) Load(System.IO.Path.Combine(Program.AssetsDir, "fonts"));
            px = (float)Math.Round(px, 1);
            string key = family + "|" + px;
            Font f;
            lock (cache)
            {
                if (!cache.TryGetValue(key, out f))
                {
                    FontFamily fam;
                    f = families.TryGetValue(family, out fam) ? new Font(fam, px, FontStyle.Regular, GraphicsUnit.Pixel) : new Font(family, px, FontStyle.Regular, GraphicsUnit.Pixel);
                    cache[key] = f;
                }
            }
            return f;
        }
    }
}
'@,
@'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

namespace Twinphone
{
    internal sealed class TrayApp : ApplicationContext
    {
        public readonly Settings Cfg;
        public readonly DeviceManager Dm;
        public readonly Bridge Br;
        private readonly bool preview;
        private readonly Control invoker;
        private NotifyIcon tray;
        private ContextMenuStrip menu;
        private Icon trayIcon;
        private Mark trayMark = (Mark)(-1);
        private MainForm window;
        private bool exiting;
        private int pendingRefresh;

        public SetupJob Job;
        public bool FirewallReady = true;
        public string VirtProblem;
        public double StorageProgress = -1;

        public TrayApp(bool showWindow, bool preview)
        {
            this.preview = preview;
            invoker = new Control();
            invoker.CreateControl();
            Cfg = Settings.Load();
            L.Lang = Cfg.Language;
            Theme.Apply(Cfg.Theme);
            Dm = new DeviceManager(Cfg);
            Br = new Bridge(Cfg, Dm);
            if (preview) return;
            if (!Cfg.SetupKnown)
            {
                Cfg.SetupKnown = true;
                Cfg.SetupDone = DeviceManager.HasAvds() || Phones.All().Count > 0;
                Cfg.Save();
            }
            if (Program.Packaged) { bool on = Startup.IsSet(); if (on != Cfg.StartWithWindows) { Cfg.StartWithWindows = on; Cfg.Save(); } }

            Dm.Changed += Notify;
            Br.Changed += Notify;
            menu = new ContextMenuStrip();
            menu.ShowImageMargin = false;
            menu.Padding = new Padding(2, 4, 2, 4);
            menu.Opening += delegate { BuildMenu(); };
            BuildMenu();
            tray = new NotifyIcon();
            tray.ContextMenuStrip = menu;
            tray.MouseClick += delegate(object s, MouseEventArgs e) { if (e.Button == MouseButtons.Left) OpenWindow(); };
            UpdateTray();
            tray.Visible = true;

            if (Cfg.StartWithWindows != Startup.IsSet()) Startup.Set(Cfg.StartWithWindows);
            SystemEvents.UserPreferenceChanged += OnUserPreference;
            Install.FixPaths(Sdk.AvdHome);
            Install.RefreshShortcuts();
            Br.Begin();
            Dm.Begin();
            ThreadPool.QueueUserWorkItem(delegate { FirewallReady = Firewall.Ready(Cfg.Port); VirtProblem = Virt.Problem(); if (VirtProblem != null) Log.Warn("Virtualization: " + VirtProblem); Notify(); });
            if (Cfg.StartLast && Sdk.ToolsReady)
            {
                ThreadPool.QueueUserWorkItem(delegate
                {
                    Thread.Sleep(1500);
                    Dm.Refresh();
                    VirtualPhone p = Dm.Find(Cfg.LastDevice);
                    if (p != null && p.State == DevState.Off) Dm.StartAsync(p);
                });
            }
            Log.Info("Started, version " + Program.Version);
            if (showWindow) Post(OpenWindow);
        }

        public void Post(Action a)
        {
            try { if (!invoker.IsDisposed) invoker.BeginInvoke(a); }
            catch { }
        }

        public Mark CurrentMark
        {
            get
            {
                if (Br.Sessions().Count > 0) return Mark.Live;
                foreach (VirtualPhone p in Dm.Snapshot()) if (!p.External && p.State == DevState.On) return Mark.Ready;
                return Mark.Off;
            }
        }

        private void Notify()
        {
            if (Interlocked.Exchange(ref pendingRefresh, 1) == 1) return;
            Post(delegate
            {
                Interlocked.Exchange(ref pendingRefresh, 0);
                UpdateTray();
                if (window != null && !window.IsDisposed) window.RefreshState();
            });
        }

        private void UpdateTray()
        {
            if (tray == null) return;
            Mark m = CurrentMark;
            if (m != trayMark)
            {
                trayMark = m;
                Icon old = trayIcon;
                trayIcon = Icons.MakeIcon(Math.Max(16, SystemInformation.SmallIconSize.Width), m);
                tray.Icon = trayIcon;
                if (old != null) old.Dispose();
            }
            string tip = "Twinphone\n" + StatusTitle();
            tray.Text = tip.Length > 63 ? tip.Substring(0, 63) : tip;
        }

        public string StatusTitle()
        {
            if (Br.ListenError != null) return L.T("stPortBusy");
            List<Session> live = Br.Sessions();
            if (live.Count > 0) return L.F("stLive", live[0].Phone.Name);
            bool any = false;
            foreach (VirtualPhone p in Dm.Snapshot()) if (p.Avd != null || p.External) any = true;
            if (!any) return L.T("stEmpty");
            return L.T("stReady");
        }

        public string StatusHint()
        {
            if (Br.ListenError != null) return L.F("hintPortBusy", Cfg.Port);
            List<Session> live = Br.Sessions();
            if (live.Count > 1) return L.F("hintLiveMany", live.Count);
            if (live.Count == 1) return L.F("hintLive", live[0].Device.Name);
            bool any = false;
            foreach (VirtualPhone p in Dm.Snapshot()) if (p.Avd != null || p.External) any = true;
            if (!any) return L.T("hintEmpty");
            return L.F("hintReady", Bridge.PcName);
        }

        private void BuildMenu()
        {
            Palette p = Theme.P;
            MonitorInfo mon = Monitors.AtCursor();
            float px = 14f * (mon == null ? 1f : mon.Dpi / 96f);
            menu.Items.Clear();
            menu.Font = Fonts.Body(px);
            menu.Renderer = new MenuRenderer();
            menu.BackColor = p.Surface;
            ToolStripMenuItem title = new ToolStripMenuItem("Twinphone");
            title.Enabled = false;
            title.Font = Fonts.Strong(px);
            menu.Items.Add(title);
            menu.Items.Add(new ToolStripSeparator());
            int count = 0;
            foreach (VirtualPhone v in Dm.Snapshot())
            {
                if (v.External || v.Avd == null) continue;
                VirtualPhone x = v;
                bool on = v.State == DevState.On || v.State == DevState.Starting;
                ToolStripMenuItem it = new ToolStripMenuItem(L.F(on ? "menuStop" : "menuStart", v.Name), null, delegate
                {
                    if (x.State == DevState.Off) Dm.StartAsync(x); else Dm.StopAsync(x);
                });
                it.Enabled = Dm.Checked && (v.State == DevState.Off || v.State == DevState.On || v.State == DevState.Starting);
                menu.Items.Add(it);
                count++;
            }
            if (count > 0) menu.Items.Add(new ToolStripSeparator());
            menu.Items.Add(new ToolStripMenuItem(L.T("menuOpen"), null, delegate { OpenWindow(); }));
            menu.Items.Add(new ToolStripMenuItem(L.T("menuQuit"), null, delegate { ExitApp(); }));
        }

        public void OpenWindow()
        {
            if (exiting) return;
            Program.CloseSplash();
            if (window != null && !window.IsDisposed)
            {
                if (window.WindowState == FormWindowState.Minimized) window.WindowState = FormWindowState.Normal;
                window.Activate();
                return;
            }
            window = new MainForm(this, 0);
            window.FormClosed += delegate { window = null; };
            window.Show();
            window.Activate();
            if (Program.Ready != null) { Action<Form> ready = Program.Ready; Program.Ready = null; ready(window); }
            ThreadPool.QueueUserWorkItem(delegate { Dm.Refresh(); });
        }

        public void SetLanguage(string lang)
        {
            Cfg.Language = lang;
            L.Lang = lang;
            Cfg.Save();
            if (window != null) window.Rebuild();
            UpdateTray();
        }

        public void SetTheme(string mode)
        {
            Cfg.Theme = mode;
            Theme.Apply(mode);
            Cfg.Save();
            if (window != null) window.Rebuild();
        }

        public void SetStartup(bool on)
        {
            Cfg.StartWithWindows = on;
            Cfg.Save();
            Startup.Set(on);
        }

        public void SetFlag(string name, bool on)
        {
            if (name == "startLast") Cfg.StartLast = on;
            else if (name == "stopOnQuit") Cfg.StopOnQuit = on;
            else if (name == "showWindow") Cfg.ShowWindow = on;
            else if (name == "findOthers") Cfg.FindOthers = on;
            else if (name == "allowPairing") Cfg.AllowPairing = on;
            else if (name == "softwareGraphics") Cfg.SoftwareGraphics = on;
            Cfg.Save();
            Log.Info("Setting " + name + " = " + on);
            if (name == "findOthers") ThreadPool.QueueUserWorkItem(delegate { Dm.Refresh(); });
        }

        public void AllowFirewall()
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                try { Firewall.Allow(Cfg.Port); }
                catch (Exception ex) { Log.Warn("Firewall: " + ex.Message); }
                FirewallReady = Firewall.Ready(Cfg.Port);
                Notify();
            });
        }

        public string SetPort(int port)
        {
            if (port == Cfg.Port) return null;
            if (!Settings.ValidPort(port)) return L.T("portInvalid");
            if (!Bridge.PortFree(port)) return L.F("hintPortBusy", port);
            Cfg.Port = port;
            Cfg.Save();
            Br.Restart();
            ThreadPool.QueueUserWorkItem(delegate { FirewallReady = Firewall.Ready(port); Notify(); });
            return null;
        }

        public void FinishSetup()
        {
            Cfg.SetupKnown = true;
            Cfg.SetupDone = true;
            Cfg.Save();
            if (window != null) window.Rebuild();
        }

        public void LoadLicense(Action<string> done)
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                string text = null;
                try { Sdk.Resolve(new List<string> { "platform-tools" }, out text); }
                catch (Exception ex) { Log.Warn("License: " + ex.Message); }
                Post(delegate { done(text); });
            });
        }

        public void LoadSize(int api, bool playStore, Action<long> done)
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                long size = 0;
                try
                {
                    string text;
                    size = Sdk.Total(Sdk.Resolve(Sdk.Missing(api, playStore), out text));
                }
                catch (Exception ex) { Log.Warn("Download size: " + ex.Message); }
                Post(delegate { done(size); });
            });
        }

        public void CreatePhone(SetupJob job)
        {
            if (Job != null || StorageProgress >= 0) return;
            Job = job;
            job.Changed = Notify;
            VirtualPhone row = new VirtualPhone();
            row.Id = "new:" + Guid.NewGuid().ToString("N");
            row.Name = job.Name;
            row.Api = job.Api;
            row.PlayStore = job.PlayStore;
            job.Row = row;
            Dm.AddPending(row);
            RunJob(job);
        }

        public void RetryJob()
        {
            SetupJob job = Job;
            if (job == null || job.Phase != JobPhase.Failed) return;
            job.SetPhase(JobPhase.Prepare);
            RunJob(job);
        }

        public void CancelJob()
        {
            SetupJob job = Job;
            if (job == null) return;
            bool failed = job.Phase == JobPhase.Failed;
            job.Cancel();
            Job = null;
            Dm.RemovePending(job.Row);
            if (failed) ThreadPool.QueueUserWorkItem(delegate { lock (setupGate) if (Job == null) Sdk.Forget(); });
        }

        private readonly object setupGate = new object();

        private void RunJob(SetupJob job)
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                lock (setupGate)
                {
                    try
                    {
                        job.Check();
                        List<string> missing = Sdk.Missing(job.Api, job.PlayStore);
                        if (missing.Count > 0)
                        {
                            string text;
                            List<RemotePackage> pk = Sdk.Resolve(missing, out text);
                            job.Check();
                            if (!Sdk.LicenseAccepted) Sdk.AcceptLicense(text);
                            long need = Sdk.SpaceNeeded(Sdk.Total(pk)), free = Sdk.FreeSpace();
                            if (free < need) throw new SetupException("errSpace", "Needs " + need + " bytes, " + free + " free", Format.Size(need), Format.Size(free));
                            Sdk.Install(pk, job);
                        }
                        job.Check();
                        job.SetPhase(JobPhase.Create);
                        string id = DeviceManager.Create(job.Name, job.Api, job.PlayStore, job.RamMb, job.Cores, job.StorageGb);
                        Dm.RemovePending(job.Row);
                        Job = null;
                        Dm.Refresh();
                        VirtualPhone created = Dm.Find(id);
                        if (created != null && !exiting) Dm.StartAsync(created);
                    }
                    catch (Exception ex)
                    {
                        if (job.Cancelled)
                        {
                            Log.Info("Setup cancelled");
                            if (!exiting) Sdk.Forget();
                        }
                        else
                        {
                            Log.Error("Setup: " + ex);
                            job.Row.Error = SetupJob.Explain(ex);
                            job.Fail(ex);
                        }
                    }
                }
                Notify();
            });
        }

        public string StorageError(string target)
        {
            string full = Path.GetFullPath(target);
            if ((full + "\\").StartsWith(Sdk.Root + "\\", StringComparison.OrdinalIgnoreCase) || (full + "\\").StartsWith(Sdk.AvdHome + "\\", StringComparison.OrdinalIgnoreCase)) return L.T("wInside");
            if (Directory.Exists(Path.Combine(full, "avd")) || Directory.Exists(Path.Combine(full, "sdk"))) return L.T("wTaken");
            try
            {
                Directory.CreateDirectory(full);
                string probe = Path.Combine(full, ".write");
                File.WriteAllText(probe, "");
                File.Delete(probe);
            }
            catch (Exception ex) { Log.Warn("Storage folder: " + ex.Message); return L.T("storageDenied"); }
            if (!SameDrive(full))
            {
                long need = FolderSize(Sdk.Root) + FolderSize(Sdk.AvdHome) + (1L << 30), free = long.MaxValue;
                try { free = new DriveInfo(Path.GetPathRoot(full)).AvailableFreeSpace; } catch { }
                if (free < need) return L.F("errSpace", Format.Size(need), Format.Size(free));
            }
            return null;
        }

        private static bool SameDrive(string target) { return string.Equals(Path.GetPathRoot(target), Path.GetPathRoot(Path.GetFullPath(Sdk.Home)), StringComparison.OrdinalIgnoreCase); }

        public static long FolderSize(string dir)
        {
            long n = 0;
            if (Directory.Exists(dir)) foreach (string f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories)) try { n += new FileInfo(f).Length; } catch { }
            return n;
        }

        public void MoveStorage(string target, Action<string> done)
        {
            if (Job != null || StorageProgress >= 0) return;
            StorageProgress = 0;
            Notify();
            Thread t = new Thread(delegate()
            {
                string error = null;
                try
                {
                    Dm.Pause(true);
                    Storage.Move(Sdk.Home, Path.GetFullPath(target), SameDrive(Path.GetFullPath(target)), delegate(double f) { StorageProgress = f; Notify(); }, delegate { return exiting; },
                        delegate
                        {
                            Cfg.StorageFolder = Path.GetFullPath(target);
                            Sdk.Storage = Cfg.StorageFolder;
                            Cfg.Save();
                            Install.FixPaths(Sdk.AvdHome);
                        });
                }
                catch (Exception ex)
                {
                    Log.Error("Move phones: " + ex);
                    error = L.T("storageFailed");
                }
                StorageProgress = -1;
                Dm.Pause(false);
                Dm.Refresh();
                Notify();
                Post(delegate { done(error); });
            });
            t.IsBackground = true;
            t.Start();
        }

        private void OnUserPreference(object sender, UserPreferenceChangedEventArgs e)
        {
            Post(delegate
            {
                if (Cfg.Theme != "system") return;
                bool was = Theme.P.Dark;
                Theme.Apply("system");
                if (was != Theme.P.Dark && window != null) window.Rebuild();
            });
        }

        public void StopEverything()
        {
            Br.End();
            Dm.Shutdown(true);
        }

        public void ExitApp()
        {
            if (exiting) return;
            exiting = true;
            if (Job != null) Job.Cancel();
            if (window != null && !window.IsDisposed) window.Close();
            if (tray != null)
            {
                tray.Text = "Twinphone\n" + L.T("quitting");
            }
            SystemEvents.UserPreferenceChanged -= OnUserPreference;
            Thread t = new Thread(delegate()
            {
                try
                {
                    Br.End();
                    Dm.Shutdown(Cfg.StopOnQuit);
                }
                catch (Exception ex) { Log.Error("Quit: " + ex.Message); }
                Log.Info("Stopped");
                Post(delegate
                {
                    if (tray != null)
                    {
                        tray.Visible = false;
                        tray.Dispose();
                    }
                    ExitThread();
                });
            });
            t.IsBackground = true;
            t.Start();
        }
    }

    internal sealed class MenuRenderer : ToolStripProfessionalRenderer
    {
        public MenuRenderer() : base(new MenuColors()) { RoundedEdges = false; }

        protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e)
        {
            Palette p = Theme.P;
            e.TextColor = e.Item.Enabled ? p.Text : p.Muted;
            base.OnRenderItemText(e);
        }
    }

    internal sealed class MenuColors : ProfessionalColorTable
    {
        private static Palette P { get { return Theme.P; } }
        public override Color MenuItemSelected { get { return P.HoverFill; } }
        public override Color MenuItemBorder { get { return P.HoverFill; } }
        public override Color MenuBorder { get { return P.Border; } }
        public override Color ToolStripDropDownBackground { get { return P.Surface; } }
        public override Color ImageMarginGradientBegin { get { return P.Surface; } }
        public override Color ImageMarginGradientMiddle { get { return P.Surface; } }
        public override Color ImageMarginGradientEnd { get { return P.Surface; } }
        public override Color SeparatorDark { get { return P.Border; } }
        public override Color SeparatorLight { get { return P.Surface; } }
    }
}
'@,
@'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Windows.Forms;

namespace Twinphone
{
    internal sealed class TextField : Painted
    {
        private readonly TextBox box;
        public event EventHandler Changed;

        public TextField(float sc, string value, int width) : base(sc)
        {
            Cursor = Cursors.IBeam;
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Size = new Size(width, D(40));
            box = new TextBox();
            box.BorderStyle = BorderStyle.None;
            box.Font = Fonts.Body(14f * sc);
            box.Text = value;
            box.MaxLength = 40;
            box.BackColor = Theme.P.Surface2;
            box.ForeColor = Theme.P.Text;
            box.Bounds = new Rectangle(D(14), (Height - box.PreferredHeight) / 2, Width - D(28), box.PreferredHeight);
            box.TextChanged += delegate { EventHandler h = Changed; if (h != null) h(this, EventArgs.Empty); };
            box.GotFocus += delegate { Invalidate(); };
            box.LostFocus += delegate { Invalidate(); };
            Controls.Add(box);
        }

        public string Value { get { return box.Text; } }

        public void DigitsOnly(int max)
        {
            box.MaxLength = max;
            box.KeyPress += delegate(object s, KeyPressEventArgs e) { if (!char.IsDigit(e.KeyChar) && !char.IsControl(e.KeyChar)) e.Handled = true; };
        }

        public void OnEnter(Action action)
        {
            box.KeyDown += delegate(object s, KeyEventArgs e) { if (e.KeyCode == Keys.Enter) { e.SuppressKeyPress = true; action(); } };
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            box.Focus();
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            bool on = box.Focused;
            RectangleF r = new RectangleF(Sc, Sc, Width - 2 * Sc - 1, Height - 2 * Sc - 1);
            using (GraphicsPath path = Icons.Rounded(r, 10 * Sc))
            using (SolidBrush br = new SolidBrush(p.Surface2))
            using (Pen pen = new Pen(on ? p.Orange : p.Border, on ? 1.6f * Sc : Math.Max(1f, Sc)))
            {
                g.FillPath(br, path);
                g.DrawPath(pen, path);
            }
        }
    }

    internal sealed class MoreButton : Painted
    {
        public MoreButton(float sc) : base(sc)
        {
            Size = new Size(D(34), D(34));
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            RectangleF r = new RectangleF(0, 0, Width - 1, Height - 1);
            if (Hover)
                using (GraphicsPath path = Icons.Rounded(r, 9 * Sc))
                using (SolidBrush br = new SolidBrush(p.HoverFill))
                    g.FillPath(br, path);
            float d = 3.6f * Sc, cy = Height / 2f - d / 2f, cx = Width / 2f;
            using (SolidBrush br = new SolidBrush(Hover ? p.Text : p.Muted))
                for (int i = -1; i <= 1; i++) g.FillEllipse(br, cx + i * 6.5f * Sc - d / 2f, cy, d, d);
        }
    }

    internal sealed class Glyph : Painted
    {
        private Mark mark;

        public Glyph(float sc, int size, Mark mark) : base(sc)
        {
            this.mark = mark;
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Cursor = Cursors.Default;
            Size = new Size(D(size), D(size));
        }

        public Mark Mark
        {
            get { return mark; }
            set { if (mark != value) { mark = value; Invalidate(); } }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            Color circle = mark == Mark.Live ? p.Orange : mark == Mark.Ready ? p.OrangeSoft : p.HoverFill;
            Color fg = mark == Mark.Live ? p.OnOrange : mark == Mark.Ready ? p.Orange : p.Faint;
            using (SolidBrush br = new SolidBrush(circle)) g.FillEllipse(br, 0, 0, Width - 1, Height - 1);
            float h = Height * 0.5f, w = h * 0.56f;
            Icons.DrawPhone(g, new RectangleF((Width - w) / 2f, (Height - h) / 2f, w, h), fg, circle, Math.Max(1.4f, Height * 0.055f));
        }
    }

    internal sealed class ProgressLine : Painted
    {
        private double value;

        public ProgressLine(float sc, int width) : base(sc)
        {
            SetStyle(ControlStyles.Selectable, false);
            TabStop = false;
            Cursor = Cursors.Default;
            Size = new Size(width, D(6));
        }

        public double Value
        {
            get { return value; }
            set { this.value = Math.Max(0, Math.Min(1, value)); Invalidate(); }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = Prepare(e);
            Palette p = Theme.P;
            RectangleF r = new RectangleF(0, 0, Width - 1, Height - 1);
            using (GraphicsPath path = Icons.Rounded(r, r.Height / 2f))
            using (SolidBrush br = new SolidBrush(p.Track))
                g.FillPath(br, path);
            if (value > 0)
            {
                RectangleF f = new RectangleF(0, 0, Math.Max(r.Height, (float)(r.Width * value)), r.Height);
                using (GraphicsPath path = Icons.Rounded(f, r.Height / 2f))
                using (SolidBrush br = new SolidBrush(p.Orange))
                    g.FillPath(br, path);
            }
        }
    }
}
'@
)

try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    if (-not $quiet) { try { $splash = Show-Splash } catch { $splash = $null } }
    $joined = [string]::Join("`n", [string[]]$sources)
    $sha = [Security.Cryptography.SHA256]::Create()
    $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($joined))).Replace('-', '').Substring(0, 24)
    $cacheDir = if ($env:TWINPHONE_HOME) { Join-Path $env:TWINPHONE_HOME 'cache' } else { Join-Path $env:LOCALAPPDATA 'Twinphone\cache' }
    $cacheFile = Join-Path $cacheDir ($hash + '.bin')
    $assembly = $null
    if (Test-Path $cacheFile) {
        try { $assembly = [Reflection.Assembly]::Load([IO.File]::ReadAllBytes($cacheFile)) } catch { $assembly = $null }
    }
    if ($null -eq $assembly) {
        $provider = New-Object Microsoft.CSharp.CSharpCodeProvider
        $cp = New-Object System.CodeDom.Compiler.CompilerParameters
        $out = Join-Path ([IO.Path]::GetTempPath()) ('Twinphone-' + [Guid]::NewGuid().ToString('N') + '.dll')
        $cp.GenerateInMemory = $false
        $cp.GenerateExecutable = $false
        $cp.OutputAssembly = $out
        $cp.CompilerOptions = '/optimize+'
        foreach ($r in 'System.dll','System.Core.dll','System.Drawing.dll','System.Windows.Forms.dll','System.Xml.dll','System.Management.dll','System.IO.Compression.dll','System.IO.Compression.FileSystem.dll') {
            [void]$cp.ReferencedAssemblies.Add($r)
        }
        if ($splash) { [System.Windows.Forms.Application]::DoEvents() }
        $result = $provider.CompileAssemblyFromSource($cp, [string[]]$sources)
        if ($result.Errors.HasErrors) {
            $msg = ($result.Errors | Where-Object { -not $_.IsWarning } | Select-Object -First 5 | ForEach-Object { $_.ToString() }) -join "`n"
            throw "Twinphone could not start:`n$msg"
        }
        $bytes = [IO.File]::ReadAllBytes($out)
        Remove-Item $out -ErrorAction SilentlyContinue
        Remove-Item ([IO.Path]::ChangeExtension($out, '.pdb')) -ErrorAction SilentlyContinue
        try {
            New-Item -ItemType Directory -Force $cacheDir | Out-Null
            Get-ChildItem $cacheDir -Filter *.bin -ErrorAction SilentlyContinue | Remove-Item -ErrorAction SilentlyContinue
            [IO.File]::WriteAllBytes($cacheFile, $bytes)
        } catch { }
        $assembly = [Reflection.Assembly]::Load($bytes)
    }
    if ($splash) { [System.Windows.Forms.Application]::DoEvents() }
    $program = $assembly.GetType('Twinphone.Program')
    $method = $program.GetMethod('RunFromScript', [Type[]]@([string], [string[]], [object]))
    $splashObj = $null
    if ($splash) { $splashObj = $splash.psobject.BaseObject }
    $code = $method.Invoke($null, [object[]]@($scriptPath, [string[]]$args, $splashObj))
    exit $code
}
catch {
    $err = $_.Exception
    while ($err.InnerException) { $err = $err.InnerException }
    if ($splash) { try { $splash.Close() } catch { } }
    try {
        $logDir = Join-Path (Split-Path -Parent (Split-Path -Parent $scriptPath)) 'logs'
        New-Item -ItemType Directory -Force $logDir | Out-Null
        Add-Content -Path (Join-Path $logDir ('Twinphone-' + (Get-Date -Format 'yyyy-MM-dd') + '.log')) -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff') + ' ERROR launcher: ' + $err.ToString())
    } catch { }
    if (-not $quiet) { [System.Windows.Forms.MessageBox]::Show($err.Message, 'Twinphone', 'OK', 'Error') | Out-Null }
    else { Write-Host $err.ToString() }
    exit 1
}
