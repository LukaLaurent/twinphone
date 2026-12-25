$ErrorActionPreference = 'Stop'
$scriptPath = $MyInvocation.MyCommand.Path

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

        public void Begin()
        {
            running = true;
            try
            {
                listener = new TcpListener(IPAddress.Any, cfg.Port);
                listener.Start();
                NoInherit.Apply(listener.Server);
                Thread t = new Thread(AcceptLoop);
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
                udp.Client.Bind(new IPEndPoint(IPAddress.Any, cfg.Port + 1));
                NoInherit.Apply(udp.Client);
                Thread t = new Thread(DiscoveryLoop);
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

        private void DiscoveryLoop()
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
                    if (!running) return;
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

        private void AcceptLoop()
        {
            while (running)
            {
                try
                {
                    TcpClient c = listener.AcceptTcpClient();
                    NoInherit.Apply(c.Client);
                    Thread t = new Thread(delegate() { Handle(c); });
                    t.IsBackground = true;
                    t.Start();
                }
                catch (Exception ex)
                {
                    if (!running) return;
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
                if (p.Task != null && p.Avd == null) continue;
                string state = p.State == DevState.On ? "on" : p.State == DevState.Starting ? "starting" : p.State == DevState.Stopping ? "stopping" : "off";
                if (p.Task != null) state = "busy";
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
                if (code.Length == 0 || code != PairCode)
                {
                    Log.Warn("Wrong pairing code from " + remote);
                    Thread.Sleep(1200);
                    Send(s, new JObj().Put("t", "denied").Put("reason", "code"));
                    c.Close();
                    return;
                }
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
        protected bool Hover;

        protected Painted(float sc)
        {
            Sc = sc;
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
        public string Task;
        public string Error;
        public Process Proc;
        public bool InUse;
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
        public const int ServerPort = 5137;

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

        public void Refresh()
        {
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
                foreach (VirtualPhone p in list) if (p.Task != null && !next.Contains(p)) next.Add(p);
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

        public void SetTask(VirtualPhone p, string task)
        {
            p.Task = task;
            Raise();
        }

        public void AddPending(VirtualPhone p)
        {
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
                if (p.External || p.State == DevState.On) return;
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
                string args = "-avd " + p.Avd + " -port " + port + " -no-boot-anim -gpu host -no-metrics" + (cfg.ShowWindow ? "" : " -no-window");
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
        public static void Render(string dir)
        {
            Directory.CreateDirectory(dir);
            try { Application.EnableVisualStyles(); } catch { }
            TrayApp app = new TrayApp(false, true);
            app.Dm.Refresh();
            string[] themes = { "light", "dark" };
            string[] langs = { "en", "fr" };
            string[] tabs = { "home", "settings", "about", "create" };
            foreach (string theme in themes)
            {
                Theme.Apply(theme);
                foreach (string lang in langs)
                {
                    L.Lang = lang;
                    for (int t = 0; t < tabs.Length; t++) Shot(app, t, Path.Combine(dir, theme + "-" + lang + "-" + tabs[t] + ".png"));
                }
            }
            foreach (string theme in themes)
                foreach (string lang in langs)
                    {
                        Theme.Apply(theme);
                        L.Lang = lang;
                        Settings c = new Settings();
                        c.Theme = theme;
                        c.Language = lang;
                        using (WelcomeForm f = new WelcomeForm(c, null))
                        {
                            f.Location = new Point(-30000, -30000);
                            f.Show();
                            Application.DoEvents();
                            using (Bitmap b = new Bitmap(f.Width, f.Height))
                            {
                                f.DrawToBitmap(b, new Rectangle(0, 0, f.Width, f.Height));
                                b.Save(Path.Combine(dir, theme + "-" + lang + "-welcome.png"), ImageFormat.Png);
                            }
                        }
                        foreach (string key in new[] { "uninstallAsk", "wDrive" })
                            using (Form f = Dialogs.Build(null, L.T(key == "wDrive" ? "installTitle" : "uninstallTitle"), L.F(key, "D:\\"), key == "wDrive" ? "OK" : L.T("uninstall"), key == "wDrive" ? null : L.T("cancel"), key != "wDrive"))
                            {
                                f.StartPosition = FormStartPosition.Manual;
                                f.Location = new Point(-30000, -30000);
                                f.Show();
                                Application.DoEvents();
                                using (Bitmap b = new Bitmap(f.Width, f.Height))
                                {
                                    f.DrawToBitmap(b, new Rectangle(0, 0, f.Width, f.Height));
                                    b.Save(Path.Combine(dir, theme + "-" + lang + "-" + key + ".png"), ImageFormat.Png);
                                }
                            }
                    }
            int[] sizes = { 16, 20, 24, 32, 48, 64, 128 };
            Mark[] marks = { Mark.Off, Mark.Ready, Mark.Live };
            using (Bitmap sheet = new Bitmap(360, 3 * 140))
            using (Graphics g = Graphics.FromImage(sheet))
            {
                g.Clear(Color.FromArgb(200, 200, 200));
                for (int m = 0; m < marks.Length; m++)
                {
                    int x = 4;
                    foreach (int s in sizes)
                    {
                        using (Bitmap b = Icons.App(s, marks[m])) g.DrawImage(b, x, m * 140 + 4, s, s);
                        x += s + 4;
                    }
                }
                sheet.Save(Path.Combine(dir, "icons.png"), ImageFormat.Png);
            }
            foreach (int s in new[] { 48, 72, 96, 144, 192, 512 })
                using (Bitmap b = Icons.App(s, Mark.Ready)) b.Save(Path.Combine(dir, "app-" + s + ".png"), ImageFormat.Png);
        }

        private static void Shot(TrayApp app, int tab, string path)
        {
            using (MainForm f = new MainForm(app, tab))
            {
                f.Location = new Point(-30000, -30000);
                f.Show();
                Application.DoEvents();
                using (Bitmap b = new Bitmap(f.Width, f.Height))
                {
                    f.DrawToBitmap(b, new Rectangle(0, 0, f.Width, f.Height));
                    b.Save(path, ImageFormat.Png);
                }
                f.Close();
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
            check("settings copied", File.Exists(Path.Combine(data, "settings.ini")));
            check("registered", Install.InstalledFolder == target);
            check("shortcuts", File.Exists(Install.DesktopPath) && File.Exists(Install.StartMenuPath));
            check("folder with phones refused", MakePhones() && Install.Problem(target) != null);
            Install.Uninstall();
            check("unregistered", Install.InstalledFolder == null && !File.Exists(Install.DesktopPath) && !File.Exists(Install.StartMenuPath));
            Console.WriteLine(bad == 0 ? "All good" : bad + " failed");
            return bad;
        }

        private static bool MakePhones()
        {
            Directory.CreateDirectory(Path.Combine(Sdk.AvdHome, "Test_2.avd"));
            return true;
        }

        public static int SelfTest(string name)
        {
            if (name == "install") return InstallTest();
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

        public static bool HasPhones { get { return Directory.Exists(Sdk.Root) || (Directory.Exists(Sdk.AvdHome) && Directory.GetFileSystemEntries(Sdk.AvdHome).Length > 0); } }

        private static bool InSetupFolder { get { return Program.AppRoot.StartsWith(LocalDir + "\\", StringComparison.OrdinalIgnoreCase); } }

        public static bool NeedsWelcome(Settings cfg)
        {
            return !IsInstalledCopy && !File.Exists(FlagPath) && (InSetupFolder || !(cfg.Welcomed || HasPhones));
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
            foreach (string name in new[] { "settings.ini", "phones.ini", "pc.id" })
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
            if (HasPhones) StopPrograms(Program.DataDir);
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
                    k.SetValue("EstimatedSize", 1024, RegistryValueKind.DWord);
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
            StringBuilder list = new StringBuilder();
            foreach (string t in targets) list.Append(list.Length > 0 ? "," : "").Append("'").Append(t.Replace("'", "''")).Append("'");
            string cmd = "$p = " + Process.GetCurrentProcess().Id + "; try { Wait-Process -Id $p -Timeout 60 -ErrorAction SilentlyContinue } catch { }; Start-Sleep -Milliseconds 800; " +
                         "foreach ($f in @(" + list + ")) { Get-Process | Where-Object { $_.Path -and $_.Path.StartsWith($f + '\\', [StringComparison]::OrdinalIgnoreCase) } | Stop-Process -Force -ErrorAction SilentlyContinue; for ($i = 0; $i -lt 20 -and (Test-Path -LiteralPath $f); $i++) { Remove-Item -LiteralPath $f -Recurse -Force -ErrorAction SilentlyContinue; Start-Sleep -Milliseconds 500 } }";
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
            sc = m == null ? 1f : m.Dpi / 96f;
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
            { "wTitle", new[] { "Welcome to Twinphone", "Bienvenue dans Twinphone" } },
            { "wSub", new[] { "Your Android phone, running on this PC.", "Votre téléphone Android, sur ce PC." } },
            { "wInstall", new[] { "Install on this PC", "Installer sur ce PC" } },
            { "wInstallText", new[] { "Recommended. Adds Twinphone to the Start menu and to Apps.", "Recommandé. Ajoute Twinphone au menu Démarrer et aux Applications." } },
            { "wInstallMove", new[] { "Your virtual phones move there with it.", "Vos téléphones virtuels y sont déplacés aussi." } },
            { "wHere", new[] { "Run from this folder", "Lancer depuis ce dossier" } },
            { "wHereText", new[] { "Nothing is copied. You can install later in Settings.", "Rien n'est copié. Vous pourrez installer plus tard dans les paramètres." } },
            { "wDesktop", new[] { "Shortcut on the desktop", "Raccourci sur le bureau" } },
            { "wStartMenu", new[] { "Shortcut in the Start menu", "Raccourci dans le menu Démarrer" } },
            { "wContinue", new[] { "Install and start", "Installer et démarrer" } },
            { "wStart", new[] { "Start Twinphone", "Démarrer Twinphone" } },
            { "wBusy", new[] { "Installing...", "Installation..." } },
            { "wError", new[] { "Twinphone could not be installed: {0}", "Twinphone n'a pas pu être installé : {0}" } },
            { "wDrive", new[] { "Your virtual phones are on {0}. Choose a folder on the same drive so they can move with Twinphone.", "Vos téléphones virtuels sont sur {0}. Choisissez un dossier sur le même disque pour les déplacer avec Twinphone." } },
            { "wTaken", new[] { "This folder already has virtual phones from another Twinphone. Choose another folder.", "Ce dossier contient déjà les téléphones virtuels d'un autre Twinphone. Choisissez un autre dossier." } },
            { "wInside", new[] { "Choose a folder outside the data folder of Twinphone.", "Choisissez un dossier hors du dossier de données de Twinphone." } },
            { "pickInstall", new[] { "Where should Twinphone be installed?", "Où installer Twinphone ?" } },
            { "change", new[] { "Change", "Changer" } },
            { "installTitle", new[] { "Install on this PC", "Installer sur ce PC" } },
            { "installHint", new[] { "Runs from this folder for now", "Lancé depuis ce dossier pour l'instant" } },
            { "uninstallTitle", new[] { "Uninstall Twinphone", "Désinstaller Twinphone" } },
            { "uninstallHint", new[] { "Also deletes your virtual phones", "Supprime aussi vos téléphones virtuels" } },
            { "uninstall", new[] { "Uninstall", "Désinstaller" } },
            { "uninstallAsk", new[] { "Remove Twinphone from this PC? Your virtual phones, with their apps and data, are deleted too.", "Retirer Twinphone de ce PC ? Vos téléphones virtuels, avec leurs applis et données, sont aussi supprimés." } },
            { "uninstallDone", new[] { "Twinphone was removed.", "Twinphone a été retiré." } },
            { "stSetup", new[] { "Let's set up Twinphone", "Installons Twinphone" } },
            { "hintSetup", new[] { "Install the Android emulator below to create your virtual phone.", "Installez l'émulateur Android ci-dessous pour créer votre téléphone virtuel." } },
            { "stEmpty", new[] { "Create your virtual phone", "Créez votre téléphone virtuel" } },
            { "hintEmpty", new[] { "Choose New below and pick an Android version.", "Choisissez Nouveau ci-dessous et une version d'Android." } },
            { "stReady", new[] { "Waiting for your phone", "En attente de votre téléphone" } },
            { "hintReady", new[] { "Open Twinphone on your phone and choose {0}.", "Ouvrez Twinphone sur votre téléphone et choisissez {0}." } },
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
            { "stateInUse", new[] { "On your phone", "Sur votre téléphone" } },
            { "stateDownload", new[] { "Downloading {0} %", "Téléchargement {0} %" } },
            { "stateInstall", new[] { "Installing", "Installation" } },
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
            { "withPlayHint", new[] { "Install apps from the Play Store.", "Installez des applis depuis le Play Store." } },
            { "power", new[] { "Power", "Puissance" } },
            { "light", new[] { "Light", "Léger" } },
            { "balanced", new[] { "Balanced", "Équilibré" } },
            { "strong", new[] { "Strong", "Puissant" } },
            { "storage", new[] { "Storage", "Stockage" } },
            { "download", new[] { "Downloads about {0} the first time.", "Télécharge environ {0} la première fois." } },
            { "noDownload", new[] { "Ready to create, nothing to download.", "Prêt, rien à télécharger." } },
            { "create", new[] { "Create", "Créer" } },
            { "setupTitle", new[] { "Android emulator", "Émulateur Android" } },
            { "setupHint", new[] { "About 450 MB from Google. Installing it means you accept the Android SDK License.", "Environ 450 Mo depuis Google. L'installer signifie accepter la licence du SDK Android." } },
            { "install", new[] { "Install", "Installer" } },
            { "readLicense", new[] { "Read the license", "Lire la licence" } },
            { "errNoTools", new[] { "The Android emulator is not installed.", "L'émulateur Android n'est pas installé." } },
            { "errNoImage", new[] { "The Android system for this phone is missing.", "Le système Android de ce téléphone est manquant." } },
            { "errEmulator", new[] { "The emulator stopped while starting. See the logs.", "L'émulateur s'est arrêté au démarrage. Voir les logs." } },
            { "errTimeout", new[] { "The virtual phone took too long to start.", "Le téléphone virtuel a mis trop de temps à démarrer." } },
            { "errOffline", new[] { "This phone is not running.", "Ce téléphone n'est pas allumé." } },
            { "errDownload", new[] { "Download failed: {0}", "Échec du téléchargement : {0}" } },
            { "language", new[] { "Language", "Langue" } },
            { "theme", new[] { "Theme", "Thème" } },
            { "themeLight", new[] { "Light", "Clair" } },
            { "themeSystem", new[] { "System", "Système" } },
            { "themeDark", new[] { "Dark", "Sombre" } },
            { "startup", new[] { "Start with Windows", "Démarrer avec Windows" } },
            { "startLast", new[] { "Start the last used phone", "Démarrer le dernier téléphone utilisé" } },
            { "stopOnQuit", new[] { "Turn phones off when quitting", "Éteindre les téléphones en quittant" } },
            { "showWindow", new[] { "Show Android on this PC too", "Afficher Android aussi sur ce PC" } },
            { "findOthers", new[] { "Find MuMu Player and other emulators", "Trouver MuMu Player et autres émulateurs" } },
            { "logs", new[] { "Open logs folder", "Ouvrir le dossier des logs" } },
            { "forget", new[] { "Forget paired phones ({0})", "Oublier les téléphones ({0})" } },
            { "firewall", new[] { "Allow phones in the firewall", "Autoriser dans le pare-feu" } },
            { "firewallOk", new[] { "Firewall ready", "Pare-feu prêt" } },
            { "versionLabel", new[] { "Version {0}", "Version {0}" } },
            { "about", new[] { "Your Android phone, running on this PC. Open it from your phone like a second phone.", "Votre téléphone Android, sur ce PC. Ouvrez-le depuis votre téléphone comme un second téléphone." } },
            { "createdBy", new[] { "Created by NovaFox", "Créé par NovaFox" } },
            { "menuOpen", new[] { "Open Twinphone", "Ouvrir Twinphone" } },
            { "menuQuit", new[] { "Quit", "Quitter" } },
            { "menuStart", new[] { "Start {0}", "Démarrer {0}" } },
            { "menuStop", new[] { "Stop {0}", "Arrêter {0}" } },
            { "balloonPaired", new[] { "{0} is now paired.", "{0} est maintenant appairé." } },
            { "stateChecking", new[] { "Checking", "Vérification" } },
            { "quitting", new[] { "Turning off the virtual phones", "Extinction des téléphones virtuels" } },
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
    internal sealed class MainForm : Form
    {
        private const int W = 600, H = 660, HeaderH = 64, PageCreate = 3;
        private readonly TrayApp app;
        private float sc;
        private int tab;
        private Pane header, content;
        private Bitmap logo;
        private Label statusTitle, statusHint, setupError;
        private Glyph glyph;
        private ProgressLine setupBar;
        private string signature = "";
        private readonly Dictionary<string, Label> rowDetails = new Dictionary<string, Label>();
        private Label createHint;
        private TextField createName;
        private Segmented createVersion, createPower, createStorage;
        private Toggle createPlay;
        private PillButton createButton;

        public MainForm(TrayApp app, int tab)
        {
            this.app = app;
            this.tab = tab;
            MonitorInfo m = Monitors.AtCursor();
            sc = m == null ? 1f : m.Dpi / 96f;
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
                sc = (m.WParam.ToInt32() & 0xFFFF) / 96f;
                RECT r = (RECT)Marshal.PtrToStructure(m.LParam, typeof(RECT));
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
                if (tab == PageCreate) SelectTab(0); else Close();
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

        private void Build()
        {
            if (IsDisposed) return;
            SuspendLayout();
            Control[] old = new Control[Controls.Count];
            Controls.CopyTo(old, 0);
            Controls.Clear();
            foreach (Control c in old) c.Dispose();
            statusTitle = statusHint = setupError = createHint = null;
            glyph = null;
            setupBar = null;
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
                TabPill t = new TabPill(sc, names[i], i == tab || (i == 0 && tab == PageCreate));
                t.Location = new Point(x, (header.Height - t.Height) / 2);
                t.Click += delegate { SelectTab(index); };
                header.Controls.Add(t);
                x = t.Right + D(2);
            }
            CloseButton close = new CloseButton(sc);
            close.Location = new Point(header.Width - D(15) - close.Width, (header.Height - close.Height) / 2);
            close.Click += delegate { Close(); };
            header.Controls.Add(close);

            content = new Pane();
            content.Bounds = new Rectangle(0, header.Bottom, ClientSize.Width, ClientSize.Height - header.Bottom);
            content.BackColor = p.Bg;
            content.MouseDown += Drag;

            if (tab == 0) BuildHome();
            else if (tab == 1) BuildSettings();
            else if (tab == 2) BuildAbout();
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

        private string Signature()
        {
            StringBuilder sb = new StringBuilder();
            sb.Append(Sdk.ToolsReady).Append(app.Dm.Checked).Append(app.SetupBusy).Append(app.SetupError).Append(app.FirewallReady).Append(app.Br.PairCode).Append(L.Lang);
            foreach (VirtualPhone v in app.Dm.Snapshot())
                sb.Append('|').Append(v.Id).Append(v.Name).Append(v.State).Append(v.InUse).Append(v.Task == null).Append(v.Error);
            foreach (Session s in app.Br.Sessions()) sb.Append('#').Append(s.Sid);
            return sb.ToString();
        }

        private void BuildHome()
        {
            Palette p = Theme.P;
            signature = Signature();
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
            pair.Bounds = new Rectangle(pad, status.Bottom + D(14), cw, D(app.FirewallReady ? 96 : 108));
            Label pl = Ui.Text(L.T("pairCode"), Fonts.Body(13f * sc), p.Muted, p.Surface);
            pl.Location = new Point(D(20), D(14));
            pair.Controls.Add(pl);
            string code = app.Br.PairCode;
            Label pc = Ui.Text(code.Substring(0, 3) + " " + code.Substring(3), Fonts.Head(24f * sc), p.Text, p.Surface);
            pc.Location = new Point(D(18), D(32));
            pair.Controls.Add(pc);
            List<string> ips = Bridge.Addresses();
            Label ip = Ui.Text(ips.Count > 0 ? L.F("thisPc", string.Join(", ", ips.ToArray())) : L.T("noNetwork"), Fonts.Body(13f * sc), p.Muted, p.Surface);
            ip.Location = new Point(D(20), D(68));
            pair.Controls.Add(ip);
            PillButton newCode = new PillButton(sc, L.T("newCode"), false, delegate { app.Br.NewCode(); }, 34);
            newCode.Location = new Point(pair.Width - D(20) - newCode.Width, D(16));
            pair.Controls.Add(newCode);
            if (!app.FirewallReady)
            {
                PillButton fw = new PillButton(sc, L.T("firewall"), true, delegate { app.AllowFirewall(); }, 34);
                fw.Location = new Point(pair.Width - D(20) - fw.Width, newCode.Bottom + D(8));
                pair.Controls.Add(fw);
            }
            ip.MaximumSize = new Size(pair.Width - D(40) - newCode.Width - D(160), 0);
            content.Controls.Add(pair);

            int top = pair.Bottom + D(20);
            if (!Sdk.ToolsReady) { BuildSetup(top); return; }

            Label head = Ui.Text(L.T("phones"), Fonts.Head(16f * sc), p.Text, p.Bg);
            PillButton add = new PillButton(sc, L.T("new"), true, delegate { SelectTab(PageCreate); }, 34);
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
                Label e = Ui.Centered(L.T("empty"), Fonts.Body(14f * sc), p.Muted, p.Surface, list.Width - D(8), 0);
                e.Left = D(4);
                e.Top = (list.Height - e.Height) / 2;
                list.Controls.Add(e);
                return;
            }
            Pane host = new Pane();
            host.BackColor = p.Surface;
            host.Bounds = new Rectangle(D(5), D(5), list.Width - D(10), list.Height - D(10));
            host.AutoScroll = true;
            list.Controls.Add(host);
            int rowH = D(68), y = 0;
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
            if (v.Task == null && !v.External)
            {
                MoreButton more = new MoreButton(sc);
                more.Location = new Point(right - more.Width, (h - more.Height) / 2);
                more.Click += delegate { ShowRowMenu(v, more); };
                row.Controls.Add(more);
                right = more.Left - D(6);
                bool on = v.State == DevState.On || v.State == DevState.Starting;
                PillButton act = new PillButton(sc, on ? L.T("stop") : L.T("start"), !on, delegate
                {
                    if (v.State == DevState.Off) app.Dm.StartAsync(v);
                    else if (v.State == DevState.On || v.State == DevState.Starting) app.Dm.StopAsync(v);
                }, 34);
                act.Enabled = app.Dm.Checked && (v.State == DevState.Off || v.State == DevState.On);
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
            int block = name.Height + D(2) + detail.Height;
            name.Location = new Point(tx, (h - block) / 2);
            detail.Location = new Point(tx, name.Bottom + D(2));
            row.Controls.Add(name);
            row.Controls.Add(detail);
            rowDetails[v.Id] = detail;
        }

        private string DetailText(VirtualPhone v)
        {
            if (v.Task != null) return v.Detail() + ", " + v.Task;
            if (v.InUse) return v.Detail() + ", " + L.T("stateInUse");
            if (v.External) return v.Detail();
            string st = v.State == DevState.On ? L.T("stateOn") : v.State == DevState.Starting ? L.T("stateStarting") : v.State == DevState.Stopping ? L.T("stateStopping") : L.T("stateOff");
            if (v.State == DevState.Off && v.Error != null) return v.Error;
            if (v.State == DevState.Off && !app.Dm.Checked) st = L.T("stateChecking");
            return v.Detail() + ", " + st;
        }

        private void ShowRowMenu(VirtualPhone v, Control anchor)
        {
            ContextMenuStrip m = new ContextMenuStrip();
            m.ShowImageMargin = false;
            m.Renderer = new MenuRenderer();
            m.BackColor = Theme.P.Surface;
            m.Font = Fonts.Body(14f * sc);
            m.Padding = new Padding(2, 4, 2, 4);
            m.Items.Add(new ToolStripMenuItem(L.T("openFolder"), null, delegate
            {
                try { Process.Start("explorer.exe", "\"" + Path.Combine(Sdk.AvdHome, v.Avd + ".avd") + "\""); } catch { }
            }));
            ToolStripMenuItem del = new ToolStripMenuItem(L.T("delete"), null, delegate
            {
                if (MessageBox.Show(this, L.F("confirmDelete", v.Name), "Twinphone", MessageBoxButtons.OKCancel, MessageBoxIcon.Warning) == DialogResult.OK)
                    app.Dm.Delete(v);
            });
            del.Enabled = v.State == DevState.Off;
            m.Items.Add(del);
            m.Closed += delegate { BeginInvoke((Action)delegate { m.Dispose(); }); };
            m.Show(anchor, new Point(anchor.Width - m.PreferredSize.Width, anchor.Height));
        }

        private void BuildSetup(int top)
        {
            Palette p = Theme.P;
            int pad = D(24), cw = content.Width - 2 * pad;
            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, top, cw, D(190));
            Label t = Ui.Text(L.T("setupTitle"), Fonts.Head(17f * sc), p.Text, p.Surface);
            t.Location = new Point(D(22), D(20));
            card.Controls.Add(t);
            Label h = Ui.Text(L.T("setupHint"), Fonts.Body(13.5f * sc), p.Muted, p.Surface);
            h.MaximumSize = new Size(cw - D(44), 0);
            h.Location = new Point(D(22), t.Bottom + D(6));
            card.Controls.Add(h);
            int y = h.Bottom + D(16);
            if (app.SetupBusy)
            {
                setupBar = new ProgressLine(sc, cw - D(44));
                setupBar.Location = new Point(D(22), y + D(14));
                setupBar.Value = app.SetupProgress;
                card.Controls.Add(setupBar);
            }
            else
            {
                PillButton install = new PillButton(sc, L.T("install"), true, delegate { app.InstallTools(); });
                install.Location = new Point(D(22), y);
                card.Controls.Add(install);
                PillButton lic = new PillButton(sc, L.T("readLicense"), false, delegate { app.ShowLicense(); });
                lic.Location = new Point(install.Right + D(10), y);
                card.Controls.Add(lic);
                y = install.Bottom;
                if (app.SetupError != null)
                {
                    setupError = Ui.Text(app.SetupError, Fonts.Body(13f * sc), p.Danger, p.Surface);
                    setupError.MaximumSize = new Size(cw - D(44), 0);
                    setupError.Location = new Point(D(22), y + D(10));
                    card.Controls.Add(setupError);
                    y = setupError.Bottom;
                }
            }
            card.Height = Math.Max(card.Height, y + D(24));
            content.Controls.Add(card);
        }

        private static readonly double[,] Sizes = { { 1.8, 1.8 }, { 1.7, 1.7 }, { 1.4, 1.5 } };

        private void BuildCreate()
        {
            Palette p = Theme.P;
            int pad = D(24), cw = content.Width - 2 * pad, row = D(62);
            Label title = Ui.Text(L.T("createTitle"), Fonts.Head(19f * sc), p.Text, p.Bg);
            title.Location = new Point(pad + D(2), pad - D(4));
            content.Controls.Add(title);

            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, title.Bottom + D(14), cw, row * 4 + D(74));
            int y = 0;
            int n = 1;
            foreach (VirtualPhone v in app.Dm.Snapshot()) if (v.Name.StartsWith("Twinphone")) n++;
            createName = new TextField(sc, n == 1 ? "Twinphone" : "Twinphone " + n, D(220));
            AddRow(card, y, row, L.T("name"), null, createName);
            y += row; card.Dividers.Add(y);
            string[] versions = new string[Sdk.Apis.Length];
            for (int i = 0; i < versions.Length; i++) versions[i] = Sdk.AndroidName(Sdk.Apis[i]);
            createVersion = new Segmented(sc, versions, 0);
            AddRow(card, y, row, L.T("version"), null, createVersion);
            y += row; card.Dividers.Add(y);
            createPlay = new Toggle(sc, true);
            AddRow(card, y, D(74), L.T("withPlay"), L.T("withPlayHint"), createPlay);
            y += D(74); card.Dividers.Add(y);
            createPower = new Segmented(sc, new[] { L.T("light"), L.T("balanced"), L.T("strong") }, 1);
            AddRow(card, y, row, L.T("power"), null, createPower);
            y += row; card.Dividers.Add(y);
            createStorage = new Segmented(sc, L.Lang == "fr" ? new[] { "8 Go", "16 Go", "32 Go" } : new[] { "8 GB", "16 GB", "32 GB" }, 1);
            AddRow(card, y, row, L.T("storage"), null, createStorage);
            content.Controls.Add(card);

            createButton = new PillButton(sc, L.T("create"), true, delegate { DoCreate(); });
            createButton.Location = new Point(pad + cw - createButton.Width, card.Bottom + D(18));
            PillButton cancel = new PillButton(sc, L.T("cancel"), false, delegate { SelectTab(0); });
            cancel.Location = new Point(createButton.Left - D(10) - cancel.Width, createButton.Top);
            content.Controls.Add(createButton);
            content.Controls.Add(cancel);
            createHint = Ui.Text("", Fonts.Body(13f * sc), p.Muted, p.Bg);
            createHint.MaximumSize = new Size(cancel.Left - pad - D(16), 0);
            createHint.Location = new Point(pad + D(2), createButton.Top + D(10));
            content.Controls.Add(createHint);
            EventHandler upd = delegate { UpdateCreateHint(); };
            createVersion.Changed += upd;
            createPlay.Changed += upd;
            createName.Changed += upd;
            UpdateCreateHint();
        }

        private void UpdateCreateHint()
        {
            if (createHint == null) return;
            int vi = createVersion.SelectedIndex;
            int api = Sdk.Apis[vi];
            bool ps = createPlay.Checked;
            if (Sdk.ImageReady(api, ps)) createHint.Text = L.T("noDownload");
            else
            {
                string size = Sizes[vi, ps ? 0 : 1].ToString("0.0", L.Lang == "fr" ? new System.Globalization.CultureInfo("fr-FR") : System.Globalization.CultureInfo.InvariantCulture) + (L.Lang == "fr" ? " Go" : " GB");
                createHint.Text = L.F("download", size);
            }
            createHint.Top = createButton.Top + (createButton.Height - createHint.PreferredHeight) / 2;
            createButton.Enabled = createName.Value.Trim().Length > 0;
        }

        private void DoCreate()
        {
            string name = createName.Value.Trim();
            if (name.Length == 0) return;
            int api = Sdk.Apis[createVersion.SelectedIndex];
            int cpus = Math.Max(2, Environment.ProcessorCount);
            int[] ram = { 2048, 3072, 4096 };
            int[] cores = { 2, Math.Min(4, cpus), Math.Min(6, cpus) };
            int[] storage = { 8, 16, 32 };
            int pi = createPower.SelectedIndex;
            app.CreatePhone(name, api, createPlay.Checked, ram[pi], cores[pi], storage[createStorage.SelectedIndex]);
            SelectTab(0);
        }

        private void BuildSettings()
        {
            int pad = D(24), cw = content.Width - 2 * pad, row = D(56);
            Card card = new Card(sc);
            card.Bounds = new Rectangle(pad, pad, cw, row * 8);
            for (int i = 1; i < 8; i++) card.Dividers.Add(row * i);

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

            string[] flags = { "startLast", "stopOnQuit", "showWindow", "findOthers" };
            bool[] values = { app.Cfg.StartLast, app.Cfg.StopOnQuit, app.Cfg.ShowWindow, app.Cfg.FindOthers };
            for (int i = 0; i < flags.Length; i++)
            {
                string f = flags[i];
                Toggle t = new Toggle(sc, values[i]);
                t.Changed += delegate { app.SetFlag(f, t.Checked); };
                AddRow(card, row * (3 + i), row, L.T(f), null, t);
            }
            if (Install.IsInstalledCopy)
                AddRow(card, row * 7, row, L.T("uninstallTitle"), L.T("uninstallHint"), new PillButton(sc, L.T("uninstall"), false, delegate { Uninstall(); }, 34));
            else
                AddRow(card, row * 7, row, L.T("installTitle"), L.T("installHint"), new PillButton(sc, L.T("install"), true, delegate { InstallNow(); }, 34));
            content.Controls.Add(card);

            int x = pad;
            PillButton logs = new PillButton(sc, L.T("logs"), false, delegate { OpenLogs(); });
            logs.Location = new Point(x, card.Bottom + D(16));
            content.Controls.Add(logs);
            int count = Phones.All().Count;
            PillButton forget = new PillButton(sc, L.F("forget", count), false, delegate { Phones.Forget(null); Rebuild(); });
            forget.Enabled = count > 0;
            forget.Location = new Point(logs.Right + D(10), logs.Top);
            content.Controls.Add(forget);
            PillButton fw = new PillButton(sc, app.FirewallReady ? L.T("firewallOk") : L.T("firewall"), !app.FirewallReady, delegate { app.AllowFirewall(); });
            fw.Enabled = !app.FirewallReady;
            fw.Location = new Point(forget.Right + D(10), logs.Top);
            if (fw.Right > pad + cw) fw.Location = new Point(pad, logs.Bottom + D(10));
            content.Controls.Add(fw);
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

        private void BuildAbout()
        {
            Palette p = Theme.P;
            int width = content.Width;
            ImageBox icon = new ImageBox(sc, Icons.App(D(88), Mark.Ready));
            icon.Location = new Point((width - icon.Width) / 2, D(48));
            content.Controls.Add(icon);
            Label name = Ui.Centered("Twinphone", Fonts.Head(24f * sc), p.Text, p.Bg, width, icon.Bottom + D(14));
            content.Controls.Add(name);
            Label version = Ui.Centered(L.F("versionLabel", Program.Version), Fonts.Body(13.5f * sc), p.Muted, p.Bg, width, name.Bottom + D(2));
            content.Controls.Add(version);
            int inner = width - D(120);
            Label about = Ui.Centered(L.T("about"), Fonts.Body(15f * sc), p.Text, p.Bg, inner, version.Bottom + D(18));
            about.Left = (width - inner) / 2;
            content.Controls.Add(about);
            Label by = Ui.Centered(L.T("createdBy"), Fonts.Body(13f * sc), p.Muted, p.Bg, width, 0);
            by.Top = content.Height - D(28) - by.Height;
            content.Controls.Add(by);
        }

        private static void OpenLogs()
        {
            try
            {
                Directory.CreateDirectory(Program.LogsDir);
                Process.Start("explorer.exe", "\"" + Program.LogsDir + "\"");
            }
            catch (Exception ex) { Log.Error("Could not open logs folder: " + ex.Message); }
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
            if (setupBar != null) setupBar.Value = app.SetupProgress;
            foreach (VirtualPhone v in app.Dm.Snapshot())
            {
                Label l;
                if (rowDetails.TryGetValue(v.Id, out l)) l.Text = DetailText(v);
            }
        }

        public void RefreshState()
        {
            if (IsDisposed) return;
            if (tab == 0 && Signature() != signature) { Build(); return; }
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
using System.IO;
using System.Reflection;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Twinphone")]
[assembly: AssemblyVersion("1.2.0.0")]

namespace Twinphone
{
    public static class Program
    {
        private static string Id { get { return Test ? "Local\\Twinphone-test" : "Local\\Twinphone-6c1f2e88"; } }
        public const string ServerVersion = "5.0.1";
        internal static string Script;
        internal static string Root;
        internal static string AppDir;
        internal static string AppRoot { get { return Path.GetDirectoryName(AppDir); } }
        internal static bool Test { get { return !string.IsNullOrEmpty(Environment.GetEnvironmentVariable("TWINPHONE_HOME")); } }
        internal static readonly bool Demo = Environment.GetEnvironmentVariable("TWINPHONE_DEMO") == "1";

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

        public static int RunFromScript(string scriptPath, string[] args)
        {
            Script = scriptPath;
            AppDir = Path.GetDirectoryName(scriptPath);
            string home = Environment.GetEnvironmentVariable("TWINPHONE_HOME");
            Root = string.IsNullOrEmpty(home) ? Path.GetDirectoryName(AppDir) : home;
            try { Native.SetProcessDpiAwarenessContext(new IntPtr(-4)); } catch { }

            List<string> a = new List<string>(args ?? new string[0]);
            if (a.Contains("--exit")) { Signal(Id + "-exit"); return 0; }
            int render = a.IndexOf("--render-ui");
            if (render >= 0 && render + 1 < a.Count) { DevTools.Render(a[render + 1]); return 0; }
            int assets = a.IndexOf("--write-assets");
            if (assets >= 0 && assets + 1 < a.Count) { Install.WriteAssets(a[assets + 1]); return 0; }
            int serve = a.IndexOf("--servetest");
            if (serve >= 0) Environment.Exit(DevTools.ServeTest(15));
            int test = a.IndexOf("--selftest");
            if (test >= 0) Environment.Exit(DevTools.SelfTest(test + 1 < a.Count ? a[test + 1] : null));
            bool autostart = a.Contains("--autostart");

            try { Application.EnableVisualStyles(); } catch { }
            try { Application.SetCompatibleTextRenderingDefault(false); } catch { }
            Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
            Application.ThreadException += delegate(object s, ThreadExceptionEventArgs e) { Log.Error("Unhandled: " + e.Exception); };
            AppDomain.CurrentDomain.UnhandledException += delegate(object s, UnhandledExceptionEventArgs e) { Log.Error("Fatal: " + e.ExceptionObject); };

            if (a.Contains("--uninstall"))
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

        public static void Set(bool on)
        {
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

        public static bool Ready()
        {
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo("netsh", "advfirewall firewall show rule name=" + Rule);
                psi.UseShellExecute = false;
                psi.CreateNoWindow = true;
                psi.RedirectStandardOutput = true;
                using (Process p = Process.Start(psi))
                {
                    p.StandardOutput.ReadToEnd();
                    p.WaitForExit(8000);
                    return p.ExitCode == 0;
                }
            }
            catch { return false; }
        }

        public static void Remove()
        {
            if (!Ready()) return;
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
                         "netsh advfirewall firewall add rule name=" + Rule + " dir=in action=allow protocol=UDP localport=" + (port + 1) + " profile=any " + remote;
            ProcessStartInfo psi = new ProcessStartInfo("cmd.exe", cmd);
            psi.UseShellExecute = true;
            psi.Verb = "runas";
            psi.WindowStyle = ProcessWindowStyle.Hidden;
            using (Process p = Process.Start(psi)) p.WaitForExit(30000);
            Log.Info("Firewall rule added for port " + port);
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
        public Color Orange, OrangeHover, OrangeSoft, OnOrange, Danger;
    }

    internal static class Theme
    {
        public static Palette P = Make(false);

        private static Color C(int rgb) { return Color.FromArgb(255, (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255); }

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
        private static string headFamily, bodyFamily, strongFamily;
        private static FontStyle headStyle, strongStyle;

        static Fonts()
        {
            HashSet<string> installed = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            using (InstalledFontCollection fc = new InstalledFontCollection())
                foreach (FontFamily f in fc.Families) installed.Add(f.Name);

            if (installed.Contains("Poppins SemiBold")) { headFamily = "Poppins SemiBold"; headStyle = FontStyle.Regular; }
            else if (installed.Contains("Poppins")) { headFamily = "Poppins"; headStyle = FontStyle.Bold; }
            else { headFamily = "Segoe UI Semibold"; headStyle = FontStyle.Regular; }

            if (installed.Contains("Inter")) bodyFamily = "Inter"; else bodyFamily = "Segoe UI";
            if (installed.Contains("Inter SemiBold")) { strongFamily = "Inter SemiBold"; strongStyle = FontStyle.Regular; }
            else if (installed.Contains("Inter")) { strongFamily = "Inter"; strongStyle = FontStyle.Bold; }
            else { strongFamily = "Segoe UI Semibold"; strongStyle = FontStyle.Regular; }
        }

        public static Font Head(float px) { return Get(headFamily, headStyle, px); }
        public static Font Body(float px) { return Get(bodyFamily, FontStyle.Regular, px); }
        public static Font Strong(float px) { return Get(strongFamily, strongStyle, px); }

        private static Font Get(string family, FontStyle style, float px)
        {
            px = (float)Math.Round(px, 1);
            string key = family + "|" + style + "|" + px;
            Font f;
            if (!cache.TryGetValue(key, out f))
            {
                f = new Font(family, px, style, GraphicsUnit.Pixel);
                cache[key] = f;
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

        public bool SetupBusy { get; private set; }
        public double SetupProgress { get; private set; }
        public string SetupError { get; private set; }
        public bool FirewallReady { get; private set; }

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
            ThreadPool.QueueUserWorkItem(delegate { FirewallReady = Firewall.Ready(); Notify(); });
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
            if (!Sdk.ToolsReady) return L.T("stSetup");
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
            if (!Sdk.ToolsReady) return L.T("hintSetup");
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
                it.Enabled = Dm.Checked && (v.State == DevState.Off || v.State == DevState.On || v.State == DevState.Starting) && v.Task == null;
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
                FirewallReady = Firewall.Ready();
                Notify();
            });
        }

        public void ShowLicense()
        {
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    string text;
                    Sdk.Resolve(new List<string> { "platform-tools" }, out text);
                    string file = Path.Combine(Path.GetTempPath(), "Android SDK License.txt");
                    File.WriteAllText(file, (text ?? "").Replace("\r\n", "\n").Replace("\n", "\r\n"), Encoding.UTF8);
                    Process.Start("notepad.exe", "\"" + file + "\"");
                }
                catch (Exception ex) { Log.Warn("License: " + ex.Message); }
            });
        }

        public void InstallTools()
        {
            if (SetupBusy) return;
            SetupBusy = true;
            SetupError = null;
            SetupProgress = 0;
            Notify();
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    string text;
                    List<RemotePackage> pk = Sdk.Resolve(new List<string> { "platform-tools", "emulator" }, out text);
                    Sdk.AcceptLicense(text);
                    Sdk.Install(pk, delegate(long d, long t) { SetupProgress = t > 0 ? (double)d / t : 0; Notify(); }, delegate { return exiting; });
                    Log.Info("Android tools installed");
                }
                catch (Exception ex)
                {
                    SetupError = L.F("errDownload", ex.Message);
                    Log.Error("Install tools: " + ex);
                }
                SetupBusy = false;
                Dm.Refresh();
                Notify();
            });
        }

        public void CreatePhone(string name, int api, bool playStore, int ramMb, int cores, int storageGb)
        {
            VirtualPhone pending = new VirtualPhone();
            pending.Id = "new:" + Guid.NewGuid().ToString("N");
            pending.Name = name;
            pending.Api = api;
            pending.PlayStore = playStore;
            pending.Task = L.T("stateInstall");
            Dm.AddPending(pending);
            ThreadPool.QueueUserWorkItem(delegate
            {
                try
                {
                    if (!Sdk.ImageReady(api, playStore))
                    {
                        string text;
                        List<RemotePackage> pk = Sdk.Resolve(new List<string> { Sdk.ImagePath(api, playStore) }, out text);
                        if (!Sdk.LicenseAccepted) Sdk.AcceptLicense(text);
                        int last = -1;
                        Sdk.Install(pk, delegate(long d, long t)
                        {
                            int pct = t > 0 ? (int)(d * 100 / t) : 0;
                            if (pct == last) return;
                            last = pct;
                            Dm.SetTask(pending, pct >= 100 ? L.T("stateInstall") : L.F("stateDownload", pct));
                        }, delegate { return exiting; });
                    }
                    string id = DeviceManager.Create(name, api, playStore, ramMb, cores, storageGb);
                    Dm.RemovePending(pending);
                    Dm.Refresh();
                    VirtualPhone created = Dm.Find(id);
                    if (created != null) Dm.StartAsync(created);
                }
                catch (Exception ex)
                {
                    Log.Error("Create phone: " + ex);
                    Dm.RemovePending(pending);
                    Post(delegate { MessageBox.Show(L.F("errDownload", ex.Message), "Twinphone", MessageBoxButtons.OK, MessageBoxIcon.Warning); });
                }
            });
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
    $provider = New-Object Microsoft.CSharp.CSharpCodeProvider
    $cp = New-Object System.CodeDom.Compiler.CompilerParameters
    $cp.GenerateInMemory = $true
    $cp.GenerateExecutable = $false
    $cp.CompilerOptions = '/optimize+'
    foreach ($r in 'System.dll','System.Core.dll','System.Drawing.dll','System.Windows.Forms.dll','System.Xml.dll','System.Management.dll','System.IO.Compression.dll','System.IO.Compression.FileSystem.dll') {
        [void]$cp.ReferencedAssemblies.Add($r)
    }
    $result = $provider.CompileAssemblyFromSource($cp, [string[]]$sources)
    if ($result.Errors.HasErrors) {
        $msg = ($result.Errors | Where-Object { -not $_.IsWarning } | Select-Object -First 5 | ForEach-Object { $_.ToString() }) -join "`n"
        throw "Twinphone could not start:`n$msg"
    }
    $program = $result.CompiledAssembly.GetType('Twinphone.Program')
    $code = $program.GetMethod('RunFromScript').Invoke($null, @($scriptPath, [string[]]$args))
    exit $code
}
catch {
    $err = $_.Exception
    while ($err.InnerException) { $err = $err.InnerException }
    try {
        $logDir = Join-Path (Split-Path -Parent (Split-Path -Parent $scriptPath)) 'logs'
        New-Item -ItemType Directory -Force $logDir | Out-Null
        Add-Content -Path (Join-Path $logDir 'Twinphone.log') -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff') + ' ERROR launcher: ' + $err.ToString())
    } catch { }
    [System.Windows.Forms.MessageBox]::Show($err.Message, 'Twinphone', 'OK', 'Error') | Out-Null
    exit 1
}
