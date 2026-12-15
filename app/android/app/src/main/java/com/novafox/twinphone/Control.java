package com.novafox.twinphone;

import java.io.BufferedInputStream;
import java.io.ByteArrayOutputStream;
import java.io.DataInputStream;
import java.io.DataOutputStream;
import java.io.OutputStream;
import java.net.Socket;
import java.nio.charset.StandardCharsets;
import java.util.concurrent.LinkedBlockingQueue;

final class Control {
    interface Host {
        void onRemoteClipboard(String text);
    }

    static final int DOWN = 0, UP = 1, MOVE = 2;
    private static final byte[] STOP = new byte[0];
    private final Socket socket;
    private final Host host;
    private final LinkedBlockingQueue<byte[]> queue = new LinkedBlockingQueue<>();
    private volatile boolean running = true;
    private long clipSeq = 1;

    Control(Socket socket, Host host) {
        this.socket = socket;
        this.host = host;
        new Thread(this::readLoop, "control-in").start();
        new Thread(this::writeLoop, "control-out").start();
    }

    void stop() {
        running = false;
        queue.offer(STOP);
        try {
            socket.close();
        } catch (Exception ignored) {
        }
    }

    private void writeLoop() {
        try {
            OutputStream out = socket.getOutputStream();
            while (running) {
                byte[] b = queue.take();
                if (b == STOP) break;
                out.write(b);
                if (queue.isEmpty()) out.flush();
            }
        } catch (Exception e) {
            if (running) App.log("Control ended: " + e);
        }
    }

    private void readLoop() {
        try {
            DataInputStream in = new DataInputStream(new BufferedInputStream(socket.getInputStream()));
            while (running) {
                int type = in.readUnsignedByte();
                if (type == 0) {
                    int len = in.readInt();
                    byte[] b = new byte[len];
                    in.readFully(b);
                    host.onRemoteClipboard(new String(b, StandardCharsets.UTF_8));
                } else if (type == 1) {
                    in.readLong();
                } else if (type == 2) {
                    in.readUnsignedShort();
                    int len = in.readUnsignedShort();
                    in.readFully(new byte[len]);
                } else return;
            }
        } catch (Exception ignored) {
        }
    }

    private interface Writer {
        void write(DataOutputStream d) throws Exception;
    }

    private void post(Writer w) {
        if (!running) return;
        try {
            ByteArrayOutputStream b = new ByteArrayOutputStream(40);
            DataOutputStream d = new DataOutputStream(b);
            w.write(d);
            d.flush();
            queue.offer(b.toByteArray());
        } catch (Exception ignored) {
        }
    }

    void touch(int action, long pointer, int x, int y, int w, int h, float pressure) {
        post(d -> {
            d.writeByte(2);
            d.writeByte(action);
            d.writeLong(pointer);
            d.writeInt(x);
            d.writeInt(y);
            d.writeShort(w);
            d.writeShort(h);
            d.writeShort(pressure >= 1f ? 0xffff : (int) (pressure * 65536f));
            d.writeInt(0);
            d.writeInt(0);
        });
    }

    void scroll(int x, int y, int w, int h, float hs, float vs) {
        post(d -> {
            d.writeByte(3);
            d.writeInt(x);
            d.writeInt(y);
            d.writeShort(w);
            d.writeShort(h);
            d.writeShort(fixed(hs / 16f));
            d.writeShort(fixed(vs / 16f));
            d.writeInt(0);
        });
    }

    private static int fixed(float v) {
        v = Math.max(-1f, Math.min(1f, v));
        int i = (int) (v * 0x8000);
        return Math.max(-0x8000, Math.min(0x7fff, i));
    }

    void key(int action, int keycode, int repeat, int meta) {
        post(d -> {
            d.writeByte(0);
            d.writeByte(action);
            d.writeInt(keycode);
            d.writeInt(repeat);
            d.writeInt(meta);
        });
    }

    void press(int keycode) {
        key(DOWN, keycode, 0, 0);
        key(UP, keycode, 0, 0);
    }

    void text(String s) {
        byte[] b = s.getBytes(StandardCharsets.UTF_8);
        post(d -> {
            d.writeByte(1);
            d.writeInt(b.length);
            d.write(b);
        });
    }

    void type(String s) {
        boolean plain = true;
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (c < 32 || c > 126) plain = false;
        }
        if (plain) text(s);
        else setClipboard(s, true);
    }

    void simple(int type) {
        post(d -> d.writeByte(type));
    }

    void setClipboard(String text, boolean paste) {
        byte[] b = text.getBytes(StandardCharsets.UTF_8);
        long seq = clipSeq++;
        post(d -> {
            d.writeByte(9);
            d.writeLong(seq);
            d.writeByte(paste ? 1 : 0);
            d.writeInt(b.length);
            d.write(b);
        });
    }
}
