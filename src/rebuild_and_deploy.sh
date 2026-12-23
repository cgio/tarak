#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
R8_JAR="$SCRIPT_DIR/r8.jar"
[ ! -f "$R8_JAR" ] && R8_JAR="$HOME/Downloads/r8.jar"
[ ! -f "$R8_JAR" ] && R8_JAR="/tmp/r8.jar"

echo "[+] 1. Generating Android API 30 compile stubs (BT + BLE + Wi-Fi)..."
rm -rf /tmp/stubs /tmp/stub_classes /tmp/build /tmp/android-stubs.jar
mkdir -p /tmp/stubs/android/os /tmp/stubs/android/content /tmp/stubs/android/bluetooth/le /tmp/stubs/android/net/wifi /tmp/stub_classes /tmp/build

cat << 'SUB_EOF' > /tmp/stubs/android/os/Parcelable.java
package android.os;
public interface Parcelable {}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/os/ParcelUuid.java
package android.os;
public class ParcelUuid implements Parcelable {}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/os/Looper.java
package android.os;
public class Looper {
    public static void prepare() {}
    public static void prepareMainLooper() {}
    public static Looper myLooper() { return null; }
    public static Looper getMainLooper() { return null; }
    public static void loop() {}
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/os/Handler.java
package android.os;
public class Handler {
    public Handler(Looper l) {}
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/os/HandlerThread.java
package android.os;
public class HandlerThread extends Thread {
    public HandlerThread(String name) {}
    public Looper getLooper() { return null; }
    public boolean quitSafely() { return true; }
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/content/Context.java
package android.content;
public abstract class Context {
    public static final String BLUETOOTH_SERVICE = "bluetooth";
    public static final String WIFI_SERVICE = "wifi";
    public abstract Object getSystemService(String name);
    public abstract Intent registerReceiver(BroadcastReceiver r, IntentFilter f, String p, android.os.Handler h);
    public abstract void unregisterReceiver(BroadcastReceiver r);
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/content/BroadcastReceiver.java
package android.content;
public abstract class BroadcastReceiver {
    public abstract void onReceive(Context context, Intent intent);
    public final void abortBroadcast() {}
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/content/Intent.java
package android.content;
public class Intent {
    public Intent() {}
    public Intent(String action) {}
    public String getAction() { return null; }
    public <T extends android.os.Parcelable> T getParcelableExtra(String name) { return null; }
    public short getShortExtra(String name, short defaultValue) { return 0; }
    public int getIntExtra(String name, int defaultValue) { return 0; }
    public String getStringExtra(String name) { return null; }
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/content/IntentFilter.java
package android.content;
public class IntentFilter {
    public IntentFilter() {}
    public IntentFilter(String action) {}
    public IntentFilter(IntentFilter o) {}
    public void addAction(String action) {}
    public final void setPriority(int priority) {}
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/bluetooth/BluetoothClass.java
package android.bluetooth;
public class BluetoothClass implements android.os.Parcelable {
    public int getDeviceClass() { return 0; }
    public int getMajorDeviceClass() { return 0; }
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/bluetooth/BluetoothDevice.java
package android.bluetooth;
public class BluetoothDevice implements android.os.Parcelable {
    public static final String ACTION_FOUND = "android.bluetooth.device.action.FOUND";
    public static final String EXTRA_DEVICE = "android.bluetooth.device.extra.DEVICE";
    public static final String EXTRA_RSSI = "android.bluetooth.device.extra.RSSI";
    public static final String EXTRA_CLASS = "android.bluetooth.device.extra.CLASS";
    public static final String ACTION_PAIRING_REQUEST = "android.bluetooth.device.action.PAIRING_REQUEST";
    public static final String ACTION_BOND_STATE_CHANGED = "android.bluetooth.device.action.BOND_STATE_CHANGED";
    public static final String ACTION_UUID = "android.bluetooth.device.action.UUID";
    public static final String EXTRA_BOND_STATE = "android.bluetooth.device.extra.BOND_STATE";
    public static final int BOND_NONE = 10;
    public static final int BOND_BONDING = 11;
    public static final int BOND_BONDED = 12;
    public static final int DEVICE_TYPE_UNKNOWN = 0;
    public static final int DEVICE_TYPE_CLASSIC = 1;
    public static final int DEVICE_TYPE_LE = 2;
    public static final int DEVICE_TYPE_DUAL = 3;

    public String getName() { return null; }
    public String getAddress() { return null; }
    public int getType() { return 0; }
    public int getBondState() { return 10; }
    public BluetoothClass getBluetoothClass() { return null; }
    public boolean createBond() { return true; }
    public boolean fetchUuidsWithSdp() { return true; }
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/bluetooth/le/ScanRecord.java
package android.bluetooth.le;
public final class ScanRecord {
    public String getDeviceName() { return null; }
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/bluetooth/le/ScanResult.java
package android.bluetooth.le;
import android.bluetooth.BluetoothDevice;
public final class ScanResult implements android.os.Parcelable {
    public BluetoothDevice getDevice() { return null; }
    public int getRssi() { return 0; }
    public ScanRecord getScanRecord() { return null; }
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/bluetooth/le/ScanFilter.java
package android.bluetooth.le;
public final class ScanFilter implements android.os.Parcelable {}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/bluetooth/le/ScanSettings.java
package android.bluetooth.le;
public final class ScanSettings implements android.os.Parcelable {
    public static final int SCAN_MODE_LOW_LATENCY = 2;
    public static final class Builder {
        public Builder() {}
        public Builder setScanMode(int scanMode) { return this; }
        public ScanSettings build() { return null; }
    }
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/bluetooth/le/ScanCallback.java
package android.bluetooth.le;
import java.util.List;
public abstract class ScanCallback {
    public void onScanResult(int callbackType, ScanResult result) {}
    public void onBatchScanResults(List<ScanResult> results) {}
    public void onScanFailed(int errorCode) {}
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/bluetooth/le/BluetoothLeScanner.java
package android.bluetooth.le;
import java.util.List;
public final class BluetoothLeScanner {
    public void startScan(ScanCallback callback) {}
    public void startScan(List<ScanFilter> filters, ScanSettings settings, ScanCallback callback) {}
    public void stopScan(ScanCallback callback) {}
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/bluetooth/BluetoothAdapter.java
package android.bluetooth;
import java.util.Set;
import android.bluetooth.le.BluetoothLeScanner;
public class BluetoothAdapter {
    public static final String ACTION_DISCOVERY_FINISHED = "android.bluetooth.adapter.action.DISCOVERY_FINISHED";
    public static BluetoothAdapter getDefaultAdapter() { return null; }
    public boolean isEnabled() { return true; }
    public boolean enable() { return true; }
    public boolean startDiscovery() { return true; }
    public boolean cancelDiscovery() { return true; }
    public boolean isDiscovering() { return false; }
    public Set<BluetoothDevice> getBondedDevices() { return null; }
    public BluetoothDevice getRemoteDevice(String address) { return null; }
    public BluetoothLeScanner getBluetoothLeScanner() { return null; }
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/net/wifi/ScanResult.java
package android.net.wifi;
public class ScanResult implements android.os.Parcelable {
    public String SSID;
    public String BSSID;
    public String capabilities;
    public int level;
    public int frequency;
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/net/wifi/WifiManager.java
package android.net.wifi;
import java.util.List;
public class WifiManager {
    public boolean startScan() { return true; }
    public List<ScanResult> getScanResults() { return null; }
    public boolean disconnect() { return true; }
    public boolean enableNetwork(int netId, boolean attemptConnect) { return true; }
    public boolean reconnect() { return true; }
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/os/IBinder.java
package android.os;
public interface IBinder {
    boolean isBinderAlive();
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/os/Binder.java
package android.os;
public class Binder implements IBinder {
    public boolean isBinderAlive() { return true; }
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/content/ComponentName.java
package android.content;
public final class ComponentName implements android.os.Parcelable {
    public ComponentName(String pkg, String cls) {}
    public String getClassName() { return null; }
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/bluetooth/IBluetoothProfileServiceConnection.java
package android.bluetooth;
import android.content.ComponentName;
import android.os.IBinder;
public interface IBluetoothProfileServiceConnection {
    void onServiceConnected(ComponentName comp, IBinder service);
    void onServiceDisconnected(ComponentName comp);
    public abstract static class Stub extends android.os.Binder implements IBluetoothProfileServiceConnection {
        public Stub() {}
    }
}
SUB_EOF

mkdir -p /tmp/stubs/android/app
cat << 'SUB_EOF' > /tmp/stubs/android/os/Bundle.java
package android.os;
public final class Bundle implements Parcelable {
    public Bundle() {}
    public void putString(String key, String value) {}
    public String getString(String key) { return null; }
    public void putBinder(String key, IBinder value) {}
    public IBinder getBinder(String key) { return null; }
}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/app/IUiAutomationConnection.java
package android.app;
public interface IUiAutomationConnection {}
SUB_EOF

cat << 'SUB_EOF' > /tmp/stubs/android/app/IInstrumentationWatcher.java
package android.app;
import android.content.ComponentName;
import android.os.Bundle;
public interface IInstrumentationWatcher {
    void instrumentationStatus(ComponentName name, int resultCode, Bundle results);
    void instrumentationFinished(ComponentName name, int resultCode, Bundle results);
    public abstract static class Stub extends android.os.Binder implements IInstrumentationWatcher {
        public Stub() {}
    }
}
SUB_EOF

echo "[+] 2. Compiling stubs..."
javac -d /tmp/stub_classes $(find /tmp/stubs -name "*.java")
jar cf /tmp/android-stubs.jar -C /tmp/stub_classes .

echo "[+] 3. Compiling BluetoothPairTool.java & WifiTool.java from $SCRIPT_DIR..."
javac -cp /tmp/android-stubs.jar -d /tmp/build "$SCRIPT_DIR/BluetoothPairTool.java" "$SCRIPT_DIR/WifiTool.java"

echo "[+] 4. Dexing into Dalvik bytecode..."
java -cp "$R8_JAR" com.android.tools.r8.D8 \
  --min-api 30 \
  --lib /tmp/android-stubs.jar \
  --output /tmp/ \
  /tmp/build/com/tarak/tools/*.class

(cd /tmp && jar cf "$SCRIPT_DIR/tarak.jar" classes.dex && rm -f classes.dex)

echo "[+] 5. Deploying to Fire Stick via ADB..."
adb push "$SCRIPT_DIR/tarak.jar" /data/local/tmp/tarak.jar >/dev/null
adb shell "su -c '
cp /data/local/tmp/tarak.jar /data/adb/modules/tarak/tarak.jar
chown 0:0 /data/adb/modules/tarak/tarak.jar
chmod 0644 /data/adb/modules/tarak/tarak.jar
rm -f /data/local/tmp/tarak.jar
'"

rm -rf /tmp/stubs /tmp/stub_classes /tmp/build /tmp/android-stubs.jar
echo "[+] DEPLOY COMPLETE: /data/adb/modules/tarak/tarak.jar"
ls -lh "$SCRIPT_DIR/tarak.jar"
