package com.novafox.twinphone;

import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.net.InterfaceAddress;
import java.net.NetworkInterface;
import java.net.Socket;
import java.net.SocketTimeoutException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

final class Link {
    interface Listener {
        void onMessage(JSONObject m);

        void onClosed(String reason);
    }

    static final int DEFAULT_PORT = 27190;
    private final Socket socket;
    private final InputStream in;
    private final OutputStream out;
    private volatile boolean closed;
    private Thread reader, pinger;
    private final ExecutorService writer = Executors.newSingleThreadExecutor();

    private Link(Socket socket) throws IOException {
        this.socket = socket;
        in = socket.getInputStream();
        out = socket.getOutputStream();
    }

    static Link connect(String host, int port) throws IOException {
        Socket s = new Socket();
        s.setTcpNoDelay(true);
        s.connect(new InetSocketAddress(host, port), 5000);
        s.setSoTimeout(15000);
        return new Link(s);
    }

    static Link reach(JSONObject pc, Prefs prefs) throws IOException {
        String host = pc.optString("host");
        int port = pc.optInt("port", DEFAULT_PORT);
        try {
            return connect(host, port);
        } catch (IOException e) {
            for (JSONObject o : discover(DEFAULT_PORT, 2000)) {
                int now = o.optInt("port", port);
                if (!o.optString("id").equals(pc.optString("id")) || !o.optString("host").equals(host) || now == port) continue;
                Link l = connect(host, now);
                try {
                    pc.put("port", now);
                } catch (Exception ignored) {
                }
                prefs.savePc(pc);
                App.log("PC port is now " + now);
                return l;
            }
            throw e;
        }
    }

    static Socket stream(String host, int port, String sid, String kind) throws IOException {
        Socket s = new Socket();
        s.setTcpNoDelay(true);
        s.setReceiveBufferSize(1 << 20);
        s.connect(new InetSocketAddress(host, port), 5000);
        s.getOutputStream().write(("TWIN1 STREAM " + sid + " " + kind + "\n").getBytes(StandardCharsets.UTF_8));
        s.getOutputStream().flush();
        return s;
    }

    synchronized void send(JSONObject m) throws IOException {
        out.write((m.toString() + "\n").getBytes(StandardCharsets.UTF_8));
        out.flush();
    }

    void sendQuiet(JSONObject m) {
        try {
            writer.execute(() -> {
                try {
                    send(m);
                } catch (Exception ignored) {
                }
            });
        } catch (Exception ignored) {
        }
    }

    void closeLater() {
        try {
            writer.execute(this::close);
        } catch (Exception e) {
            close();
        }
    }

    JSONObject read() throws Exception {
        String line = readLine(in);
        if (line == null) throw new IOException("closed");
        return new JSONObject(line);
    }

    static String readLine(InputStream in) throws IOException {
        ByteArrayOutputStream b = new ByteArrayOutputStream();
        while (true) {
            int c = in.read();
            if (c < 0) return b.size() == 0 ? null : b.toString("UTF-8");
            if (c == '\n') return b.toString("UTF-8");
            b.write(c);
            if (b.size() > 1 << 20) throw new IOException("line too long");
        }
    }

    void start(Listener l) {
        try {
            socket.setSoTimeout(45000);
        } catch (Exception ignored) {
        }
        reader = new Thread(() -> {
            String reason = "closed";
            try {
                while (!closed) {
                    JSONObject m = read();
                    l.onMessage(m);
                }
            } catch (SocketTimeoutException e) {
                reason = "timeout";
            } catch (Exception e) {
                reason = closed ? "closed" : "lost";
            }
            close();
            l.onClosed(reason);
        }, "link-reader");
        reader.start();
        pinger = new Thread(() -> {
            try {
                while (!closed) {
                    Thread.sleep(5000);
                    send(new JSONObject().put("t", "ping"));
                }
            } catch (Exception ignored) {
            }
        }, "link-ping");
        pinger.start();
    }

    void close() {
        if (closed) return;
        closed = true;
        writer.shutdown();
        try {
            socket.close();
        } catch (Exception ignored) {
        }
        if (pinger != null) pinger.interrupt();
    }

    boolean isClosed() {
        return closed;
    }

    static List<JSONObject> discover(int port, int waitMs) {
        List<JSONObject> found = new ArrayList<>();
        Set<String> seen = new HashSet<>();
        try (DatagramSocket ds = new DatagramSocket()) {
            ds.setBroadcast(true);
            ds.setSoTimeout(250);
            byte[] ask = "TWINPHONE?".getBytes(StandardCharsets.UTF_8);
            List<InetAddress> targets = new ArrayList<>();
            targets.add(InetAddress.getByName("255.255.255.255"));
            for (NetworkInterface ni : Collections.list(NetworkInterface.getNetworkInterfaces())) {
                if (!ni.isUp() || ni.isLoopback()) continue;
                for (InterfaceAddress a : ni.getInterfaceAddresses())
                    if (a.getAddress() instanceof Inet4Address && a.getBroadcast() != null) targets.add(a.getBroadcast());
            }
            long end = System.currentTimeMillis() + waitMs;
            long nextSend = 0;
            byte[] buf = new byte[2048];
            while (System.currentTimeMillis() < end) {
                if (System.currentTimeMillis() >= nextSend) {
                    for (InetAddress t : targets) {
                        try {
                            ds.send(new DatagramPacket(ask, ask.length, t, port + 1));
                        } catch (Exception ignored) {
                        }
                    }
                    nextSend = System.currentTimeMillis() + 700;
                }
                try {
                    DatagramPacket p = new DatagramPacket(buf, buf.length);
                    ds.receive(p);
                    String s = new String(p.getData(), 0, p.getLength(), StandardCharsets.UTF_8);
                    if (!s.startsWith("TWINPHONE!")) continue;
                    JSONObject o = new JSONObject(s.substring(10));
                    String host = p.getAddress().getHostAddress();
                    if (!seen.add(o.optString("id"))) continue;
                    o.put("host", host);
                    found.add(o);
                } catch (SocketTimeoutException ignored) {
                }
            }
        } catch (Exception e) {
            App.log("Discovery " + e);
        }
        return found;
    }
}
