package com.tarak.tools;

import android.content.Context;
import android.net.wifi.ScanResult;
import android.net.wifi.WifiManager;
import android.os.Looper;
import java.lang.reflect.Field;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

public class WifiTool {
    public static void main(String[] args) {
        try {
            // Initialize Main Looper and System Context while UID 0 still has read access to /data/adb
            Looper.prepareMainLooper();
            Class<?> at = Class.forName("android.app.ActivityThread");
            Object thread = at.getMethod("systemMain").invoke(null);
            Field f = at.getDeclaredField("mAppThread");
            f.setAccessible(true);
            f.set(thread, null);
            Context ctx = (Context) at.getMethod("getSystemContext").invoke(thread);

            WifiManager wm = (WifiManager) ctx.getSystemService(Context.WIFI_SERVICE);
            if (wm == null) {
                System.exit(1);
            }

            // Switch to UID 1000 (system) after all classes and services are loaded in RAM
            Class<?> osClass = Class.forName("android.system.Os");
            int uid = (Integer) osClass.getMethod("getuid").invoke(null);
            if (uid == 0) {
                osClass.getMethod("setgid", int.class).invoke(null, 1000);
                osClass.getMethod("setuid", int.class).invoke(null, 1000);
            }

            if (args.length >= 2 && "enable".equals(args[0])) {
                int netId = Integer.parseInt(args[1]);
                wm.disconnect();
                boolean ok = wm.enableNetwork(netId, true);
                wm.reconnect();
                System.out.println(ok ? "OK" : "FAIL");
                System.exit(ok ? 0 : 1);
            }

            try {
                wm.startScan();
                Thread.sleep(2500);
            } catch (Throwable ignored) {}

            List<ScanResult> results = wm.getScanResults();
            if (results == null || results.isEmpty()) {
                System.exit(0);
            }

            Map<String, ScanResult> bestBySsid = new HashMap<String, ScanResult>();
            for (ScanResult sr : results) {
                if (sr == null || sr.SSID == null) continue;
                String ssid = sr.SSID.trim().replace("|", " ");
                if (ssid.isEmpty()) continue;
                ScanResult prev = bestBySsid.get(ssid);
                if (prev == null || sr.level > prev.level) {
                    bestBySsid.put(ssid, sr);
                }
            }

            for (Map.Entry<String, ScanResult> entry : bestBySsid.entrySet()) {
                ScanResult sr = entry.getValue();
                String bssid = (sr.BSSID != null && !sr.BSSID.isEmpty())
                        ? sr.BSSID.toUpperCase() : "00:00:00:00:00:00";
                String band = (sr.frequency >= 5000) ? "5GHz" : "2.4GHz";
                String caps = (sr.capabilities != null) ? sr.capabilities.toUpperCase() : "";
                String sec = "OPEN";
                if (caps.contains("SAE") || caps.contains("WPA3")) sec = "WPA3";
                else if (caps.contains("WPA2") || caps.contains("PSK") || caps.contains("RSN")) sec = "WPA2";
                else if (caps.contains("WEP")) sec = "WEP";
                else if (caps.contains("OWE")) sec = "OWE";

                System.out.printf("%d|%s|%s|%s|%s\n", sr.level, bssid, band, sec, entry.getKey());
            }
            System.out.flush();
            System.exit(0);
        } catch (Throwable t) {
            t.printStackTrace(System.out);
            System.exit(1);
        }
    }
}
