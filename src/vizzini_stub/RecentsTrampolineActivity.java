package com.tarak.vizzinistub;

import android.app.Activity;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Bundle;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;
import org.json.JSONObject;

public class RecentsTrampolineActivity extends Activity {
    private static final String USER_CFG = "/sdcard/tarak_buttons.json";
    private static final String SYS_CFG  = "/system/etc/tarak_buttons.json";
    private static final int DEFAULT_CHORD_MS = 500;
    private static final int FLAGS =
            Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP;

    // Single-slot in-memory chord matcher (zero daemon, zero disk I/O, resets on match)
    private static final Object CHORD_LOCK = new Object();
    private static String lastChordGroup = null;
    private static String lastChordSlot  = null;
    private static long   lastChordNs    = 0L;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        try {
            dispatch(getIntent());
        } catch (Throwable ignored) {}
        finish();
        overridePendingTransition(0, 0);
    }

    private void dispatch(Intent in) {
        JSONObject cfg = loadConfig();
        String[] pair = resolveSlotAndTarget(in, cfg);
        String slot = pair[0];
        String spec = pair[1];
        if (spec == null) return;
        for (String part : spec.split("\\|")) {
            String target = part.trim();
            if (target.isEmpty()) continue;
            if (launchTarget(target, slot, cfg)) return;
        }
    }

    private boolean launchTarget(String target, String slot, JSONObject cfg) {
        if ("NONE".equalsIgnoreCase(target)) return true;

        // Generic zero-daemon chord: CHORD:<group>:<ACTION>
        if (target.regionMatches(true, 0, "CHORD:", 0, 6)) {
            int sep = target.indexOf(':', 6);
            if (sep <= 6 || sep >= target.length() - 1) return true;
            String group  = target.substring(6, sep).trim();
            String action = target.substring(sep + 1).trim();
            if (group.isEmpty() || action.isEmpty()) return true;

            int windowMs = cfg.optInt("chord_ms", DEFAULT_CHORD_MS);
            if (windowMs < 50) windowMs = DEFAULT_CHORD_MS;

            boolean matched;
            long now = System.nanoTime();
            long windowNs = windowMs * 1_000_000L;
            synchronized (CHORD_LOCK) {
                matched = lastChordGroup != null
                        && lastChordGroup.equalsIgnoreCase(group)
                        && lastChordSlot != null
                        && !lastChordSlot.equals(slot)
                        && (now - lastChordNs) <= windowNs;
                if (matched) {
                    lastChordGroup = null;
                    lastChordSlot = null;
                    lastChordNs = 0L;
                } else {
                    lastChordGroup = group;
                    lastChordSlot = slot;
                    lastChordNs = now;
                }
            }
            if (!matched) return true;
            return launchTarget(action, slot, cfg);
        }

        if ("SETTINGS_SEARCH".equalsIgnoreCase(target)) {
            return launchCmp("com.amazon.tv.settings.v2", "com.amazon.tv.settings.v2.search.SettingsSearchActivity")
                || launchCmp("com.amazon.tv.settings.v2", "com.amazon.tv.settings.v2.tv.device.DeviceActivity");
        }
        if ("MY_FIRE_TV".equalsIgnoreCase(target)) {
            return launchCmp("com.amazon.tv.settings.v2", "com.amazon.tv.settings.v2.tv.device.DeviceActivity");
        }
        if ("DISPLAY_SOUNDS".equalsIgnoreCase(target)) {
            return launchCmp("com.amazon.tv.settings.v2", "com.amazon.tv.settings.v2.tv.display_sounds.DisplayAndSoundsActivity");
        }
        if ("PREFERENCES".equalsIgnoreCase(target)) {
            return launchCmp("com.amazon.tv.settings.v2", "com.amazon.tv.settings.v2.tv.preferences.PreferencesActivity");
        }
        if ("ACCESSIBILITY".equalsIgnoreCase(target)) {
            return launchCmp("com.amazon.tv.settings.v2", "com.amazon.tv.settings.v2.tv.accessibility.AccessibilityActivity");
        }
        if ("NETWORK".equalsIgnoreCase(target)) {
            return launchCmp("com.amazon.tv.settings.v2", "com.amazon.tv.settings.v2.tv.network.NetworkActivity");
        }
        if ("SCREENSAVER".equalsIgnoreCase(target)) {
            // FireTVKeyPolicyManager fires NAVIGATE_TO_RECENTS on ACTION_DOWN; wait for key
            // release so PhoneWindowManager does not treat trailing ACTION_UP as WAKE_REASON_WAKE_KEY.
            try { Thread.sleep(400); } catch (InterruptedException ignored) {}
            return launchCmp("com.android.systemui", "com.android.systemui.Somnambulator");
        }
        if ("SLEEP".equalsIgnoreCase(target)) {
            try {
                Process p = Runtime.getRuntime().exec(new String[]{"su", "-c", "input keyevent 223"});
                return p.waitFor() == 0;
            } catch (Throwable ignored) {
                return false;
            }
        }
        if ("SCREENSHOT".equalsIgnoreCase(target)) {
            return captureScreenshot();
        }
        if (target.indexOf('/') > 0) {
            int slash = target.indexOf('/');
            String pkg = target.substring(0, slash);
            String cls = target.substring(slash + 1);
            if (cls.startsWith(".")) cls = pkg + cls;
            return launchCmp(pkg, cls);
        }
        return launchPkg(target);
    }

    private boolean captureScreenshot() {
        try {
            String ts = new SimpleDateFormat("yyyyMMdd_HHmmss_SSS", Locale.US).format(new Date());
            String cmd = "(trap '' HUP; sleep 0.15; "
                    + "c=$(pidof screencap 2>/dev/null | wc -w); [ \"${c:-0}\" -ge 3 ] && exit 0; "
                    + "mkdir -p /sdcard/Pictures/Screenshots; "
                    + "f=\"/sdcard/Pictures/Screenshots/screen_" + ts + ".png\"; "
                    + "screencap -p \"$f.tmp\" && mv \"$f.tmp\" \"$f\" || rm -f \"$f.tmp\""
                    + ") </dev/null >/dev/null 2>&1 &";
            Process p = Runtime.getRuntime().exec(new String[]{"su", "-c", cmd});
            return p.waitFor() == 0;
        } catch (Throwable ignored) {
            return false;
        }
    }

    private String[] resolveSlotAndTarget(Intent in, JSONObject cfg) {
        if (in == null) return new String[]{"recents", pick(cfg, "recents", "SETTINGS_SEARCH")};
        String act = in.getAction();
        if ("com.amazon.tv.action.NAVIGATE_TO_RECENTS".equals(act)) {
            return new String[]{"recents", pick(cfg, "recents", "SETTINGS_SEARCH")};
        }
        if ("android.settings.SETTINGS".equals(act)) {
            return new String[]{"settings", pick(cfg, "settings", "SETTINGS_SEARCH")};
        }
        Uri uri = in.getData();
        if (uri != null) {
            String scheme = uri.getScheme();
            if ("livetv".equals(scheme)) {
                return new String[]{"live_tv", pick(cfg, "live_tv", "SCREENSAVER")};
            }
            if ("amzns".equals(scheme)) {
                String asin = uri.getQueryParameter("asin");
                String ref  = uri.getQueryParameter("clickStreamReftag");
                String p    = uri.getQueryParameter("p");
                String item = uri.getQueryParameter("libraryItemId");
                if (asin != null) {
                    String exact = cfg.optString(asin, "");
                    if (!exact.isEmpty()) return new String[]{"asin:" + asin, exact};
                }
                if (ref != null) {
                    String exact = cfg.optString(ref, "");
                    if (!exact.isEmpty()) return new String[]{"ref:" + ref, exact};
                }
                if ("deeplink_prime_video".equals(item) || "com.amazon.firebat".equals(p)) {
                    return new String[]{"btn_1", pick(cfg, "btn_1", "NONE")};
                }
                if ("r_btn_app_1".equals(ref) || "B00OGRMULA".equals(asin)) {
                    return new String[]{"btn_2", pick(cfg, "btn_2", "NONE")};
                }
                if ("r_btn_app_12".equals(ref) || "B07Y8SJGCV".equals(asin)) {
                    return new String[]{"btn_3", pick(cfg, "btn_3", "NONE")};
                }
                if ("r_btn_app_77".equals(ref) || "B08BG9MPT9".equals(asin)) {
                    return new String[]{"btn_4", pick(cfg, "btn_4", "NONE")};
                }
            }
        }
        return new String[]{"recents", pick(cfg, "recents", "SETTINGS_SEARCH")};
    }

    private static String pick(JSONObject cfg, String key, String defVal) {
        String v = cfg.optString(key, null);
        return v != null ? v : defVal;
    }

    private static JSONObject loadConfig() {
        String raw = readFile(USER_CFG);
        if (raw == null) raw = readFile(SYS_CFG);
        if (raw != null) {
            try {
                // Strip optional full-line // comments before parsing
                StringBuilder sb = new StringBuilder();
                for (String line : raw.split("\n")) {
                    if (!line.trim().startsWith("//")) sb.append(line).append('\n');
                }
                return new JSONObject(sb.toString());
            } catch (Throwable ignored) {}
        }
        return new JSONObject();
    }

    private static String readFile(String path) {
        File f = new File(path);
        if (!f.isFile() || !f.canRead()) return null;
        try (FileInputStream in = new FileInputStream(f)) {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[1024];
            int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
            return new String(out.toByteArray(), "UTF-8");
        } catch (Throwable t) {
            return null;
        }
    }

    private boolean launchCmp(String pkg, String cls) {
        try {
            Intent i = new Intent();
            i.setClassName(pkg, cls);
            i.addFlags(FLAGS);
            startActivity(i);
            return true;
        } catch (Throwable t) {
            return false;
        }
    }

    private boolean launchPkg(String pkg) {
        try {
            PackageManager pm = getPackageManager();
            Intent i = pm.getLeanbackLaunchIntentForPackage(pkg);
            if (i == null) i = pm.getLaunchIntentForPackage(pkg);
            if (i != null) {
                i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT);
                startActivity(i);
                return true;
            }
        } catch (Throwable ignored) {}
        return false;
    }
}
