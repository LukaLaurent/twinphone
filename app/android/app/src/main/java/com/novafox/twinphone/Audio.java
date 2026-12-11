package com.novafox.twinphone;

import android.media.AudioAttributes;
import android.media.AudioFormat;
import android.media.AudioTrack;
import android.media.MediaCodec;
import android.media.MediaFormat;

import java.io.BufferedInputStream;
import java.io.DataInputStream;
import java.net.Socket;
import java.nio.ByteBuffer;

final class Audio extends Thread {
    private static final int RATE = 48000;
    private final Socket socket;
    private volatile boolean running = true;
    private volatile boolean muted;
    private MediaCodec codec;
    private AudioTrack track;
    private long written;

    Audio(Socket socket, boolean muted) {
        super("audio");
        this.socket = socket;
        this.muted = muted;
    }

    void setMuted(boolean m) {
        muted = m;
    }

    void finish() {
        running = false;
        try {
            socket.close();
        } catch (Exception ignored) {
        }
    }

    @Override
    public void run() {
        try {
            DataInputStream in = new DataInputStream(new BufferedInputStream(socket.getInputStream(), 1 << 16));
            int id = in.readInt();
            if (id != 0x00616163) {
                App.log("Audio not available (" + id + ")");
                return;
            }
            byte[] head = new byte[12];
            byte[] buf = new byte[1 << 16];
            MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
            while (running) {
                in.readFully(head);
                boolean isConfig = (head[0] & 0x40) != 0;
                int size = ((head[8] & 0xff) << 24) | ((head[9] & 0xff) << 16) | ((head[10] & 0xff) << 8) | (head[11] & 0xff);
                if (size > buf.length) buf = new byte[size];
                in.readFully(buf, 0, size);
                if (isConfig) {
                    open(buf, size);
                    continue;
                }
                if (codec == null) continue;
                int i = codec.dequeueInputBuffer(20000);
                if (i >= 0) {
                    ByteBuffer b = codec.getInputBuffer(i);
                    b.clear();
                    b.put(buf, 0, size);
                    codec.queueInputBuffer(i, 0, size, 0, 0);
                }
                int o;
                while ((o = codec.dequeueOutputBuffer(info, 0)) >= 0) {
                    ByteBuffer out = codec.getOutputBuffer(o);
                    if (out != null && info.size > 0 && !muted) play(out, info);
                    codec.releaseOutputBuffer(o, false);
                }
            }
        } catch (Exception e) {
            if (running) App.log("Audio ended: " + e);
        } finally {
            close();
        }
    }

    private void open(byte[] csd, int size) throws Exception {
        close();
        MediaFormat f = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, RATE, 2);
        byte[] c = new byte[size];
        System.arraycopy(csd, 0, c, 0, size);
        f.setByteBuffer("csd-0", ByteBuffer.wrap(c));
        codec = MediaCodec.createDecoderByType(MediaFormat.MIMETYPE_AUDIO_AAC);
        codec.configure(f, null, null, 0);
        codec.start();
        int min = AudioTrack.getMinBufferSize(RATE, AudioFormat.CHANNEL_OUT_STEREO, AudioFormat.ENCODING_PCM_16BIT);
        track = new AudioTrack.Builder()
                .setAudioAttributes(new AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
                .setAudioFormat(new AudioFormat.Builder().setSampleRate(RATE).setEncoding(AudioFormat.ENCODING_PCM_16BIT).setChannelMask(AudioFormat.CHANNEL_OUT_STEREO).build())
                .setBufferSizeInBytes(Math.max(min * 2, RATE))
                .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build();
        track.play();
        written = 0;
    }

    private void play(ByteBuffer out, MediaCodec.BufferInfo info) {
        long pending = written - (track.getPlaybackHeadPosition() & 0xffffffffL);
        if (pending > RATE / 4) return;
        out.position(info.offset);
        out.limit(info.offset + info.size);
        int n = track.write(out, info.size, AudioTrack.WRITE_NON_BLOCKING);
        if (n > 0) written += n / 4;
    }

    private void close() {
        if (codec != null) {
            try {
                codec.stop();
                codec.release();
            } catch (Exception ignored) {
            }
            codec = null;
        }
        if (track != null) {
            try {
                track.stop();
                track.release();
            } catch (Exception ignored) {
            }
            track = null;
        }
    }
}
