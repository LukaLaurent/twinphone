package com.novafox.twinphone;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.app.ActivityManager;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ActivityInfo;
import android.graphics.Color;
import android.graphics.Rect;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.provider.Settings;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.OrientationEventListener;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;
import android.view.inputmethod.InputMethodManager;
import android.webkit.JavascriptInterface;
import android.webkit.WebView;
import android.window.OnBackInvokedCallback;
import android.window.OnBackInvokedDispatcher;
import android.widget.FrameLayout;

import org.json.JSONObject;

import java.net.Socket;

public class StreamActivity extends Activity implements Video.Host, Control.Host, SurfaceHolder.Callback {
    private final Handler ui = new Handler(Looper.getMainLooper());
    private Prefs prefs;
    private JSONObject settings;
    private String pcId, deviceId, host, token, deviceName = "";
    private int port;
    private FrameLayout root;
    private SurfaceView surface;
    private WebView overlay;
    private boolean overlayReady;
    private String pendingOverlay;
    private volatile Link link;
    private volatile Video video;
    private volatile Audio audio;
    private volatile Control control;
    private volatile boolean active;
    private int attempts;
    private int videoW, videoH;
    private int remoteRotation;
    private int pendingRotation = -1;
    private OrientationEventListener orientation;
    private boolean muted;
    private String lastClip = "";
    private boolean ignoreNextRemoteClip;
    private OnBackInvokedCallback backCallback;
    private Typer typer;
    private Bubble bubble;
    private boolean remoteTyping, keysWanted, keysShown, keysManual;
    private int keysHeight;
    private float tapY;
    private long tapTime = -10000, keysClosedAt = -10000;
    private boolean backSent;

    private final long[] lastX = new long[16], lastY = new long[16];
    private final boolean[] forwarded = new boolean[16];
    private boolean gesture3;
    private long firstDown;
    private float gx, gy;
    private boolean gMoved;

    static void open(Context c, String pc, String device) {
        Intent i = new Intent(c, StreamActivity.class);
        i.putExtra("pc", pc);
        i.putExtra("device", device);
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        c.startActivity(i);
    }

    @SuppressLint({"SetJavaScriptEnabled", "ClickableViewAccessibility"})
    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        prefs = new Prefs(this);
        settings = prefs.settings();
        muted = !settings.optBoolean("audio", true);
        readIntent(getIntent());
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        getWindow().setDecorFitsSystemWindows(false);
        WindowManager.LayoutParams lp = getWindow().getAttributes();
        lp.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS;
        getWindow().setAttributes(lp);

        root = new FrameLayout(this);
        root.setBackgroundColor(Color.BLACK);
        surface = new SurfaceView(this);
        surface.getHolder().addCallback(this);
        surface.setOnTouchListener((v, e) -> onTouch(e));
        root.addView(surface, new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT, Gravity.CENTER));

        typer = new Typer(this, new Typer.Host() {
            @Override
            public void onTyped(int removed, String added) {
                Control c = control;
                if (c == null) return;
                for (int i = 0; i < removed; i++) c.press(KeyEvent.KEYCODE_DEL);
                if (!added.isEmpty()) c.type(added);
            }

            @Override
            public void onEnter() {
                press(KeyEvent.KEYCODE_ENTER);
            }
        });
        root.addView(typer, new FrameLayout.LayoutParams(2, 2, Gravity.TOP | Gravity.START));
        root.setOnApplyWindowInsetsListener((v, in) -> {
            onKeys(in.isVisible(WindowInsets.Type.ime()), in.getInsets(WindowInsets.Type.ime()).bottom);
            return WindowInsets.CONSUMED;
        });

        bubble = new Bubble(this, settings.optString("lang").equals("fr"), settings.optBoolean("bubbleRight", true), (float) settings.optDouble("bubbleHeight", 0.4), new Bubble.Host() {
            @Override
            public void onBubble(String action) {
                doAction(action);
            }

            @Override
            public void onBubbleMoved(boolean right, float height) {
                prefs.set("bubbleRight", right);
                prefs.set("bubbleHeight", (double) height);
            }
        });
        root.addView(bubble, new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));

        overlay = new WebView(this);
        overlay.setBackgroundColor(Color.TRANSPARENT);
        overlay.getSettings().setJavaScriptEnabled(true);
        overlay.getSettings().setAllowFileAccess(true);
        overlay.addJavascriptInterface(new Bridge(), "Native");
        overlay.setWebViewClient(new android.webkit.WebViewClient() {
            @Override
            public void onPageFinished(WebView view, String url) {
                overlayReady = true;
                if (pendingOverlay != null) overlay.evaluateJavascript(pendingOverlay, null);
                pendingOverlay = null;
            }
        });
        overlay.loadUrl("file:///android_asset/ui/stream.html");
        root.addView(overlay, new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        setContentView(root);
        immersive();

        if (Build.VERSION.SDK_INT >= 33) {
            backCallback = () -> {
                if (overlay.getVisibility() == View.VISIBLE && isMenuOpen()) closeMenu();
                else if (bubble.isOpen()) bubble.close();
                else if (!backClosesKeys()) press(KeyEvent.KEYCODE_BACK);
            };
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, backCallback);
        }

        orientation = new OrientationEventListener(this) {
            @Override
            public void onOrientationChanged(int deg) {
                if (deg == ORIENTATION_UNKNOWN || !autoRotate()) return;
                int r = -1;
                if (deg >= 330 || deg <= 30) r = 0;
                else if (deg >= 240 && deg <= 300) r = 1;
                else if (deg >= 60 && deg <= 120) r = 3;
                if (r < 0 || r == remoteRotation || r == pendingRotation) return;
                pendingRotation = r;
                final int want = r;
                ui.postDelayed(() -> {
                    if (pendingRotation != want) return;
                    pendingRotation = -1;
                    sendRotation(want);
                }, 350);
            }
        };
        overlayState("connecting", null);
    }

    private void showKeys() {
        keysWanted = true;
        typer.reset();
        typer.setFocusable(true);
        typer.setFocusableInTouchMode(true);
        typer.requestFocus();
        InputMethodManager im = (InputMethodManager) getSystemService(INPUT_METHOD_SERVICE);
        typer.post(() -> {
            if (keysWanted) im.showSoftInput(typer, 0);
        });
    }

    private void hideKeys() {
        keysWanted = false;
        keysManual = false;
        InputMethodManager im = (InputMethodManager) getSystemService(INPUT_METHOD_SERVICE);
        im.hideSoftInputFromWindow(typer.getWindowToken(), 0);
        typer.setFocusable(false);
    }

    private boolean backClosesKeys() {
        if (keysShown) {
            InputMethodManager im = (InputMethodManager) getSystemService(INPUT_METHOD_SERVICE);
            im.hideSoftInputFromWindow(typer.getWindowToken(), 0);
            return true;
        }
        return SystemClock.uptimeMillis() - keysClosedAt < 300;
    }

    private void onKeys(boolean shown, int height) {
        boolean closed = keysShown && !shown;
        keysShown = shown;
        keysHeight = shown ? height : 0;
        shiftForKeys();
        bubble.setKeys(keysHeight);
        if (!closed) return;
        keysClosedAt = SystemClock.uptimeMillis();
        immersive();
        typer.setFocusable(false);
        if (keysWanted && remoteTyping && settings.optBoolean("autoKeys", true)) press(KeyEvent.KEYCODE_BACK);
        keysWanted = false;
        keysManual = false;
        remoteTyping = false;
    }

    private void shiftForKeys() {
        float move = 0;
        if (keysHeight > 0) {
            float line = SystemClock.uptimeMillis() - tapTime > (keysManual ? 20000 : 4000) ? 0 : tapY;
            float room = 72 * getResources().getDisplayMetrics().density;
            move = Math.max(0, Math.min(keysHeight, line + room - (root.getHeight() - keysHeight)));
        }
        surface.animate().translationY(-move).setDuration(160).start();
    }

    private void readIntent(Intent i) {
        pcId = i.getStringExtra("pc");
        deviceId = i.getStringExtra("device");
        JSONObject pc = pcId == null ? null : prefs.pc(pcId);
        if (pc != null) {
            host = pc.optString("host");
            port = pc.optInt("port", Link.DEFAULT_PORT);
            token = pc.optString("token");
        }
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        String old = deviceId;
        readIntent(intent);
        if (old != null && !old.equals(deviceId)) {
            disconnect();
            attempts = 0;
            connect();
        }
    }

    private boolean autoRotate() {
        if (!settings.optBoolean("rotate", true)) return false;
        try {
            return Settings.System.getInt(getContentResolver(), Settings.System.ACCELEROMETER_ROTATION) == 1;
        } catch (Exception e) {
            return true;
        }
    }

    private void sendRotation(int r) {
        remoteRotation = r;
        Link l = link;
        if (l != null) {
            try {
                l.sendQuiet(new JSONObject().put("t", "rotate").put("r", r));
            } catch (Exception ignored) {
            }
        }
    }

    @Override
    protected void onStart() {
        super.onStart();
        settings = prefs.settings();
        bubble.setVisibility(settings.optBoolean("bubble", false) ? View.VISIBLE : View.GONE);
        attempts = 0;
        connect();
        if (orientation.canDetectOrientation()) orientation.enable();
    }

    @Override
    protected void onStop() {
        super.onStop();
        if (link != null) App.log("Stream paused, app in background");
        orientation.disable();
        disconnect();
    }

    @Override
    protected void onDestroy() {
        if (Build.VERSION.SDK_INT >= 33 && backCallback != null)
            getOnBackInvokedDispatcher().unregisterOnBackInvokedCallback(backCallback);
        disconnect();
        overlay.destroy();
        super.onDestroy();
    }

    @Override
    public void onWindowFocusChanged(boolean focus) {
        super.onWindowFocusChanged(focus);
        if (focus) {
            immersive();
            pushClipboard();
        }
    }

    private void immersive() {
        WindowInsetsController c = getWindow().getInsetsController();
        if (c != null) {
            c.hide(WindowInsets.Type.systemBars());
            c.setSystemBarsBehavior(WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
        }
    }

    private int[] phoneSize() {
        Rect b = getWindowManager().getMaximumWindowMetrics().getBounds();
        int w = Math.min(b.width(), b.height()), h = Math.max(b.width(), b.height());
        DisplayMetrics dm = getResources().getDisplayMetrics();
        return new int[]{w, h, dm.densityDpi};
    }

    private String phoneName() {
        String n = null;
        try {
            n = Settings.Global.getString(getContentResolver(), "device_name");
        } catch (Exception ignored) {
        }
        return n == null || n.isEmpty() ? Build.MODEL : n;
    }

    private void connect() {
        if (active) return;
        if (host == null || token == null) {
            overlayState("error", "notPaired");
            return;
        }
        active = true;
        new Thread(() -> {
            try {
                JSONObject pc = prefs.pc(pcId);
                Link l = pc == null ? Link.connect(host, port) : Link.reach(pc, prefs);
                if (pc != null) port = pc.optInt("port", port);
                l.send(new JSONObject().put("t", "hello").put("token", token).put("name", phoneName()).put("v", 1));
                JSONObject w = l.read();
                if (!"welcome".equals(w.optString("t"))) {
                    l.close();
                    active = false;
                    ui.post(() -> overlayState("error", "notPaired"));
                    return;
                }
                if (!active) {
                    l.close();
                    return;
                }
                link = l;
                l.start(new Link.Listener() {
                    @Override
                    public void onMessage(JSONObject m) {
                        handle(l, m);
                    }

                    @Override
                    public void onClosed(String reason) {
                        ui.post(() -> lost(l, reason));
                    }
                });
                int[] s = phoneSize();
                JSONObject start = new JSONObject().put("t", "start").put("id", deviceId)
                        .put("w", s[0]).put("h", s[1]).put("dpi", s[2])
                        .put("quality", settings.optString("quality", "balanced"))
                        .put("fps", settings.optInt("fps", 60))
                        .put("zoom", settings.optInt("size", 100))
                        .put("audio", true)
                        .put("r", remoteRotation);
                l.send(start);
                prefs.setLast(pcId, deviceId);
            } catch (Exception e) {
                App.log("Connect failed: " + e);
                active = false;
                ui.post(() -> retry());
            }
        }, "connect").start();
    }

    private void handle(Link l, JSONObject m) {
        String t = m.optString("t");
        if ("status".equals(t)) ui.post(() -> overlayState(m.optString("s"), null));
        else if ("ready".equals(t)) {
            deviceName = m.optString("name");
            String sid = m.optString("sid");
            boolean withAudio = m.optBoolean("audio", true);
            try {
                Socket vs = Link.stream(host, port, sid, "video");
                Socket as = withAudio ? Link.stream(host, port, sid, "audio") : null;
                Socket cs = Link.stream(host, port, sid, "control");
                Video v = new Video(vs, this, surface.getHolder().getSurface().isValid() ? surface.getHolder().getSurface() : null);
                video = v;
                control = new Control(cs, this);
                if (as != null) {
                    Audio a = new Audio(as, muted);
                    audio = a;
                    a.start();
                }
                v.start();
                attempts = 0;
                ui.post(() -> overlayState("starting", null));
            } catch (Exception e) {
                App.log("Streams failed: " + e);
                l.close();
            }
        } else if ("error".equals(t)) {
            App.log("PC error: " + m.optString("reason") + " " + m.optString("message"));
            attempts = 99;
            ui.post(() -> overlayState("error", m.optString("reason").equals("missing") ? "missing" : "start"));
            l.close();
        } else if ("ime".equals(t)) {
            boolean on = m.optBoolean("on");
            ui.post(() -> {
                if (link != l) return;
                remoteTyping = on;
                App.log("Text field " + (on ? "opened" : "closed"));
                if (on && settings.optBoolean("autoKeys", true)) showKeys();
                else if (!on && keysWanted && !keysManual) hideKeys();
            });
        } else if ("keyframe".equals(t)) {
            Control c = control;
            if (c != null) c.simple(17);
        } else if ("ended".equals(t)) {
            attempts = 99;
            ui.post(() -> overlayState("error", "taken"));
            l.close();
        }
    }

    private void lost(Link l, String reason) {
        if (link != l) return;
        App.log("Link closed: " + reason);
        stopStreams();
        link = null;
        active = false;
        if (isFinishing() || !hasWindowFocusOrVisible()) return;
        retry();
    }

    private boolean hasWindowFocusOrVisible() {
        return getWindow() != null && root.isAttachedToWindow();
    }

    private void retry() {
        attempts++;
        if (attempts > 6) {
            overlayState("error", "lost");
            return;
        }
        overlayState("reconnecting", null);
        ui.postDelayed(() -> {
            if (!active && !isFinishing()) connect();
        }, Math.min(6000, 800L * attempts));
    }

    private void stopStreams() {
        ui.post(() -> {
            remoteTyping = false;
            if (keysWanted) hideKeys();
        });
        Video v = video;
        video = null;
        if (v != null) v.stop();
        Audio a = audio;
        audio = null;
        if (a != null) a.finish();
        Control c = control;
        control = null;
        if (c != null) c.stop();
    }

    private void disconnect() {
        active = false;
        ui.removeCallbacksAndMessages(null);
        Link l = link;
        link = null;
        if (l != null) {
            try {
                l.sendQuiet(new JSONObject().put("t", "bye"));
            } catch (Exception ignored) {
            }
            l.closeLater();
        }
        stopStreams();
    }

    @Override
    public void onVideoSize(int w, int h) {
        ui.post(() -> {
            videoW = w;
            videoH = h;
            surface.getHolder().setFixedSize(w, h);
            int want;
            if (w > h) want = remoteRotation == 3 ? ActivityInfo.SCREEN_ORIENTATION_REVERSE_LANDSCAPE : ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE;
            else want = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT;
            if (getRequestedOrientation() != want) setRequestedOrientation(want);
            layoutSurface();
        });
    }

    @Override
    public void onConfigurationChanged(android.content.res.Configuration c) {
        super.onConfigurationChanged(c);
        ui.post(this::layoutSurface);
        immersive();
    }

    private void layoutSurface() {
        if (videoW <= 0 || videoH <= 0) return;
        int rw = root.getWidth(), rh = root.getHeight();
        if (rw <= 0 || rh <= 0) {
            ui.postDelayed(this::layoutSurface, 50);
            return;
        }
        float s = Math.min((float) rw / videoW, (float) rh / videoH);
        int w = Math.round(videoW * s), h = Math.round(videoH * s);
        if (Math.abs(w - rw) <= 2) w = rw;
        if (Math.abs(h - rh) <= 2) h = rh;
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(w, h, Gravity.CENTER);
        surface.setLayoutParams(lp);
    }

    @Override
    public void onFirstFrame() {
        ui.post(() -> {
            overlayState("live", null);
            if (settings.optBoolean("hint", true)) {
                overlayState("hint", null);
                prefs.set("hint", false);
                settings = prefs.settings();
            }
            if (settings.optBoolean("pin", false)) pin(true);
        });
    }

    @Override
    public void onVideoEnd(String why) {
        Link l = link;
        if (l != null && "lost".equals(why)) l.close();
    }

    @Override
    public void onNeedKeyframe() {
        Control c = control;
        if (c != null) c.simple(17);
    }

    @Override
    public void surfaceCreated(SurfaceHolder holder) {
        Video v = video;
        if (v != null) {
            v.setSurface(holder.getSurface());
        }
    }

    @Override
    public void surfaceChanged(SurfaceHolder holder, int format, int width, int height) {
    }

    @Override
    public void surfaceDestroyed(SurfaceHolder holder) {
        Video v = video;
        if (v != null) v.setSurface(null);
    }

    private int mapX(float x) {
        return Math.round(Math.max(0, Math.min(surface.getWidth() - 1, x)) * videoW / Math.max(1f, surface.getWidth()));
    }

    private int mapY(float y) {
        return Math.round(Math.max(0, Math.min(surface.getHeight() - 1, y)) * videoH / Math.max(1f, surface.getHeight()));
    }

    private void send(int action, int id, float x, float y) {
        Control c = control;
        if (c == null || videoW <= 0 || id < 0 || id >= 16) return;
        int mx = mapX(x), my = mapY(y);
        lastX[id] = mx;
        lastY[id] = my;
        c.touch(action, id, mx, my, videoW, videoH, 1f);
    }

    private void cancelAll() {
        Control c = control;
        for (int id = 0; id < 16; id++) {
            if (!forwarded[id]) continue;
            forwarded[id] = false;
            if (c != null) {
                c.touch(3, id, (int) lastX[id], (int) lastY[id], videoW, videoH, 1f);
                c.touch(Control.UP, id, (int) lastX[id], (int) lastY[id], videoW, videoH, 1f);
            }
        }
    }

    private boolean onTouch(MotionEvent e) {
        int a = e.getActionMasked();
        if (a == MotionEvent.ACTION_DOWN) {
            firstDown = e.getEventTime();
            gesture3 = false;
            gMoved = false;
        }
        if (gesture3) {
            if (a == MotionEvent.ACTION_MOVE) {
                if (Math.hypot(e.getX(0) - gx, e.getY(0) - gy) > 60) gMoved = true;
            } else if (a == MotionEvent.ACTION_UP || a == MotionEvent.ACTION_CANCEL) {
                gesture3 = false;
                if (!gMoved && e.getEventTime() - firstDown < 900) openMenu();
            }
            return true;
        }
        if (a == MotionEvent.ACTION_POINTER_DOWN && e.getPointerCount() == 3 && e.getEventTime() - firstDown < 400) {
            cancelAll();
            gesture3 = true;
            gx = e.getX(0);
            gy = e.getY(0);
            return true;
        }
        switch (a) {
            case MotionEvent.ACTION_DOWN:
            case MotionEvent.ACTION_POINTER_DOWN: {
                int i = e.getActionIndex();
                int id = e.getPointerId(i);
                if (id < 16) forwarded[id] = true;
                send(Control.DOWN, id, e.getX(i), e.getY(i));
                break;
            }
            case MotionEvent.ACTION_MOVE:
                for (int i = 0; i < e.getPointerCount(); i++) {
                    int id = e.getPointerId(i);
                    if (id < 16 && forwarded[id]) send(Control.MOVE, id, e.getX(i), e.getY(i));
                }
                break;
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_POINTER_UP: {
                int i = e.getActionIndex();
                if (!keysShown) {
                    tapY = surface.getTop() + e.getY(i);
                    tapTime = SystemClock.uptimeMillis();
                }
                int id = e.getPointerId(i);
                if (id < 16 && forwarded[id]) {
                    forwarded[id] = false;
                    send(Control.UP, id, e.getX(i), e.getY(i));
                }
                break;
            }
            case MotionEvent.ACTION_CANCEL:
                cancelAll();
                break;
        }
        return true;
    }

    @Override
    public boolean dispatchGenericMotionEvent(MotionEvent e) {
        if (e.getActionMasked() == MotionEvent.ACTION_SCROLL && control != null && videoW > 0) {
            float[] p = new float[]{e.getX() - surface.getX(), e.getY() - surface.getY()};
            control.scroll(mapX(p[0]), mapY(p[1]), videoW, videoH, e.getAxisValue(MotionEvent.AXIS_HSCROLL), e.getAxisValue(MotionEvent.AXIS_VSCROLL));
            return true;
        }
        return super.dispatchGenericMotionEvent(e);
    }

    private void press(int code) {
        Control c = control;
        if (c != null) c.press(code);
    }

    @Override
    public boolean dispatchKeyEvent(KeyEvent e) {
        int code = e.getKeyCode();
        if (overlay.getVisibility() == View.VISIBLE && isMenuOpen()) {
            if (code == KeyEvent.KEYCODE_BACK && e.getAction() == KeyEvent.ACTION_UP) closeMenu();
            if (code == KeyEvent.KEYCODE_BACK) return true;
            return super.dispatchKeyEvent(e);
        }
        if (code == KeyEvent.KEYCODE_BACK && bubble.isOpen()) {
            if (e.getAction() == KeyEvent.ACTION_UP) bubble.close();
            return true;
        }
        boolean volume = code == KeyEvent.KEYCODE_VOLUME_UP || code == KeyEvent.KEYCODE_VOLUME_DOWN || code == KeyEvent.KEYCODE_VOLUME_MUTE;
        if (volume && !settings.optBoolean("volume", true)) return super.dispatchKeyEvent(e);
        Control c = control;
        if (c == null) return code == KeyEvent.KEYCODE_BACK || super.dispatchKeyEvent(e);
        if (e.getAction() == KeyEvent.ACTION_MULTIPLE) {
            if (e.getCharacters() != null) c.text(e.getCharacters());
            return true;
        }
        int action = e.getAction() == KeyEvent.ACTION_DOWN ? Control.DOWN : Control.UP;
        if (code == KeyEvent.KEYCODE_BACK) {
            if (action == Control.DOWN && e.getRepeatCount() == 0) backSent = !backClosesKeys();
            if (!backSent) return true;
            if (action == Control.UP) backSent = false;
        }
        if (keysShown && action == Control.DOWN && code == KeyEvent.KEYCODE_DEL) typer.erased();
        if (keysShown && action == Control.DOWN && code == KeyEvent.KEYCODE_ENTER) typer.reset();
        c.key(action, code, e.getRepeatCount(), e.getMetaState());
        return true;
    }

    @Override
    public void onRemoteClipboard(String text) {
        if (!settings.optBoolean("clipboard", true) || text == null) return;
        ui.post(() -> {
            try {
                if (text.equals(lastClip)) return;
                lastClip = text;
                ClipboardManager cm = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
                cm.setPrimaryClip(ClipData.newPlainText("Twinphone", text));
            } catch (Exception ignored) {
            }
        });
    }

    private void pushClipboard() {
        if (!settings.optBoolean("clipboard", true)) return;
        Control c = control;
        if (c == null) return;
        try {
            ClipboardManager cm = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
            ClipData d = cm.getPrimaryClip();
            if (d == null || d.getItemCount() == 0) return;
            CharSequence t = d.getItemAt(0).coerceToText(this);
            if (t == null) return;
            String s = t.toString();
            if (s.equals(lastClip) || s.length() > 100000) return;
            lastClip = s;
            c.setClipboard(s, false);
        } catch (Exception ignored) {
        }
    }

    private boolean menuOpen;

    private boolean isMenuOpen() {
        return menuOpen;
    }

    private void openMenu() {
        if (keysShown) hideKeys();
        menuOpen = true;
        JSONObject info = new JSONObject();
        try {
            info.put("name", deviceName).put("muted", muted).put("pinned", pinned()).put("rotate", settings.optBoolean("rotate", true)).put("bubble", settings.optBoolean("bubble", false));
        } catch (Exception ignored) {
        }
        overlayState("menu", info.toString());
    }

    private void closeMenu() {
        menuOpen = false;
        overlayState("live", null);
    }

    private boolean pinned() {
        ActivityManager am = (ActivityManager) getSystemService(ACTIVITY_SERVICE);
        return am.getLockTaskModeState() != ActivityManager.LOCK_TASK_MODE_NONE;
    }

    private void pin(boolean on) {
        try {
            if (on && !pinned()) startLockTask();
            else if (!on && pinned()) stopLockTask();
        } catch (Exception e) {
            App.log("Pin: " + e);
        }
    }

    private void overlayState(String state, String extra) {
        if (state.equals("live")) {
            menuOpen = false;
            overlay.setVisibility(View.GONE);
        } else overlay.setVisibility(View.VISIBLE);
        if (state.equals("hint")) {
            ui.postDelayed(() -> {
                if (!menuOpen && video != null) overlayState("live", null);
            }, 4500);
        }
        String js = "window.show&&show(" + JSONObject.quote(state) + "," + (extra == null ? "null" : JSONObject.quote(extra)) + ")";
        if (overlayReady) overlay.evaluateJavascript(js, null);
        else pendingOverlay = js;
    }

    private class Bridge {
        @JavascriptInterface
        public String settings() {
            return prefs.settings().toString();
        }

        @JavascriptInterface
        public void act(String name) {
            ui.post(() -> doAction(name));
        }
    }

    private void doAction(String name) {
        switch (name) {
            case "close":
                if (video != null) closeMenu();
                break;
            case "keyboard":
                closeMenu();
                if (keysShown) hideKeys();
                else {
                    keysManual = true;
                    showKeys();
                }
                break;
            case "menu":
                openMenu();
                break;
            case "bubble":
                boolean b = !settings.optBoolean("bubble", false);
                prefs.set("bubble", b);
                settings = prefs.settings();
                bubble.close();
                bubble.setVisibility(b ? View.VISIBLE : View.GONE);
                closeMenu();
                break;
            case "home":
                closeMenu();
                press(KeyEvent.KEYCODE_HOME);
                break;
            case "back":
                closeMenu();
                press(KeyEvent.KEYCODE_BACK);
                break;
            case "recents":
                closeMenu();
                press(KeyEvent.KEYCODE_APP_SWITCH);
                break;
            case "notifications":
                closeMenu();
                if (control != null) control.simple(5);
                break;
            case "rotate":
                closeMenu();
                sendRotation(remoteRotation == 0 ? 1 : 0);
                break;
            case "sound":
                muted = !muted;
                if (audio != null) audio.setMuted(muted);
                prefs.set("audio", !muted);
                openMenu();
                break;
            case "pin":
                boolean p = !pinned();
                closeMenu();
                pin(p);
                break;
            case "paste":
                closeMenu();
                pushClipboardPaste();
                break;
            case "retry":
                attempts = 0;
                disconnect();
                overlayState("connecting", null);
                connect();
                break;
            case "leave":
                pin(false);
                disconnect();
                Intent i = new Intent(this, MainActivity.class);
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP);
                startActivity(i);
                finish();
                break;
        }
    }

    private void pushClipboardPaste() {
        Control c = control;
        if (c == null) return;
        try {
            ClipboardManager cm = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
            ClipData d = cm.getPrimaryClip();
            if (d == null || d.getItemCount() == 0) return;
            CharSequence t = d.getItemAt(0).coerceToText(this);
            if (t != null) c.setClipboard(t.toString(), true);
        } catch (Exception ignored) {
        }
    }
}
