package com.tarak.bt;

import android.app.Instrumentation;
import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothClass;
import android.bluetooth.BluetoothDevice;
import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.ServiceConnection;
import android.os.Bundle;
import android.os.IBinder;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;

public class BtScanRunner extends Instrumentation {
    private int durationSec = 12;
    private String mode = "scan";

    static class Hit {
        String mac;
        short rssi;
        int devType;
        int major;
        int devClass;
        String name;
    }

    @Override
    public void onCreate(Bundle arguments) {
        super.onCreate(arguments);
        if (arguments != null) {
            String m = arguments.getString("mode");
            if (m != null && !m.trim().isEmpty()) mode = m.trim().toLowerCase();
            String d = arguments.getString("duration");
            if (d != null) {
                try { durationSec = Math.max(4, Math.min(20, Integer.parseInt(d.trim()))); } catch (Throwable ignored) {}
            }
        }
        start();
    }

    private void bindProfile(Context ctx, String action, String cls, int flags,
                             final IBinder[] slot, final int idx, final CountDownLatch latch) {
        final AtomicBoolean counted = new AtomicBoolean(false);
        try {
            Intent intent = new Intent(action);
            intent.setClassName("com.android.bluetooth", cls);
            ServiceConnection conn = new ServiceConnection() {
                @Override
                public void onServiceConnected(ComponentName name, IBinder service) {
                    slot[idx] = service;
                    if (latch != null && counted.compareAndSet(false, true)) latch.countDown();
                }
                @Override
                public void onServiceDisconnected(ComponentName name) {}
            };
            boolean ok = ctx.bindService(intent, conn, flags);
            if (!ok && latch != null && counted.compareAndSet(false, true)) {
                latch.countDown();
            }
        } catch (Throwable t) {
            if (latch != null && counted.compareAndSet(false, true)) latch.countDown();
        }
    }

    @Override
    public void onStart() {
        final Context ctx = getTargetContext();
        final BluetoothAdapter adapter = BluetoothAdapter.getDefaultAdapter();

        if (adapter == null || !adapter.isEnabled()) {
            Bundle b = new Bundle();
            b.putString("error", "Bluetooth adapter unavailable or disabled");
            finish(1, b);
            return;
        }

        // Bind HidHost (slot 0), A2DP (slot 1), and optional HFP (slot 2)
        final IBinder[] binders = new IBinder[3];
        final CountDownLatch bindLatch = new CountDownLatch(2);
        bindProfile(ctx, "android.bluetooth.IBluetoothHidHost", "com.android.bluetooth.hid.HidHostService", 1, binders, 0, bindLatch);
        bindProfile(ctx, "android.bluetooth.IBluetoothA2dp", "com.android.bluetooth.a2dp.A2dpService", 1, binders, 1, bindLatch);
        bindProfile(ctx, "android.bluetooth.IBluetoothHeadset", "com.android.bluetooth.hfp.HeadsetService", 0, binders, 2, null);

        if ("bind".equals(mode)) {
            try { bindLatch.await(1500, TimeUnit.MILLISECONDS); } catch (InterruptedException ignored) {}
            Bundle done = new Bundle();
            if (binders[0] != null) done.putBinder("hid", binders[0]);
            if (binders[1] != null) done.putBinder("a2dp", binders[1]);
            if (binders[2] != null) done.putBinder("hfp", binders[2]);
            done.putString("bound", "hid=" + (binders[0] != null) + ",a2dp=" + (binders[1] != null) + ",hfp=" + (binders[2] != null));
            finish(-1, done);
            return;
        }

        final Map<String, Hit> hits = new LinkedHashMap<>();
        final Object doneLock = new Object();
        final boolean[] started = {false};
        final boolean[] finished = {false};

        BroadcastReceiver receiver = new BroadcastReceiver() {
            @Override
            public void onReceive(Context context, Intent intent) {
                if (intent == null) return;
                String act = intent.getAction();
                if ("android.bluetooth.adapter.action.DISCOVERY_STARTED".equals(act)) {
                    synchronized (doneLock) { started[0] = true; }
                } else if (BluetoothAdapter.ACTION_DISCOVERY_FINISHED.equals(act)) {
                    synchronized (doneLock) {
                        if (started[0]) {
                            finished[0] = true;
                            doneLock.notifyAll();
                        }
                    }
                } else if (BluetoothDevice.ACTION_FOUND.equals(act)
                        || BluetoothDevice.ACTION_NAME_CHANGED.equals(act)) {
                    BluetoothDevice dev = intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE);
                    if (dev == null) return;
                    String mac = dev.getAddress();
                    if (mac == null) return;

                    short rssi = intent.getShortExtra(BluetoothDevice.EXTRA_RSSI, (short) -127);
                    BluetoothClass bc = intent.getParcelableExtra(BluetoothDevice.EXTRA_CLASS);
                    if (bc == null) bc = dev.getBluetoothClass();
                    String name = intent.getStringExtra("android.bluetooth.device.extra.NAME");
                    if (name == null || name.isEmpty()) name = dev.getName();

                    synchronized (hits) {
                        Hit h = hits.get(mac);
                        if (h == null) {
                            h = new Hit();
                            h.mac = mac;
                            h.rssi = rssi;
                            h.name = "";
                            hits.put(mac, h);
                        }
                        if (rssi != (short) -127) h.rssi = rssi;
                        int t = dev.getType();
                        if (t != 0 || h.devType == 0) h.devType = t;
                        if (bc != null) {
                            int maj = bc.getMajorDeviceClass();
                            int dc = bc.getDeviceClass();
                            if (maj != 0 || h.major == 0) h.major = maj;
                            if (dc != 0 || h.devClass == 0) h.devClass = dc;
                        }
                        if (name != null && !name.isEmpty()) {
                            h.name = name.replace("|", " ").replace("\n", " ").replace("\r", " ").trim();
                        }
                    }
                }
            }
        };

        IntentFilter f = new IntentFilter();
        f.addAction("android.bluetooth.adapter.action.DISCOVERY_STARTED");
        f.addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED);
        f.addAction(BluetoothDevice.ACTION_FOUND);
        f.addAction(BluetoothDevice.ACTION_NAME_CHANGED);
        ctx.registerReceiver(receiver, f);

        try {
            if (adapter.isDiscovering()) {
                adapter.cancelDiscovery();
                Thread.sleep(250);
            }
            boolean ok = adapter.startDiscovery();
            if (!ok) {
                Bundle b = new Bundle();
                b.putString("error", "startDiscovery() returned false");
                finish(2, b);
                return;
            }

            long deadline = System.currentTimeMillis() + (durationSec * 1000L);
            synchronized (doneLock) {
                while (!finished[0]) {
                    long rem = deadline - System.currentTimeMillis();
                    if (rem <= 0) break;
                    doneLock.wait(rem);
                }
            }
            if (adapter.isDiscovering()) adapter.cancelDiscovery();
        } catch (Throwable t) {
            Bundle b = new Bundle();
            b.putString("error", t.getClass().getSimpleName() + ": " + t.getMessage());
            finish(3, b);
            return;
        } finally {
            try { ctx.unregisterReceiver(receiver); } catch (Throwable ignored) {}
        }

        try { bindLatch.await(500, TimeUnit.MILLISECONDS); } catch (InterruptedException ignored) {}

        synchronized (hits) {
            for (Hit h : hits.values()) {
                Bundle st = new Bundle();
                st.putString("dev", h.mac + "|" + h.rssi + "|" + h.devType + "|" + h.major + "|" + h.devClass + "|" + h.name);
                sendStatus(0, st);
            }
        }
        Bundle done = new Bundle();
        done.putString("count", String.valueOf(hits.size()));
        if (binders[0] != null) done.putBinder("hid", binders[0]);
        if (binders[1] != null) done.putBinder("a2dp", binders[1]);
        if (binders[2] != null) done.putBinder("hfp", binders[2]);
        finish(-1, done);
    }
}
