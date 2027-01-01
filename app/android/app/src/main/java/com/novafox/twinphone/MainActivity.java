package com.novafox.twinphone;

import android.annotation.SuppressLint;
import android.app.Activity;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Intent;
import android.content.res.Configuration;
import android.graphics.Color;
import android.graphics.Insets;
import android.net.Uri;
import android.net.wifi.WifiManager;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.webkit.JavascriptInterface;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.window.OnBackInvokedCallback;
import android.window.OnBackInvokedDispatcher;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.List;

public class MainActivity extends Activity {
    private final Handler ui = new Handler(Looper.getMainLooper());
    private Prefs prefs;
    private WebView web;
    private boolean ready;
    private volatile Link link;
    private volatile String linkPc;
    private OnBackInvokedCallback backCallback;
    private boolean autoOpened;

    @SuppressLint("SetJavaScriptEnabled")
    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        prefs = new Prefs(this);
        getWindow().setDecorFitsSystemWindows(false);
        getWindow().setStatusBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarColor(Color.TRANSPARENT);
        getWindow().setNavigationBarContrastEnforced(false);
        web = new WebView(this);
        web.setBackgroundColor(getColor(R.color.charcoal));
        web.getSettings().setJavaScriptEnabled(true);
        web.getSettings().setDomStorageEnabled(true);
        web.getSettings().setAllowFileAccess(true);
        web.addJavascriptInterface(new Bridge(), "Native");
        web.setWebViewClient(new WebViewClient() {
            @Override
            public void onPageFinished(WebView view, String url) {
                ready = true;
                pushInsets();
            }
        });
        web.setOnApplyWindowInsetsListener((v, insets) -> {
            pushInsets();
            return insets;
        });
        web.loadUrl("file:///android_asset/ui/index.html");
        setContentView(web);
        if (Build.VERSION.SDK_INT >= 33) {
            backCallback = this::goBack;
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, backCallback);
        }
        JSONObject s = prefs.settings();
        if (state == null && s.optBoolean("autoOpen", false) && !prefs.lastPc().isEmpty() && !prefs.lastDevice().isEmpty() && prefs.pc(prefs.lastPc()) != null) {
            autoOpened = true;
            StreamActivity.open(this, prefs.lastPc(), prefs.lastDevice());
        }
    }

    private void pushInsets() {
        if (!ready) return;
        WindowInsets wi = web.getRootWindowInsets();
        if (wi == null) return;
        Insets i = wi.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
        float d = getResources().getDisplayMetrics().density;
        web.evaluateJavascript("window.setSafe&&setSafe(" + Math.round(i.top / d) + "," + Math.round(i.bottom / d) + ")", null);
    }

    @Override
    public void onBackPressed() {
        goBack();
    }

    private void goBack() {
        web.evaluateJavascript("window.back?back():false", r -> {
            if (!"true".equals(r)) moveTaskToBack(true);
        });
    }

    @Override
    protected void onResume() {
        super.onResume();
        barColors();
        if (ready) web.evaluateJavascript("window.resume&&resume()", null);
    }

    @Override
    protected void onStop() {
        super.onStop();
        closeLink();
    }

    @Override
    protected void onDestroy() {
        if (Build.VERSION.SDK_INT >= 33 && backCallback != null)
            getOnBackInvokedDispatcher().unregisterOnBackInvokedCallback(backCallback);
        closeLink();
        web.destroy();
        super.onDestroy();
    }

    @Override
    public void onConfigurationChanged(Configuration c) {
        super.onConfigurationChanged(c);
        barColors();
        if (ready) web.evaluateJavascript("window.themeChanged&&themeChanged(" + systemDark() + ")", null);
    }

    private void barColors() {
        String theme = prefs.settings().optString("theme", "system");
        boolean light = theme.equals("light") || (!theme.equals("dark") && !systemDark());
        int both = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS;
        WindowInsetsController c = getWindow().getInsetsController();
        if (c != null) c.setSystemBarsAppearance(light ? both : 0, both);
    }

    private boolean systemDark() {
        return (getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
    }

    private void emit(JSONObject o) {
        ui.post(() -> {
            if (ready) web.evaluateJavascript("window.onEvent&&onEvent(" + o + ")", null);
        });
    }

    private static JSONObject ev(String t) {
        JSONObject o = new JSONObject();
        try {
            o.put("t", t);
        } catch (Exception ignored) {
        }
        return o;
    }

    private String phoneName() {
        String n = null;
        try {
            n = Settings.Global.getString(getContentResolver(), "device_name");
        } catch (Exception ignored) {
        }
        return n == null || n.isEmpty() ? Build.MODEL : n;
    }

    private void closeLink() {
        Link l = link;
        link = null;
        linkPc = null;
        if (l != null) new Thread(l::close).start();
    }

    private void openPc(String id) {
        JSONObject pc = prefs.pc(id);
        if (pc == null) return;
        if (id.equals(linkPc) && link != null && !link.isClosed()) {
            link.sendQuiet(ev("list"));
            return;
        }
        closeLink();
        linkPc = id;
        new Thread(() -> {
            try {
                emit(ev("pcState").put("pc", id).put("state", "connecting"));
                Link l = Link.reach(pc, prefs);
                l.send(new JSONObject().put("t", "hello").put("token", pc.optString("token")).put("name", phoneName()).put("v", 1));
                JSONObject w = l.read();
                if (!"welcome".equals(w.optString("t"))) {
                    l.close();
                    emit(ev("pcState").put("pc", id).put("state", "denied"));
                    return;
                }
                if (!id.equals(linkPc)) {
                    l.close();
                    return;
                }
                pc.put("name", w.optString("pc", pc.optString("name")));
                prefs.savePc(pc);
                link = l;
                emit(ev("pcState").put("pc", id).put("state", "online"));
                l.start(new Link.Listener() {
                    @Override
                    public void onMessage(JSONObject m) {
                        if ("devices".equals(m.optString("t"))) {
                            try {
                                m.put("pc", id);
                            } catch (Exception ignored) {
                            }
                            emit(m);
                        }
                    }

                    @Override
                    public void onClosed(String reason) {
                        if (link == l) {
                            link = null;
                            try {
                                emit(ev("pcState").put("pc", id).put("state", "offline"));
                            } catch (Exception ignored) {
                            }
                        }
                    }
                });
            } catch (Exception e) {
                App.log("PC " + id + " unreachable: " + e);
                try {
                    if (id.equals(linkPc)) emit(ev("pcState").put("pc", id).put("state", "offline"));
                } catch (Exception ignored) {
                }
            }
        }, "pc-link").start();
    }

    private void pair(String host, int port, String code) {
        new Thread(() -> {
            try {
                Link l = Link.connect(host, port);
                l.send(new JSONObject().put("t", "pair").put("code", code).put("name", phoneName()).put("v", 1));
                JSONObject w = l.read();
                l.close();
                if (!"welcome".equals(w.optString("t"))) {
                    emit(ev("pairError").put("reason", "closed".equals(w.optString("reason")) ? "closed" : "code"));
                    return;
                }
                JSONObject pc = new JSONObject().put("id", w.optString("id")).put("name", w.optString("pc"))
                        .put("host", host).put("port", port).put("token", w.optString("token"));
                prefs.savePc(pc);
                App.log("Paired with " + pc.optString("name") + " at " + host);
                emit(ev("paired").put("pc", strip(pc)));
            } catch (Exception e) {
                App.log("Pair failed: " + e);
                try {
                    emit(ev("pairError").put("reason", "unreachable"));
                } catch (Exception ignored) {
                }
            }
        }, "pair").start();
    }

    private static JSONObject strip(JSONObject pc) {
        try {
            JSONObject o = new JSONObject(pc.toString());
            o.remove("token");
            return o;
        } catch (Exception e) {
            return new JSONObject();
        }
    }

    private class Bridge {
        @JavascriptInterface
        public String load() {
            try {
                JSONArray pcs = prefs.pcs(), out = new JSONArray();
                for (int i = 0; i < pcs.length(); i++) out.put(strip(pcs.getJSONObject(i)));
                return new JSONObject().put("settings", prefs.settings()).put("pcs", out)
                        .put("lastPc", prefs.lastPc()).put("lastDevice", prefs.lastDevice())
                        .put("version", App.version(MainActivity.this)).put("dark", systemDark()).toString();
            } catch (Exception e) {
                return "{}";
            }
        }

        @JavascriptInterface
        public void saveSettings(String json) {
            try {
                prefs.saveSettings(new JSONObject(json));
                ui.post(MainActivity.this::barColors);
            } catch (Exception ignored) {
            }
        }

        @JavascriptInterface
        public void scan() {
            new Thread(() -> {
                WifiManager wm = (WifiManager) getApplicationContext().getSystemService(WIFI_SERVICE);
                WifiManager.MulticastLock lock = wm == null ? null : wm.createMulticastLock("twinphone");
                try {
                    if (lock != null) lock.acquire();
                    List<JSONObject> found = Link.discover(Link.DEFAULT_PORT, 2500);
                    JSONArray a = new JSONArray();
                    for (JSONObject o : found) a.put(o);
                    emit(ev("found").put("list", a));
                } catch (Exception e) {
                    App.log("Scan " + e);
                } finally {
                    if (lock != null && lock.isHeld()) lock.release();
                }
            }, "scan").start();
        }

        @JavascriptInterface
        public void pair(String host, int port, String code) {
            MainActivity.this.pair(host.trim(), port <= 0 ? Link.DEFAULT_PORT : port, code.trim());
        }

        @JavascriptInterface
        public void openPc(String id) {
            ui.post(() -> MainActivity.this.openPc(id));
        }

        @JavascriptInterface
        public void closePc() {
            closeLink();
        }

        @JavascriptInterface
        public void power(String device, boolean on) {
            Link l = link;
            if (l != null) {
                try {
                    l.sendQuiet(new JSONObject().put("t", "power").put("id", device).put("on", on));
                } catch (Exception ignored) {
                }
            }
        }

        @JavascriptInterface
        public void open(String pc, String device) {
            ui.post(() -> {
                closeLink();
                StreamActivity.open(MainActivity.this, pc, device);
            });
        }

        @JavascriptInterface
        public void forgetPc(String id) {
            prefs.forgetPc(id);
            if (id.equals(linkPc)) closeLink();
        }

        @JavascriptInterface
        public void editPc(String id, String host, int port) {
            JSONObject pc = prefs.pc(id);
            if (pc == null) return;
            try {
                pc.put("host", host.trim()).put("port", port <= 0 ? Link.DEFAULT_PORT : port);
            } catch (Exception ignored) {
            }
            prefs.savePc(pc);
        }

        @JavascriptInterface
        public void openSite() {
            ui.post(() -> {
                try {
                    startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("https://novafox.fr")));
                } catch (Exception e) {
                    App.log("Open site: " + e);
                }
            });
        }

        @JavascriptInterface
        public void copyLogs() {
            ui.post(() -> {
                ClipboardManager cm = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
                cm.setPrimaryClip(ClipData.newPlainText("Twinphone logs", App.readLogs()));
                Toast.makeText(MainActivity.this, prefs.settings().optString("lang").equals("fr") ? "Logs copiés" : "Logs copied", Toast.LENGTH_SHORT).show();
            });
        }
    }
}
