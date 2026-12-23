#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
R8_JAR="${R8_JAR:-$SCRIPT_DIR/../r8.jar}"
TMP="/tmp/tarak_bt_helper_build"

echo "[+] 1. Generating Android compile stubs for TarakBtHelper..."
rm -rf "$TMP"
mkdir -p "$TMP/stubs/android/app" "$TMP/stubs/android/os" \
         "$TMP/stubs/android/content" "$TMP/stubs/android/bluetooth" \
         "$TMP/stub_cls" "$TMP/app_cls" "$TMP/apk"

cat << 'EOF' > "$TMP/stubs/android/os/Parcelable.java"
package android.os;
public interface Parcelable {}
EOF
cat << 'EOF' > "$TMP/stubs/android/os/IBinder.java"
package android.os;
public interface IBinder {}
EOF
cat << 'EOF' > "$TMP/stubs/android/os/Bundle.java"
package android.os;
public final class Bundle {
    public Bundle() {}
    public void putString(String key, String value) {}
    public String getString(String key) { return null; }
    public void putBinder(String key, IBinder value) {}
    public IBinder getBinder(String key) { return null; }
}
EOF
cat << 'EOF' > "$TMP/stubs/android/content/ComponentName.java"
package android.content;
public final class ComponentName implements android.os.Parcelable {}
EOF
cat << 'EOF' > "$TMP/stubs/android/content/ServiceConnection.java"
package android.content;
import android.os.IBinder;
public interface ServiceConnection {
    void onServiceConnected(ComponentName name, IBinder service);
    void onServiceDisconnected(ComponentName name);
}
EOF
cat << 'EOF' > "$TMP/stubs/android/content/Intent.java"
package android.content;
public class Intent {
    public Intent() {}
    public Intent(String action) {}
    public Intent setClassName(String pkg, String cls) { return this; }
    public String getAction() { return null; }
    public <T extends android.os.Parcelable> T getParcelableExtra(String name) { return null; }
    public short getShortExtra(String name, short defaultValue) { return 0; }
    public String getStringExtra(String name) { return null; }
}
EOF
cat << 'EOF' > "$TMP/stubs/android/content/IntentFilter.java"
package android.content;
public class IntentFilter {
    public IntentFilter() {}
    public void addAction(String action) {}
}
EOF
cat << 'EOF' > "$TMP/stubs/android/content/BroadcastReceiver.java"
package android.content;
public abstract class BroadcastReceiver {
    public abstract void onReceive(Context context, Intent intent);
}
EOF
cat << 'EOF' > "$TMP/stubs/android/content/Context.java"
package android.content;
public abstract class Context {
    public abstract Intent registerReceiver(BroadcastReceiver r, IntentFilter f);
    public abstract void unregisterReceiver(BroadcastReceiver r);
    public abstract boolean bindService(Intent service, ServiceConnection conn, int flags);
}
EOF
cat << 'EOF' > "$TMP/stubs/android/app/Instrumentation.java"
package android.app;
import android.content.Context;
import android.os.Bundle;
public class Instrumentation {
    public void onCreate(Bundle arguments) {}
    public void onStart() {}
    public void start() {}
    public Context getTargetContext() { return null; }
    public void sendStatus(int resultCode, Bundle results) {}
    public void finish(int resultCode, Bundle results) {}
}
EOF
cat << 'EOF' > "$TMP/stubs/android/bluetooth/BluetoothClass.java"
package android.bluetooth;
public class BluetoothClass implements android.os.Parcelable {
    public int getDeviceClass() { return 0; }
    public int getMajorDeviceClass() { return 0; }
}
EOF
cat << 'EOF' > "$TMP/stubs/android/bluetooth/BluetoothDevice.java"
package android.bluetooth;
public class BluetoothDevice implements android.os.Parcelable {
    public static final String ACTION_FOUND = "android.bluetooth.device.action.FOUND";
    public static final String ACTION_NAME_CHANGED = "android.bluetooth.device.action.NAME_CHANGED";
    public static final String EXTRA_DEVICE = "android.bluetooth.device.extra.DEVICE";
    public static final String EXTRA_RSSI = "android.bluetooth.device.extra.RSSI";
    public static final String EXTRA_CLASS = "android.bluetooth.device.extra.CLASS";
    public String getName() { return null; }
    public String getAddress() { return null; }
    public int getType() { return 0; }
    public BluetoothClass getBluetoothClass() { return null; }
}
EOF
cat << 'EOF' > "$TMP/stubs/android/bluetooth/BluetoothAdapter.java"
package android.bluetooth;
public class BluetoothAdapter {
    public static final String ACTION_DISCOVERY_FINISHED = "android.bluetooth.adapter.action.DISCOVERY_FINISHED";
    public static BluetoothAdapter getDefaultAdapter() { return null; }
    public boolean isEnabled() { return true; }
    public boolean startDiscovery() { return true; }
    public boolean cancelDiscovery() { return true; }
    public boolean isDiscovering() { return false; }
}
EOF

echo "[+] 2. Compiling BtScanRunner.java & dexing with D8..."
javac -d "$TMP/stub_cls" $(find "$TMP/stubs" -name "*.java")
jar cf "$TMP/stubs.jar" -C "$TMP/stub_cls" .
javac -cp "$TMP/stubs.jar" -d "$TMP/app_cls" "$SCRIPT_DIR/BtScanRunner.java"

java -cp "$R8_JAR" com.android.tools.r8.D8 \
  --min-api 26 \
  --lib "$TMP/stubs.jar" \
  --output "$TMP/apk" \
  "$TMP/app_cls/com/tarak/bt/"*.class

echo "[+] 3. Packaging & signing TarakBtHelper.apk..."
python3 "$SCRIPT_DIR/build_manifest.py" "$TMP/apk/AndroidManifest.xml"
python3 - << PYEOF
import zipfile
with zipfile.ZipFile("$TMP/TarakBtHelper_unsigned.apk", "w", zipfile.ZIP_DEFLATED) as z:
    z.write("$TMP/apk/AndroidManifest.xml", "AndroidManifest.xml")
    z.write("$TMP/apk/classes.dex", "classes.dex")
PYEOF

KS="${TARAK_BT_KEYSTORE:-$HOME/Downloads/tarak_keys_PRIVATE/tarak_bt.keystore}"
[ -d "$(dirname "$KS")" ] || { mkdir -p "$(dirname "$KS")" && chmod 0700 "$(dirname "$KS")"; }
if [ ! -f "$KS" ]; then
    keytool -genkeypair -v -keystore "$KS" -storepass tarakbt123 -keypass tarakbt123 \
      -alias tarakbt -keyalg RSA -keysize 2048 -validity 10000 \
      -dname "CN=TarakBT, OU=Tarak, O=Local, L=Local, S=FL, C=US" >/dev/null 2>&1
fi

cp "$TMP/TarakBtHelper_unsigned.apk" "$SCRIPT_DIR/TarakBtHelper.apk"
jarsigner -keystore "$KS" -storepass tarakbt123 -keypass tarakbt123 \
  -sigalg SHA256withRSA -digestalg SHA-256 "$SCRIPT_DIR/TarakBtHelper.apk" tarakbt >/dev/null
rm -rf "$TMP"

if [ "${1:-}" != "--build-only" ]; then
    echo "[+] 4. Deploying TarakBtHelper.apk to Fire Stick module & installing..."
    adb push "$SCRIPT_DIR/TarakBtHelper.apk" /data/local/tmp/TarakBtHelper.apk >/dev/null
    adb shell "su -c '
        cp /data/local/tmp/TarakBtHelper.apk /data/adb/modules/tarak/TarakBtHelper.apk
        chmod 644 /data/adb/modules/tarak/TarakBtHelper.apk
        chmod 644 /data/local/tmp/TarakBtHelper.apk
        pm install -r -g /data/local/tmp/TarakBtHelper.apk
        rm -f /data/local/tmp/TarakBtHelper.apk
    '"
fi
ls -lh "$SCRIPT_DIR/TarakBtHelper.apk"
