#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
R8_JAR="$(cd "$DIR/.." && pwd)/r8.jar"
WORK="/tmp/tarak_vizzini_stub_build"
OUT_APK="$DIR/TarakVizziniStub.apk"
KEYSTORE="${TARAK_KEYSTORE:-$HOME/Downloads/tarak_keys_PRIVATE/tarak_stub.jks}"

rm -rf "$WORK"
mkdir -p "$WORK/stubs/android/app" \
         "$WORK/stubs/android/content/pm" \
         "$WORK/stubs/android/database" \
         "$WORK/stubs/android/net" \
         "$WORK/stubs/android/os" \
         "$WORK/stubs/org/json" \
         "$WORK/cls" "$WORK/dex"

cat << 'JAVA' > "$WORK/stubs/android/net/Uri.java"
package android.net;
public abstract class Uri {
    public String getScheme() { return null; }
    public String getQueryParameter(String key) { return null; }
}
JAVA
cat << 'JAVA' > "$WORK/stubs/android/database/Cursor.java"
package android.database;
public interface Cursor {}
JAVA
cat << 'JAVA' > "$WORK/stubs/android/content/ContentValues.java"
package android.content;
public final class ContentValues {}
JAVA
cat << 'JAVA' > "$WORK/stubs/android/content/ContentProvider.java"
package android.content;
import android.database.Cursor;
import android.net.Uri;
public abstract class ContentProvider {
    public abstract boolean onCreate();
    public abstract Cursor query(Uri uri, String[] proj, String sel, String[] args, String sort);
    public abstract String getType(Uri uri);
    public abstract Uri insert(Uri uri, ContentValues values);
    public abstract int delete(Uri uri, String sel, String[] args);
    public abstract int update(Uri uri, ContentValues values, String sel, String[] args);
}
JAVA
cat << 'JAVA' > "$WORK/stubs/android/os/Bundle.java"
package android.os;
public final class Bundle {}
JAVA
cat << 'JAVA' > "$WORK/stubs/android/content/Intent.java"
package android.content;
import android.net.Uri;
public class Intent {
    public static final int FLAG_ACTIVITY_NEW_TASK         = 0x10000000;
    public static final int FLAG_ACTIVITY_CLEAR_TOP        = 0x04000000;
    public static final int FLAG_ACTIVITY_REORDER_TO_FRONT = 0x00020000;
    public Intent() {}
    public String getAction() { return null; }
    public Uri getData() { return null; }
    public Intent setClassName(String pkg, String cls) { return this; }
    public Intent addFlags(int flags) { return this; }
}
JAVA
cat << 'JAVA' > "$WORK/stubs/android/content/pm/PackageManager.java"
package android.content.pm;
import android.content.Intent;
public abstract class PackageManager {
    public abstract Intent getLeanbackLaunchIntentForPackage(String packageName);
    public abstract Intent getLaunchIntentForPackage(String packageName);
}
JAVA
cat << 'JAVA' > "$WORK/stubs/android/app/Activity.java"
package android.app;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Bundle;
public class Activity {
    protected void onCreate(Bundle savedInstanceState) {}
    public Intent getIntent() { return null; }
    public PackageManager getPackageManager() { return null; }
    public void startActivity(Intent intent) {}
    public void finish() {}
    public void overridePendingTransition(int enterAnim, int exitAnim) {}
}
JAVA
cat << 'JAVA' > "$WORK/stubs/org/json/JSONObject.java"
package org.json;
public class JSONObject {
    public JSONObject() {}
    public JSONObject(String json) {}
    public String optString(String name, String fallback) { return fallback; }
    public int optInt(String name, int fallback) { return fallback; }
}
JAVA

echo "[*] Compiling StubProvider & RecentsTrampolineActivity (v5)..."
javac --release 8 -Xlint:-options -d "$WORK/cls" \
    "$WORK"/stubs/android/*/*.java \
    "$WORK"/stubs/android/content/pm/*.java \
    "$WORK"/stubs/org/json/*.java \
    "$DIR/StubProvider.java" \
    "$DIR/RecentsTrampolineActivity.java"

echo "[*] Dexing with D8 ($R8_JAR)..."
java -cp "$R8_JAR" com.android.tools.r8.D8 \
    --min-api 24 --output "$WORK/dex" \
    "$WORK/cls/com/tarak/vizzinistub/StubProvider.class" \
    "$WORK/cls/com/tarak/vizzinistub/RecentsTrampolineActivity.class"

rm -f "$OUT_APK"
python3 "$DIR/build_manifest.py" "$WORK/dex/classes.dex" "$OUT_APK"

if [ ! -f "$KEYSTORE" ]; then
    mkdir -p "$(dirname "$KEYSTORE")" && chmod 0700 "$(dirname "$KEYSTORE")"
    echo "[*] Generating persistent local signing key ($KEYSTORE)..."
    keytool -genkeypair -keystore "$KEYSTORE" -alias tarak \
        -keyalg RSA -keysize 2048 -validity 10000 \
        -storepass tarakstub -keypass tarakstub -dname "CN=Tarak,O=Local,C=US" 2>/dev/null
    chmod 0600 "$KEYSTORE"
fi

jarsigner -sigalg SHA256withRSA -digestalg SHA-256 \
    -keystore "$KEYSTORE" -storepass tarakstub -keypass tarakstub \
    "$OUT_APK" tarak >/dev/null
jarsigner -verify "$OUT_APK" >/dev/null
ls -lh "$OUT_APK"

ADB=(adb)
if [ -n "${ADB_SERIAL:-}" ]; then
    ADB=(adb -s "$ADB_SERIAL")
else
    ONLINE_DEVS=$(adb devices | awk 'NR>1 && $2=="device"{print $1}')
    if [ "$(echo "$ONLINE_DEVS" | wc -w)" -gt 1 ]; then
        FIRST_DEV=$(echo "$ONLINE_DEVS" | head -n 1)
        echo "[*] Multiple ADB devices detected; targeting $FIRST_DEV (set ADB_SERIAL=... to override)"
        ADB=(adb -s "$FIRST_DEV")
    fi
fi

echo "[*] Deploying priv-app, permissions XML, & default tarak_buttons.json..."
"${ADB[@]}" push "$OUT_APK" /data/local/tmp/TarakVizziniStub.apk >/dev/null
"${ADB[@]}" push "$DIR/tarak_buttons.json" /data/local/tmp/tarak_buttons.json >/dev/null
"${ADB[@]}" shell "su -c '
mkdir -p /data/adb/modules/tarak/system/priv-app/TarakVizziniStub \
         /data/adb/modules/tarak/system/etc/permissions
cp /data/local/tmp/TarakVizziniStub.apk /data/adb/modules/tarak/system/priv-app/TarakVizziniStub/TarakVizziniStub.apk
cp /data/local/tmp/tarak_buttons.json /data/adb/modules/tarak/system/etc/tarak_buttons.json
[ -f /sdcard/tarak_buttons.json ] || cp /data/local/tmp/tarak_buttons.json /sdcard/tarak_buttons.json
rm -f /data/local/tmp/TarakVizziniStub.apk /data/local/tmp/tarak_buttons.json

cat << \"XML\" > /data/adb/modules/tarak/system/etc/permissions/privapp-permissions-tarak.xml
<?xml version=\"1.0\" encoding=\"utf-8\"?>
<permissions>
    <privapp-permissions package=\"com.tarak.vizzinistub\">
        <permission name=\"com.amazon.tv.settings.permission.VIEW_SETTINGS_SEARCH\" />
        <permission name=\"com.amazon.tv.permission.LAUNCHER_SETTINGS\" />
    </privapp-permissions>
</permissions>
XML

chmod 0755 /data/adb/modules/tarak/system/priv-app /data/adb/modules/tarak/system/priv-app/TarakVizziniStub /data/adb/modules/tarak/system/etc/permissions
chmod 0644 /data/adb/modules/tarak/system/priv-app/TarakVizziniStub/TarakVizziniStub.apk \
           /data/adb/modules/tarak/system/etc/tarak_buttons.json \
           /data/adb/modules/tarak/system/etc/permissions/privapp-permissions-tarak.xml
chown -R 0:0 /data/adb/modules/tarak/system/priv-app /data/adb/modules/tarak/system/etc/permissions /data/adb/modules/tarak/system/etc/tarak_buttons.json

# Disable Amazon dummy Settings handler so android.settings.SETTINGS routes directly to TarakVizziniStub
pm disable com.amazon.tv.settings.v2/com.amazon.tv.settings.v2.compliance.CTSDummySettingsHandler 2>/dev/null || true
rm -rf /data/system/package_cache/*/TarakVizziniStub* 2>/dev/null || true
touch /data/adb/modules/tarak/system/priv-app/TarakVizziniStub

echo \"=== PRE-REBOOT SANITY CHECK ===\"
ls -la /data/adb/modules/tarak/system/priv-app/TarakVizziniStub/TarakVizziniStub.apk \
       /data/adb/modules/tarak/system/etc/tarak_buttons.json \
       /data/adb/modules/tarak/system/etc/permissions/privapp-permissions-tarak.xml \
       /sdcard/tarak_buttons.json
cat /data/adb/modules/tarak/system/etc/permissions/privapp-permissions-tarak.xml
'"
