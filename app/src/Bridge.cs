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
