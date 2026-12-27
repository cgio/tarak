package com.tarak.tools;

import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothClass;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.le.BluetoothLeScanner;
import android.bluetooth.le.ScanCallback;
import android.bluetooth.le.ScanFilter;
import android.bluetooth.le.ScanRecord;
import android.bluetooth.le.ScanResult;
import android.bluetooth.le.ScanSettings;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.Looper;
import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.io.InputStreamReader;
import java.lang.reflect.Field;
import java.lang.reflect.Method;
import java.util.*;

public class BluetoothPairTool {
    private static BluetoothAdapter adapter;
    private static Context systemContext = null;
    private static HandlerThread receiverThread = null;
    private static volatile String activeBondMac = null;
    private static boolean bleOnly = false;

    private static final List<DiscoveredDevice> devices = new ArrayList<>();
    private static Object hidHostBinderProxy = null;
    private static Object a2dpBinderProxy = null;
    private static Object headsetBinderProxy = null;

    static class DiscoveredDevice {
        BluetoothDevice device;
        short rssi;
        String type;
        String transportLabel;
        String name;
        int category;
        boolean fromClassic;
        boolean fromBle;
        int majorClass;

        DiscoveredDevice(BluetoothDevice d, short r, BluetoothClass bc, String advName, boolean classicHit) {
            this.device = d;
            this.rssi = r;
            this.fromClassic = classicHit;
            this.fromBle = !classicHit;
            String rawName = d.getName();
            if ((rawName == null || rawName.isEmpty()) && advName != null && !advName.isEmpty()) {
                rawName = advName;
            }
            this.name = (rawName != null && !rawName.isEmpty()) ? rawName.replace("\"", "'") : "<unnamed>";
            updateTransportAndClass(bc);
        }

        void updateTransportAndClass(BluetoothClass bc) {
            int devType = device.getType();
            if (fromClassic && fromBle) this.transportLabel = "DUAL";
            else if (fromClassic || devType == BluetoothDevice.DEVICE_TYPE_CLASSIC) this.transportLabel = "BR/EDR";
            else if (devType == BluetoothDevice.DEVICE_TYPE_DUAL) this.transportLabel = "DUAL";
            else if (devType == BluetoothDevice.DEVICE_TYPE_LE) this.transportLabel = "BLE";
            else this.transportLabel = "BLE/AUTO";

            BluetoothClass effBc = (bc != null) ? bc : device.getBluetoothClass();
            int major = (effBc != null) ? effBc.getMajorDeviceClass() : 0;
            int devClass = (effBc != null) ? effBc.getDeviceClass() : 0;
            this.majorClass = major;

            if (major == 0x0400) {
                this.category = 1;
                this.type = "AUDIO";
            } else if (major == 0x0500) {
                this.category = 2;
                this.type = classifyPeripheral(devClass);
            } else if (fromClassic && !name.equals("<unnamed>")) {
                this.category = 2;
                this.type = "CLASSIC";
            } else if ((devType == BluetoothDevice.DEVICE_TYPE_LE || transportLabel.startsWith("BLE")) && !name.equals("<unnamed>")) {
                this.category = 2;
                this.type = "BLE_DEV";
            } else if (name.equals("<unnamed>")) {
                this.category = 3;
                this.type = "UNNAMED";
            } else {
                this.category = 2;
                this.type = "OTHER";
            }
        }
    }

    static class BleScannerCallback extends ScanCallback {
        @Override
        public void onScanResult(int callbackType, ScanResult result) {
            if (result == null) return;
            BluetoothDevice dev = result.getDevice();
            short rssi = (short) result.getRssi();
            ScanRecord rec = result.getScanRecord();
            String advName = (rec != null) ? rec.getDeviceName() : null;
            BluetoothClass bc = (dev != null) ? dev.getBluetoothClass() : null;
            recordDiscoveredDevice(dev, rssi, bc, advName, false);
        }

        @Override
        public void onScanFailed(int errorCode) {
            System.out.println("[!] BLE Scanner reported error code: " + errorCode);
        }
    }


static void recordClassicHelperHit(BluetoothDevice dev, short rssi, int devType, int major, int devClass, String name) {
        if (dev == null) return;
        boolean classicHit = (devType != BluetoothDevice.DEVICE_TYPE_LE);
        synchronized (devices) {
            for (DiscoveredDevice d : devices) {
                if (d.device.getAddress().equalsIgnoreCase(dev.getAddress())) {
                    if (classicHit) d.fromClassic = true;
                    else d.fromBle = true;
                    if (rssi != (short) -127) d.rssi = rssi;
                    if (name != null && !name.isEmpty() && (d.name.equals("<unnamed>") || d.name.startsWith("LE-"))) {
                        d.name = name.replace("\"", "'");
                    }
                    applyExplicitClass(d, devType, major, devClass);
                    return;
                }
            }
            DiscoveredDevice d = new DiscoveredDevice(dev, rssi, null, name, classicHit);
            applyExplicitClass(d, devType, major, devClass);
            devices.add(d);
        }
    }

    private static String classifyPeripheral(int devClass) {
        int kbPoint = devClass & 0x00C0;
        int subMinor = devClass & 0x003C;
        if (kbPoint == 0x00C0) return "COMBO_KB";
        if (kbPoint == 0x0040) return "KEYBOARD";
        if (kbPoint == 0x0080) return "POINTING";
        if (subMinor == 0x000C) return "REMOTE";
        if (subMinor == 0x0008 || subMinor == 0x0004) return "GAMEPAD";
        return "PERIPHERAL";
    }

    private static void applyExplicitClass(DiscoveredDevice d, int devType, int major, int devClass) {
        if (d.fromClassic && d.fromBle) d.transportLabel = "DUAL";
        else if (devType == BluetoothDevice.DEVICE_TYPE_DUAL) d.transportLabel = "DUAL";
        else if (d.fromClassic || devType == BluetoothDevice.DEVICE_TYPE_CLASSIC) d.transportLabel = "BR/EDR";
        else if (devType == BluetoothDevice.DEVICE_TYPE_LE) d.transportLabel = "BLE";

        if (major == 0x0400) {
            d.majorClass = major;
            d.category = 1;
            d.type = "AUDIO";
        } else if (major == 0x0500) {
            d.majorClass = major;
            d.category = 2;
            d.type = classifyPeripheral(devClass);
        } else if (d.fromClassic && !d.name.equals("<unnamed>")) {
            d.category = 2;
            d.type = "CLASSIC";
        }
    }

    private static void adoptProfileBindersFromBundle(android.os.Bundle bundle) {
        if (bundle == null) return;
        try {
            android.os.IBinder hid = bundle.getBinder("hid");
            if (hid != null && hid.isBinderAlive()) {
                hidHostRawBinder = hid;
                hidHostBinderProxy = Class.forName("android.bluetooth.IBluetoothHidHost$Stub")
                    .getMethod("asInterface", android.os.IBinder.class).invoke(null, hid);
            }
        } catch (Throwable ignored) {}
        try {
            android.os.IBinder a2dp = bundle.getBinder("a2dp");
            if (a2dp != null && a2dp.isBinderAlive()) {
                a2dpRawBinder = a2dp;
                a2dpBinderProxy = Class.forName("android.bluetooth.IBluetoothA2dp$Stub")
                    .getMethod("asInterface", android.os.IBinder.class).invoke(null, a2dp);
            }
        } catch (Throwable ignored) {}
        try {
            android.os.IBinder hfp = bundle.getBinder("hfp");
            if (hfp != null && hfp.isBinderAlive()) {
                headsetRawBinder = hfp;
                headsetBinderProxy = Class.forName("android.bluetooth.IBluetoothHeadset$Stub")
                    .getMethod("asInterface", android.os.IBinder.class).invoke(null, hfp);
            }
        } catch (Throwable ignored) {}
    }

    private static int invokeBtHelper(String mode, int durationSec) {
        final java.util.concurrent.atomic.AtomicInteger foundCount = new java.util.concurrent.atomic.AtomicInteger(0);
        final java.util.concurrent.CountDownLatch latch = new java.util.concurrent.CountDownLatch(1);
        try {
            Class<?> amClass = Class.forName("android.app.ActivityManager");
            Object iAm = amClass.getMethod("getService").invoke(null);
            Method startInst = iAm.getClass().getMethod(
                "startInstrumentation",
                android.content.ComponentName.class,
                String.class,
                int.class,
                android.os.Bundle.class,
                android.app.IInstrumentationWatcher.class,
                android.app.IUiAutomationConnection.class,
                int.class,
                String.class
            );

            android.os.Bundle args = new android.os.Bundle();
            args.putString("mode", mode);
            if (durationSec > 0) args.putString("duration", String.valueOf(durationSec));

            android.app.IInstrumentationWatcher.Stub watcher = new android.app.IInstrumentationWatcher.Stub() {
                @Override
                public void instrumentationStatus(android.content.ComponentName name, int resultCode, android.os.Bundle results) {
                    if (results == null) return;
                    String payload = results.getString("dev");
                    if (payload != null) {
                        String[] parts = payload.split("\\|", 6);
                        if (parts.length >= 6) {
                            try {
                                String mac = parts[0].trim();
                                short rssi = (short) Integer.parseInt(parts[1].trim());
                                int devType = Integer.parseInt(parts[2].trim());
                                int major = Integer.parseInt(parts[3].trim());
                                int devClass = Integer.parseInt(parts[4].trim());
                                String dname = parts[5].trim();
                                recordClassicHelperHit(adapter.getRemoteDevice(mac), rssi, devType, major, devClass, dname);
                                foundCount.incrementAndGet();
                            } catch (Throwable ignored) {}
                        }
                    }
                }

                @Override
                public void instrumentationFinished(android.content.ComponentName name, int resultCode, android.os.Bundle results) {
                    if (results != null) {
                        adoptProfileBindersFromBundle(results);
                        String err = results.getString("error");
                        if (err != null) System.out.println("[!] Classic helper warning: " + err);
                    }
                    latch.countDown();
                }
            };

            android.content.ComponentName comp = new android.content.ComponentName("com.tarak.bt", "com.tarak.bt.BtScanRunner");
            boolean ok = Boolean.TRUE.equals(startInst.invoke(iAm, comp, null, 0, args, watcher, null, 0, null));
            if (!ok) {
                System.out.println("[!] startInstrumentation(" + mode + ") returned false.");
                return 0;
            }
            long waitMs = "bind".equals(mode) ? 4000L : ((durationSec + 6) * 1000L);
            latch.await(waitMs, java.util.concurrent.TimeUnit.MILLISECONDS);
        } catch (Throwable t) {
            Throwable cause = (t.getCause() != null) ? t.getCause() : t;
            System.out.println("[!] BtHelper(" + mode + ") failed: " + cause.getClass().getSimpleName() + ": " + cause.getMessage());
        }
        return foundCount.get();
    }

    private static int runClassicHelperScan(int durationSec) {
        return invokeBtHelper("scan", durationSec);
    }

    static void recordDiscoveredDevice(BluetoothDevice dev, short rssi, BluetoothClass bc, String advName, boolean classicHit) {
        if (dev == null) return;
        synchronized (devices) {
            for (DiscoveredDevice d : devices) {
                if (d.device.getAddress().equalsIgnoreCase(dev.getAddress())) {
                    if (classicHit) d.fromClassic = true;
                    else d.fromBle = true;
                    if (rssi != Short.MIN_VALUE) d.rssi = rssi;
                    String candidate = (dev.getName() != null && !dev.getName().isEmpty()) ? dev.getName() : advName;
                    if (candidate != null && !candidate.isEmpty()) {
                        if (d.name.equals("<unnamed>") || (classicHit && d.name.startsWith("LE-"))) {
                            d.name = candidate.replace("\"", "'");
                        }
                    }
                    d.updateTransportAndClass(bc);
                    return;
                }
            }
            devices.add(new DiscoveredDevice(dev, rssi, bc, advName, classicHit));
        }
    }

    public static void main(String[] args) {
        if (args != null) {
            for (String a : args) {
                if ("--ble".equals(a) || "-b".equals(a)) bleOnly = true;
            }
        }
        try {
            Class<?>[] preload = new Class<?>[] {
                DiscoveredDevice.class,
                BleScannerCallback.class
            };
            if (preload.length > 0) {
                switchToSystemUid();
            }
            run();
        } catch (Throwable t) {
            System.out.println("\n[FATAL ERROR IN BLUETOOTHPAIRTOOL]");
            t.printStackTrace(System.out);
            System.out.flush();
            System.exit(1);
        }
    }

    private static void switchToSystemUid() {
        try {
            Class<?> osClass = Class.forName("android.system.Os");
            Method getuid = osClass.getMethod("getuid");
            int currentUid = (Integer) getuid.invoke(null);
            if (currentUid == 0) {
                osClass.getMethod("setgid", int.class).invoke(null, 1000);
                osClass.getMethod("setuid", int.class).invoke(null, 1000);
                System.out.println("[+] Switched in-memory identity from UID 0 to UID 1000 (system) for AppOps alignment.");
            }
        } catch (Throwable t) {
            System.out.println("[!] Warning: Could not switch to UID 1000: " + t.getMessage());
        }
    }

private static void run() throws Exception {
        initSystemLooper();
        adapter = BluetoothAdapter.getDefaultAdapter();

        if (adapter == null) {
            System.out.println("[ERROR] Bluetooth adapter not found.");
            System.exit(1);
        }
        if (!adapter.isEnabled()) {
            System.out.println("[+] Enabling Bluetooth radio...");
            adapter.enable();
            Thread.sleep(2000);
        }

        initProfileBindersViaPeek();

        BufferedReader reader = new BufferedReader(new InputStreamReader(System.in));

        while (true) {
            printBondedDevices();

            synchronized (devices) {
                devices.clear();
            }

            if (adapter.isDiscovering()) adapter.cancelDiscovery();

            BluetoothLeScanner leScanner = adapter.getBluetoothLeScanner();
            BleScannerCallback bleCallback = new BleScannerCallback();
            boolean bleStarted = startScreenOffBleScan(leScanner, bleCallback);
            if (bleOnly) {
                System.out.println("\n[+] BLE-Only Scan (5s, started=" + bleStarted + ")...");
            } else {
                System.out.println("\n[+] Pass 1/2: BLE Scan 5s (started=" + bleStarted + ")...");
            }
            Thread.sleep(5000);
            if (leScanner != null && bleStarted) {
                try { leScanner.stopScan(bleCallback); } catch (Throwable ignored) {}
            }

            if (!bleOnly) {
                List<DiscoveredDevice> fastRemotes = new ArrayList<>();
                synchronized (devices) {
                    for (DiscoveredDevice d : devices) {
                        if (d.device.getBondState() == BluetoothDevice.BOND_BONDED) continue;
                        String lowName = d.name != null ? d.name.toLowerCase() : "";
                        if ("REMOTE".equals(d.type) || lowName.contains("fire tv") || lowName.contains("remote")) {
                            fastRemotes.add(d);
                        }
                    }
                }
                if (!fastRemotes.isEmpty()) {
                    Collections.sort(fastRemotes, new Comparator<DiscoveredDevice>() {
                        @Override
                        public int compare(DiscoveredDevice a, DiscoveredDevice b) {
                            return Short.compare(b.rssi, a.rssi);
                        }
                    });
                    System.out.println("\n======================================================================");
                    System.out.println("  FAST-PAIR: UNBONDED REMOTE DETECTED (skipping 18s Classic wait)");
                    System.out.println("======================================================================");
                    for (int fi = 0; fi < fastRemotes.size(); fi++) {
                        DiscoveredDevice fd = fastRemotes.get(fi);
                        System.out.printf("  %2d)  %4d dBm  %-17s  [%-8s | %-10s]  \"%s\"\n",
                            fi + 1, fd.rssi, fd.device.getAddress(), fd.transportLabel, fd.type, fd.name);
                    }
                    System.out.println("======================================================================");
                    System.out.print("Pair remote now [1-" + fastRemotes.size() + "], 'q' quit, or press [Enter] for Classic scan: ");
                    String fastChoice = reader.readLine();
                    if (fastChoice == null || "q".equalsIgnoreCase(fastChoice.trim())) break;
                    fastChoice = fastChoice.trim();
                    if (!fastChoice.isEmpty()) {
                        try {
                            int fidx = Integer.parseInt(fastChoice) - 1;
                            if (fidx >= 0 && fidx < fastRemotes.size()) {
                                pairAndConnectDevice(fastRemotes.get(fidx));
                                break;
                            }
                        } catch (NumberFormatException ignored) {}
                    }
                }

                System.out.println("[+] Pass 2/2: Classic BR/EDR Inquiry + RNR (up to 18s) (via com.tarak.bt helper)...");
                int helperHits = runClassicHelperScan(18);
                if (hidHostBinderProxy == null || a2dpBinderProxy == null) initProfileBindersViaPeek();
                System.out.println("[+] Classic BR/EDR pass complete (helper hits=" + helperHits + ").");
            }

            synchronized (devices) {
                Collections.sort(devices, new Comparator<DiscoveredDevice>() {
                    @Override
                    public int compare(DiscoveredDevice a, DiscoveredDevice b) {
                        if (a.category != b.category) return Integer.compare(a.category, b.category);
                        if (a.fromClassic != b.fromClassic) return a.fromClassic ? -1 : 1;
                        return Short.compare(b.rssi, a.rssi);
                    }
                });
                printDeviceTable();
            }

            if (devices.isEmpty()) {
                System.out.print("\nOptions: 'c <MAC>' connect bonded, 'u <MAC>' unbond, 'r' rescan, 'q' quit: ");
            } else {
                System.out.print("\nSelect [1-" + devices.size() + "] to pair, 'c <MAC>' connect bonded, 'u <MAC>' unbond, 'r' rescan, 'q' quit: ");
            }

            String choice = reader.readLine();
            if (choice == null || "q".equalsIgnoreCase(choice.trim())) break;
            choice = choice.trim();
            if ("r".equalsIgnoreCase(choice)) continue;

            if (choice.toLowerCase().startsWith("c ")) {
                String mac = choice.substring(2).trim().toUpperCase();
                BluetoothDevice dev = adapter.getRemoteDevice(mac);
                connectAllProfilesForDevice(dev, false);
                continue;
            }
            if (choice.toLowerCase().startsWith("u ")) {
                String mac = choice.substring(2).trim().toUpperCase();
                BluetoothDevice dev = adapter.getRemoteDevice(mac);
                removeBondPolling(dev);
                continue;
            }

            try {
                int idx = Integer.parseInt(choice) - 1;
                if (idx >= 0 && idx < devices.size()) {
                    DiscoveredDevice target = devices.get(idx);
                    pairAndConnectDevice(target);
                    break;
                }
            } catch (NumberFormatException ignored) {}
        }

System.exit(0);
    }

    private static android.os.IBinder hidHostRawBinder = null;
    private static android.os.IBinder a2dpRawBinder = null;
    private static android.os.IBinder headsetRawBinder = null;

    private static boolean isBinderAliveSafe(android.os.IBinder b) {
        try { return b != null && b.isBinderAlive(); } catch (Throwable t) { return false; }
    }

    private static void initProfileBindersViaPeek() {
        boolean needHid = (hidHostBinderProxy == null || !isBinderAliveSafe(hidHostRawBinder));
        boolean needA2dp = (a2dpBinderProxy == null || !isBinderAliveSafe(a2dpRawBinder));

        if (needHid || needA2dp) {
            invokeBtHelper("bind", 0);
        }

        if (hidHostBinderProxy == null) {
            hidHostBinderProxy = peekBluetoothProfile(
                    "android.bluetooth.IBluetoothHidHost",
                    "com.android.bluetooth.hid.HidHostService",
                    "android.bluetooth.IBluetoothHidHost$Stub");
        }
        if (a2dpBinderProxy == null) {
            a2dpBinderProxy = peekBluetoothProfile(
                    "android.bluetooth.IBluetoothA2dp",
                    "com.android.bluetooth.a2dp.A2dpService",
                    "android.bluetooth.IBluetoothA2dp$Stub");
        }
        if (headsetBinderProxy == null) {
            headsetBinderProxy = peekBluetoothProfile(
                    "android.bluetooth.IBluetoothHeadset",
                    "com.android.bluetooth.hfp.HeadsetService",
                    "android.bluetooth.IBluetoothHeadset$Stub");
        }

        System.out.println("[+] Profile Binders acquired: HidHost=" + (hidHostBinderProxy != null)
                + ", A2DP=" + (a2dpBinderProxy != null)
                + ", HFP=" + (headsetBinderProxy != null));
    }

    private static Object peekBluetoothProfile(String action, String className, String stubClassName) {
        try {
            Class<?> amClass = Class.forName("android.app.ActivityManager");
            Object iAm = amClass.getMethod("getService").invoke(null);
            Method peekMethod = null;
            for (Method m : iAm.getClass().getMethods()) {
                if (m.getName().equals("peekService")) {
                    peekMethod = m;
                    break;
                }
            }
            if (peekMethod == null) return null;

            Method setClassName = Intent.class.getMethod("setClassName", String.class, String.class);
            Method setPackage = Intent.class.getMethod("setPackage", String.class);

            Intent[] candidates = new Intent[3];
            candidates[0] = new Intent(action);
            setClassName.invoke(candidates[0], "com.android.bluetooth", className);

            candidates[1] = new Intent();
            setClassName.invoke(candidates[1], "com.android.bluetooth", className);

            candidates[2] = new Intent(action);
            setPackage.invoke(candidates[2], "com.android.bluetooth");

            Object rawBinder = null;
            for (Intent intent : candidates) {
                if (peekMethod.getParameterCount() == 3) {
                    rawBinder = peekMethod.invoke(iAm, intent, null, "android");
                } else if (peekMethod.getParameterCount() == 2) {
                    rawBinder = peekMethod.invoke(iAm, intent, null);
                }
                if (rawBinder != null) break;
            }
            if (rawBinder == null) return null;

            Class<?> ibinderCls = Class.forName("android.os.IBinder");
            Class<?> stubCls = Class.forName(stubClassName);
            return stubCls.getMethod("asInterface", ibinderCls).invoke(null, rawBinder);
        } catch (Throwable t) {
            return null;
        }
    }

    @SuppressWarnings("unchecked")
    private static boolean startScreenOffBleScan(BluetoothLeScanner leScanner, ScanCallback callback) {
        if (leScanner == null) return false;
        try {
            Class<?> filterBuilderCls = Class.forName("android.bluetooth.le.ScanFilter$Builder");
            Object filterBuilder = filterBuilderCls.getDeclaredConstructor().newInstance();
            ScanFilter wildcardFilter = (ScanFilter) filterBuilderCls.getMethod("build").invoke(filterBuilder);
            List<ScanFilter> filters = Collections.singletonList(wildcardFilter);

            ScanSettings settings = new ScanSettings.Builder()
                    .setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY)
                    .build();

            leScanner.startScan(filters, settings, callback);
            return true;
        } catch (Throwable t) {
            try {
                leScanner.startScan(callback);
                return true;
            } catch (Throwable t2) {
                System.out.println("[!] BLE startScan failed: " + t2.getMessage());
                return false;
            }
        }
    }

    private static void initSystemLooper() throws Exception {
        final Object initLock = new Object();
        final boolean[] ready = {false};

        Thread mainLooperThread = new Thread(new Runnable() {
            @Override
            public void run() {
                try {
                    Looper.prepareMainLooper();
                    Class<?> activityThread = Class.forName("android.app.ActivityThread");
                    Object thread = activityThread.getMethod("systemMain").invoke(null);
                    Field appThreadField = activityThread.getDeclaredField("mAppThread");
                    appThreadField.setAccessible(true);
                    appThreadField.set(thread, null);
                    systemContext = (Context) activityThread.getMethod("getSystemContext").invoke(thread);
                } catch (Throwable ignored) {}
                synchronized (initLock) {
                    ready[0] = true;
                    initLock.notifyAll();
                }
                try {
                    Looper.loop();
                } catch (Throwable ignored) {}
            }
        }, "SystemMainLooper");
        mainLooperThread.setDaemon(true);
        mainLooperThread.start();

        synchronized (initLock) {
            if (!ready[0]) initLock.wait(3000);
        }
    }

    private static void printBondedDevices() {
        Set<BluetoothDevice> bonded = adapter.getBondedDevices();
        System.out.println("\n--- CURRENTLY BONDED DEVICES (" + (bonded != null ? bonded.size() : 0) + ") ---");
        if (bonded == null || bonded.isEmpty()) return;
        for (BluetoothDevice d : bonded) {
            int hidState = getProfileConnectionState(hidHostBinderProxy, d);
            int a2dpState = getProfileConnectionState(a2dpBinderProxy, d);
            boolean aclConnected = isAclConnected(d);

            String status;
            if (a2dpState == 2 && hidState == 2) status = "A2DP+HID=CONNECTED";
            else if (a2dpState == 2) status = "A2DP=CONNECTED";
            else if (hidState == 2) status = "HID=CONNECTED";
            else if (aclConnected) status = "ACL=OPEN / PROFILE=IDLE";
            else status = "DISCONNECTED";

            String batTag = getDeviceBatteryTag(d);
            System.out.printf("  * %-17s  [type=%d]  [%-23s]  \"%s\"%s\n",
                d.getAddress(), d.getType(), status, d.getName() != null ? d.getName() : "<unnamed>", batTag);
        }
    }

    private static String getDeviceBatteryTag(BluetoothDevice d) {
        int level = -1;
        String mac = d.getAddress();
        if (mac != null && !mac.isEmpty()) {
            String[] variants = new String[] { mac.toUpperCase(), mac.toLowerCase() };
            for (String m : variants) {
                File capFile = new File("/sys/class/power_supply/hid-" + m + "-battery/capacity");
                if (capFile.exists() && capFile.canRead()) {
                    BufferedReader br = null;
                    try {
                        br = new BufferedReader(new FileReader(capFile));
                        String line = br.readLine();
                        if (line != null) {
                            int parsed = Integer.parseInt(line.trim());
                            if (parsed >= 0 && parsed <= 100) {
                                level = parsed;
                                break;
                            }
                        }
                    } catch (Throwable ignored) {
                    } finally {
                        if (br != null) { try { br.close(); } catch (Throwable ignored) {} }
                    }
                }
            }
        }
        if (level < 0) {
            try {
                Method m = BluetoothDevice.class.getMethod("getBatteryLevel");
                Object res = m.invoke(d);
                if (res instanceof Integer) {
                    int parsed = (Integer) res;
                    if (parsed >= 0 && parsed <= 100) level = parsed;
                }
            } catch (Throwable ignored) {}
        }
        if (level < 0) return "";
        if (level <= 20) return String.format("  [BAT: %d%% LOW]", level);
        return String.format("  [BAT: %d%%]", level);
    }

    private static void printDeviceTable() {
        int classicCount = 0;
        for (DiscoveredDevice d : devices) if (d.fromClassic) classicCount++;
        System.out.println("\n======================================================================");
        System.out.printf("  TARAK BLUETOOTH DISCOVERY  (Classic BR/EDR hits: %d | Total: %d)\n", classicCount, devices.size());
        System.out.println("======================================================================");
        if (devices.isEmpty()) {
            System.out.println("  (No devices discovered in this pass)");
            System.out.println("======================================================================");
            return;
        }
        int currentCategory = 0;
        int index = 1;
        for (DiscoveredDevice d : devices) {
            if (d.category != currentCategory) {
                currentCategory = d.category;
                if (currentCategory == 1) System.out.println("\n[AUDIO (HEADPHONES / SPEAKERS)]");
                else if (currentCategory == 2) System.out.println("\n[INPUT / GAMEPADS / ACCESSORIES]");
                else System.out.println("\n[UNNAMED]");
            }
            System.out.printf("  %2d)  %4d dBm   %-17s  [%-8s | %-10s]  \"%s\"\n",
                index++, d.rssi, d.device.getAddress(), d.transportLabel, d.type, d.name);
        }
        System.out.println("======================================================================");
    }

    private static void removeBondPolling(BluetoothDevice dev) throws Exception {
        if (dev.getBondState() == BluetoothDevice.BOND_NONE) {
            System.out.println("[*] Device " + dev.getAddress() + " is not currently bonded.");
            return;
        }
        System.out.println("[+] Removing existing bond for " + dev.getAddress() + "...");
        Method m = dev.getClass().getMethod("removeBond");
        m.invoke(dev);

        long start = System.currentTimeMillis();
        while (dev.getBondState() != BluetoothDevice.BOND_NONE && (System.currentTimeMillis() - start < 5000)) {
            Thread.sleep(200);
        }
        System.out.println("[+] Bond state is now: " + dev.getBondState());
    }

    private static void pairAndConnectDevice(DiscoveredDevice target) throws Exception {
        BluetoothDevice dev = target.device;
        if (dev.getBondState() == BluetoothDevice.BOND_BONDED) {
            System.out.println("[*] Existing bond detected for " + dev.getAddress() + ". Purging before fresh pair...");
            removeBondPolling(dev);
            Thread.sleep(500);
        }

        int devType = dev.getType();
        int transport;
        if (target.fromClassic || devType == BluetoothDevice.DEVICE_TYPE_CLASSIC) {
            transport = 1; // TRANSPORT_BREDR
        } else if (devType == BluetoothDevice.DEVICE_TYPE_DUAL && ("AUDIO".equals(target.type) || "GAMEPAD".equals(target.type))) {
            transport = 1; // TRANSPORT_BREDR
        } else if (devType == BluetoothDevice.DEVICE_TYPE_LE) {
            transport = 2; // TRANSPORT_LE
        } else {
            transport = 0; // TRANSPORT_AUTO
        }

        activeBondMac = dev.getAddress();
        try {
            System.out.println("\n[+] Initiating bond with " + dev.getAddress() + " (\"" + target.name + "\", transport=" + transport + ")...");

            boolean initiated = invokeCreateBond(dev, transport);
            if (!initiated && transport == 1) {
                System.out.println("[*] TRANSPORT_BREDR returned false; retrying with TRANSPORT_AUTO (0)...");
                initiated = invokeCreateBond(dev, 0);
            }
            if (!initiated) {
                System.out.println("[!] createBond() returned false.");
                return;
            }

            long start = System.currentTimeMillis();
            boolean sawBonding = false;
            boolean autoConfirmSent = false;
            int lastState = dev.getBondState();

            while (System.currentTimeMillis() - start < 30000) {
                int state = dev.getBondState();
                if (state != lastState) {
                    System.out.println("[*] Bond state transition: " + lastState + " -> " + state);
                    lastState = state;
                }
                if (state == BluetoothDevice.BOND_BONDING) {
                    sawBonding = true;
                    if (!autoConfirmSent && (System.currentTimeMillis() - start > 2500)) {
                        setPairingConfirmation(dev, true);
                        autoConfirmSent = true;
                    }
                } else if (state == BluetoothDevice.BOND_BONDED) {
                    System.out.println("[+] Cryptographic bond complete in " + (System.currentTimeMillis() - start) + "ms!");
                    connectAllProfilesForDevice(dev, target.majorClass == 0x0400);
                    return;
                } else if (sawBonding && state == BluetoothDevice.BOND_NONE) {
                    System.out.println("[!] Peripheral rejected or dropped the bond handshake.");
                    return;
                }
                Thread.sleep(200);
            }
            System.out.println("[!] Bonding timed out after 30s.");
        } finally {
            activeBondMac = null;
        }
    }

    private static void connectAllProfilesForDevice(BluetoothDevice dev, boolean preferAudio) throws Exception {
        System.out.println("[+] Running SDP/GATT UUID discovery and attaching profiles for " + dev.getAddress() + "...");
        dev.fetchUuidsWithSdp();
        Thread.sleep(1500);

        if (hidHostBinderProxy == null || a2dpBinderProxy == null || !isBinderAliveSafe(hidHostRawBinder) || !isBinderAliveSafe(a2dpRawBinder)) {
            initProfileBindersViaPeek();
        }

        boolean a2dpDispatched = false;
        boolean hidDispatched = false;
        if (preferAudio) {
            a2dpDispatched = enableAndConnectProfile(a2dpBinderProxy, dev, "A2DP (Audio)");
            hidDispatched = enableAndConnectProfile(hidHostBinderProxy, dev, "HidHost (Input)");
        } else {
            hidDispatched = enableAndConnectProfile(hidHostBinderProxy, dev, "HidHost (Input)");
            a2dpDispatched = enableAndConnectProfile(a2dpBinderProxy, dev, "A2DP (Audio)");
        }
        boolean hfpDispatched = enableAndConnectProfile(headsetBinderProxy, dev, "HFP (Headset)");

        if (!hidDispatched && !a2dpDispatched && !hfpDispatched) {
            System.out.println("[!] Warning: No profile binder accepted connect() for " + dev.getAddress());
        }

        long start = System.currentTimeMillis();
        while (System.currentTimeMillis() - start < 10000) {
            int hidState = getProfileConnectionState(hidHostBinderProxy, dev);
            int a2dpState = getProfileConnectionState(a2dpBinderProxy, dev);
            if (a2dpState == 2) {
                System.out.println("\n[SUCCESS] A2dpService STATE_CONNECTED (2) confirmed for " + dev.getAddress() + "!");
                return;
            }
            if (hidState == 2 && !preferAudio) {
                System.out.println("\n[SUCCESS] HidHostService STATE_CONNECTED (2) confirmed for " + dev.getAddress() + "!");
                System.out.println("          Input driver (/dev/uhid) is now attached.");
                return;
            }
            Thread.sleep(400);
        }

        System.out.println("\n[*] Profile states after 10s: HID=" + getProfileConnectionState(hidHostBinderProxy, dev)
                + ", A2DP=" + getProfileConnectionState(a2dpBinderProxy, dev)
                + ", ACL=" + isAclConnected(dev));
    }

    private static boolean enableAndConnectProfile(Object proxy, BluetoothDevice dev, String label) {
        if (proxy == null) return false;
        try {
            for (Method m : proxy.getClass().getMethods()) {
                if ((m.getName().equals("setConnectionPolicy") || m.getName().equals("setPriority"))
                        && m.getParameterCount() == 2) {
                    try { m.invoke(proxy, dev, 100); } catch (Throwable ignored) {}
                }
            }
            Method connectMethod = proxy.getClass().getMethod("connect", BluetoothDevice.class);
            boolean ok = (Boolean) connectMethod.invoke(proxy, dev);
            System.out.println("    -> " + label + ".connect(" + dev.getAddress() + ") returned: " + ok);
            return ok;
        } catch (Throwable t) {
            System.out.println("    -> " + label + " connect error: " + t.getMessage());
            return false;
        }
    }

    private static int getProfileConnectionState(Object proxy, BluetoothDevice dev) {
        if (proxy == null) return 0;
        try {
            Method m = proxy.getClass().getMethod("getConnectionState", BluetoothDevice.class);
            return (Integer) m.invoke(proxy, dev);
        } catch (Throwable t) {
            return 0;
        }
    }

    private static boolean isAclConnected(BluetoothDevice dev) {
        try {
            Method m = dev.getClass().getMethod("isConnected");
            return (Boolean) m.invoke(dev);
        } catch (Throwable t) {
            return false;
        }
    }

    private static boolean invokeCreateBond(BluetoothDevice dev, int transport) {
        try {
            if (transport != 0) {
                Method m = dev.getClass().getMethod("createBond", int.class);
                return (Boolean) m.invoke(dev, transport);
            }
        } catch (Exception ignored) {}
        return dev.createBond();
    }

    private static void setPairingConfirmation(BluetoothDevice dev, boolean confirm) {
        try {
            Method m = dev.getClass().getMethod("setPairingConfirmation", boolean.class);
            m.invoke(dev, confirm);
        } catch (Throwable ignored) {}
    }
}
