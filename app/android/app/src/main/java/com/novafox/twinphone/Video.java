package com.novafox.twinphone;

import android.media.MediaCodec;
import android.media.MediaFormat;
import android.view.Surface;

import java.io.BufferedInputStream;
import java.io.DataInputStream;
import java.io.IOException;
import java.net.Socket;
import java.nio.ByteBuffer;
import java.util.ArrayDeque;
import java.util.Iterator;
import java.util.concurrent.locks.ReentrantReadWriteLock;

final class Video {
    interface Host {
        void onVideoSize(int w, int h);

        void onFirstFrame();

        void onVideoEnd(String why);

        void onNeedKeyframe();
    }

    private static final int SESSION = 0, CONFIG = 1, FRAME = 2;
    private static final int MAX_QUEUED = 20;

    private static final class Packet {
        int type, w, h;
        boolean key;
        long pts;
        byte[] data;
    }

    private final Socket socket;
    private final Host host;
    private final ReentrantReadWriteLock codecLock = new ReentrantReadWriteLock();
    private final ArrayDeque<Packet> queue = new ArrayDeque<>();
    private volatile Surface surface;
    private volatile boolean running = true;
    private volatile MediaCodec codec;
    private volatile boolean first;
    private String mime = "video/avc";
    private byte[] config;
    private int width, height;
    private boolean waitKey = true, askedKey, skipping;
    private int frames;
    private Thread reader, feeder, drainer;

    Video(Socket socket, Host host, Surface surface) {
        this.socket = socket;
        this.host = host;
        this.surface = surface;
    }

    void start() {
        reader = new Thread(this::readLoop, "video-net");
        feeder = new Thread(this::feedLoop, "video-in");
        drainer = new Thread(this::drainLoop, "video-out");
        reader.setPriority(Thread.MAX_PRIORITY);
        reader.start();
        feeder.start();
        drainer.start();
    }

    void stop() {
        running = false;
        try {
            socket.close();
        } catch (Exception ignored) {
        }
        synchronized (queue) {
            queue.notifyAll();
        }
        releaseCodec();
    }

    private void readLoop() {
        String why = "closed";
        try {
            socket.setReceiveBufferSize(1 << 21);
            DataInputStream in = new DataInputStream(new BufferedInputStream(socket.getInputStream(), 1 << 18));
            int id = in.readInt();
            if (id == 0 || id == 1) throw new IOException("video disabled " + id);
            if (id == 0x68323635) mime = "video/hevc";
            else if (id == 0x00617631) mime = "video/av01";
            byte[] head = new byte[12];
            while (running) {
                in.readFully(head);
                Packet p = new Packet();
                if ((head[0] & 0x80) != 0) {
                    p.type = SESSION;
                    p.w = int32(head, 4);
                    p.h = int32(head, 8);
                } else {
                    p.type = (head[0] & 0x40) != 0 ? CONFIG : FRAME;
                    p.key = (head[0] & 0x20) != 0;
                    p.pts = int64(head, 0) & 0x1FFFFFFFFFFFFFFFL;
                    int size = int32(head, 8);
                    if (size < 0 || size > (64 << 20)) throw new IOException("bad packet " + size);
                    p.data = new byte[size];
                    in.readFully(p.data);
                }
                offer(p);
            }
        } catch (Exception e) {
            if (running) {
                why = "lost";
                App.log("Video ended: " + e);
            }
        }
        running = false;
        synchronized (queue) {
            queue.notifyAll();
        }
        releaseCodec();
        host.onVideoEnd(why);
    }

    private void offer(Packet p) {
        boolean ask = false;
        synchronized (queue) {
            if (p.type == FRAME) {
                if (skipping && !p.key) return;
                if (p.key) skipping = false;
                if (frames >= MAX_QUEUED) {
                    Iterator<Packet> it = queue.iterator();
                    while (it.hasNext()) if (it.next().type == FRAME) it.remove();
                    frames = 0;
                    if (!p.key) {
                        skipping = true;
                        ask = true;
                        p = null;
                    }
                }
                if (p != null) frames++;
            }
            if (p != null) {
                queue.addLast(p);
                queue.notifyAll();
            }
        }
        if (ask) {
            App.log("Video behind, skipping to the next full frame");
            host.onNeedKeyframe();
        }
    }

    private Packet take() throws InterruptedException {
        synchronized (queue) {
            while (running && queue.isEmpty()) queue.wait(200);
            if (!running) return null;
            Packet p = queue.pollFirst();
            if (p != null && p.type == FRAME) frames--;
            return p;
        }
    }

    private void feedLoop() {
        try {
            while (running) {
                Packet p = take();
                if (p == null) break;
                if (p.type == SESSION) {
                    releaseCodec();
                    width = p.w;
                    height = p.h;
                    config = null;
                    waitKey = true;
                    askedKey = false;
                    host.onVideoSize(p.w, p.h);
                } else if (p.type == CONFIG) {
                    config = p.data;
                    MediaCodec c = codec;
                    if (c != null) feed(c, p.data, 0, MediaCodec.BUFFER_FLAG_CODEC_CONFIG);
                } else {
                    MediaCodec c = codec;
                    if (c == null) {
                        c = makeCodec();
                        waitKey = true;
                    }
                    if (c == null) continue;
                    if (waitKey && !p.key) {
                        if (!askedKey) {
                            askedKey = true;
                            host.onNeedKeyframe();
                        }
                        continue;
                    }
                    if (feed(c, p.data, p.pts, 0)) {
                        waitKey = false;
                        askedKey = false;
                    } else waitKey = true;
                }
            }
        } catch (InterruptedException ignored) {
        }
    }

    private boolean feed(MediaCodec c, byte[] data, long pts, int flags) {
        long until = System.nanoTime() + 250_000_000L;
        while (running && System.nanoTime() < until) {
            codecLock.readLock().lock();
            try {
                if (codec != c) return false;
                int i = c.dequeueInputBuffer(10_000);
                if (i < 0) continue;
                ByteBuffer b = c.getInputBuffer(i);
                if (b == null) return false;
                b.clear();
                if (b.capacity() < data.length) {
                    c.queueInputBuffer(i, 0, 0, pts, 0);
                    return false;
                }
                b.put(data);
                c.queueInputBuffer(i, 0, data.length, pts, flags);
                return true;
            } catch (Exception e) {
                return false;
            } finally {
                codecLock.readLock().unlock();
            }
        }
        return false;
    }

    private void drainLoop() {
        MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
        while (running) {
            MediaCodec c = codec;
            if (c == null) {
                sleep(5);
                continue;
            }
            boolean shown = false;
            codecLock.readLock().lock();
            try {
                if (codec == c) {
                    int i = c.dequeueOutputBuffer(info, 10_000);
                    if (i >= 0) {
                        c.releaseOutputBuffer(i, true);
                        shown = true;
                    }
                }
            } catch (Exception e) {
                shown = false;
            } finally {
                codecLock.readLock().unlock();
            }
            if (shown && !first) {
                first = true;
                host.onFirstFrame();
            }
        }
    }

    void setSurface(Surface s) {
        codecLock.writeLock().lock();
        try {
            surface = s;
            MediaCodec c = codec;
            if (c == null) return;
            boolean ok = false;
            if (s != null) {
                try {
                    c.setOutputSurface(s);
                    ok = true;
                } catch (Exception ignored) {
                }
            }
            if (!ok) closeCodec();
        } finally {
            codecLock.writeLock().unlock();
        }
    }

    private MediaCodec makeCodec() {
        Surface s = surface;
        if (s == null || width <= 0 || height <= 0 || !running) return null;
        codecLock.writeLock().lock();
        try {
            MediaFormat f = MediaFormat.createVideoFormat(mime, width, height);
            f.setInteger(MediaFormat.KEY_LOW_LATENCY, 1);
            f.setInteger(MediaFormat.KEY_PRIORITY, 0);
            f.setInteger(MediaFormat.KEY_MAX_WIDTH, Math.max(width, height));
            f.setInteger(MediaFormat.KEY_MAX_HEIGHT, Math.max(width, height));
            MediaCodec c = MediaCodec.createDecoderByType(mime);
            try {
                c.configure(f, s, null, 0);
            } catch (Exception e) {
                f.setInteger(MediaFormat.KEY_LOW_LATENCY, 0);
                c.configure(f, s, null, 0);
            }
            c.start();
            codec = c;
            App.log("Decoder " + c.getName() + " " + width + "x" + height);
        } catch (Exception e) {
            App.log("Decoder failed: " + e);
            codec = null;
        } finally {
            codecLock.writeLock().unlock();
        }
        MediaCodec c = codec;
        if (c != null && config != null) feed(c, config, 0, MediaCodec.BUFFER_FLAG_CODEC_CONFIG);
        return c;
    }

    private void releaseCodec() {
        codecLock.writeLock().lock();
        try {
            closeCodec();
        } finally {
            codecLock.writeLock().unlock();
        }
    }

    private void closeCodec() {
        MediaCodec c = codec;
        codec = null;
        if (c == null) return;
        try {
            c.stop();
        } catch (Exception ignored) {
        }
        try {
            c.release();
        } catch (Exception ignored) {
        }
    }

    void resetFirst() {
        first = false;
    }

    private static void sleep(int ms) {
        try {
            Thread.sleep(ms);
        } catch (InterruptedException ignored) {
        }
    }

    private static int int32(byte[] b, int o) {
        return ((b[o] & 0xff) << 24) | ((b[o + 1] & 0xff) << 16) | ((b[o + 2] & 0xff) << 8) | (b[o + 3] & 0xff);
    }

    private static long int64(byte[] b, int o) {
        return ((long) int32(b, o) << 32) | (int32(b, o + 4) & 0xffffffffL);
    }
}
