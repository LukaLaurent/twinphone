package com.novafox.twinphone;

import android.app.Application;
import android.content.Context;
import android.os.Build;

import java.io.File;
import java.io.FileOutputStream;
import java.io.PrintWriter;
import java.io.StringWriter;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.time.LocalDate;
import java.time.LocalTime;
import java.time.temporal.ChronoUnit;
import java.util.Arrays;

public class App extends Application {
    private static File logs;

    @Override
    public void onCreate() {
        super.onCreate();
        logs = new File(getFilesDir(), "logs");
        logs.mkdirs();
        File[] files = logFiles();
        for (int i = 0; i < files.length - 14; i++) files[i].delete();
        log("Start " + version(this) + ", Android " + Build.VERSION.RELEASE + ", " + Build.MODEL);
        Thread.UncaughtExceptionHandler previous = Thread.getDefaultUncaughtExceptionHandler();
        Thread.setDefaultUncaughtExceptionHandler((thread, error) -> {
            StringWriter text = new StringWriter();
            error.printStackTrace(new PrintWriter(text, true));
            log("Crash " + text);
            if (previous != null) previous.uncaughtException(thread, error);
        });
    }

    static String version(Context context) {
        try {
            return context.getPackageManager().getPackageInfo(context.getPackageName(), 0).versionName;
        } catch (Exception error) {
            return "";
        }
    }

    static synchronized void log(String line) {
        String entry = LocalTime.now().truncatedTo(ChronoUnit.SECONDS) + " " + line + "\n";
        try (FileOutputStream out = new FileOutputStream(new File(logs, LocalDate.now() + ".log"), true)) {
            out.write(entry.getBytes(StandardCharsets.UTF_8));
        } catch (Exception ignored) {
        }
    }

    static synchronized String readLogs() {
        File[] files = logFiles();
        StringBuilder text = new StringBuilder();
        for (int i = Math.max(0, files.length - 2); i < files.length; i++) {
            try {
                text.append(files[i].getName()).append('\n');
                text.append(new String(Files.readAllBytes(files[i].toPath()), StandardCharsets.UTF_8));
            } catch (Exception ignored) {
            }
        }
        int max = 60000;
        return text.length() > max ? text.substring(text.length() - max) : text.toString();
    }

    private static File[] logFiles() {
        File[] files = logs.listFiles();
        if (files == null) return new File[0];
        Arrays.sort(files);
        return files;
    }
}
