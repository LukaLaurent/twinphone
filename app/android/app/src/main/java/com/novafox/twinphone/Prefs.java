package com.novafox.twinphone;

import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.Locale;

final class Prefs {
    private final SharedPreferences sp;

    Prefs(Context context) {
        sp = context.getSharedPreferences("twinphone", Context.MODE_PRIVATE);
    }

    JSONObject settings() {
        JSONObject s;
        try {
            s = new JSONObject(sp.getString("settings", "{}"));
        } catch (Exception e) {
            s = new JSONObject();
        }
        try {
            if (!s.has("lang")) s.put("lang", Locale.getDefault().getLanguage().equals("fr") ? "fr" : "en");
            if (!s.has("theme")) s.put("theme", "system");
            if (!s.has("quality")) s.put("quality", "balanced");
            if (!s.has("audio")) s.put("audio", true);
            if (!s.has("rotate")) s.put("rotate", true);
            if (!s.has("volume")) s.put("volume", true);
            if (!s.has("pin")) s.put("pin", false);
            if (!s.has("size")) s.put("size", 100);
            if (!s.has("fps")) s.put("fps", 60);
            if (!s.has("clipboard")) s.put("clipboard", true);
            if (!s.has("autoOpen")) s.put("autoOpen", false);
            if (!s.has("autoKeys")) s.put("autoKeys", true);
            if (!s.has("bubble")) s.put("bubble", false);
            if (!s.has("hint")) s.put("hint", true);
        } catch (Exception ignored) {
        }
        return s;
    }

    void saveSettings(JSONObject s) {
        sp.edit().putString("settings", s.toString()).apply();
    }

    void set(String key, Object value) {
        JSONObject s = settings();
        try {
            s.put(key, value);
        } catch (Exception ignored) {
        }
        saveSettings(s);
    }

    JSONArray pcs() {
        try {
            return new JSONArray(sp.getString("pcs", "[]"));
        } catch (Exception e) {
            return new JSONArray();
        }
    }

    JSONObject pc(String id) {
        JSONArray a = pcs();
        for (int i = 0; i < a.length(); i++) {
            JSONObject o = a.optJSONObject(i);
            if (o != null && id.equals(o.optString("id"))) return o;
        }
        return null;
    }

    void savePc(JSONObject pc) {
        JSONArray a = pcs(), out = new JSONArray();
        boolean replaced = false;
        for (int i = 0; i < a.length(); i++) {
            JSONObject o = a.optJSONObject(i);
            if (o == null) continue;
            if (o.optString("id").equals(pc.optString("id"))) {
                out.put(pc);
                replaced = true;
            } else out.put(o);
        }
        if (!replaced) out.put(pc);
        sp.edit().putString("pcs", out.toString()).apply();
    }

    void forgetPc(String id) {
        JSONArray a = pcs(), out = new JSONArray();
        for (int i = 0; i < a.length(); i++) {
            JSONObject o = a.optJSONObject(i);
            if (o != null && !id.equals(o.optString("id"))) out.put(o);
        }
        sp.edit().putString("pcs", out.toString()).apply();
        if (id.equals(lastPc())) sp.edit().remove("lastPc").remove("lastDevice").apply();
    }

    String lastPc() {
        return sp.getString("lastPc", "");
    }

    String lastDevice() {
        return sp.getString("lastDevice", "");
    }

    void setLast(String pc, String device) {
        sp.edit().putString("lastPc", pc).putString("lastDevice", device).apply();
    }
}
