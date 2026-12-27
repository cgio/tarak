#!/usr/bin/env bash
set -euo pipefail

V25="$HOME/Downloads/tarak_release_v2.5"
STAGE="/tmp/tarak_v25_stage"
CAPTURE_GOLDEN="${CAPTURE_GOLDEN:-0}"
for arg in "$@"; do
    case "$arg" in
        --capture-golden) CAPTURE_GOLDEN=1 ;;
        *)
            echo "[!] Usage: $0 [--capture-golden]"
            exit 1
            ;;
    esac
done

echo "=== 1. PRE-FLIGHT PREREQUISITE & ELF HASH VERIFICATION ==="
for cmd in zip unzip sha256sum sh; do
    command -v "$cmd" >/dev/null || { echo "[!] Missing required command: $cmd"; exit 1; }
done

for req in \
    "$V25/Tarak-v2.5-FireOS8-TWRP.zip" \
    "$V25/src/post-fs-data.sh" \
    "$V25/src/service.sh" \
    "$V25/src/tk-ex" \
    "$V25/src/tk-kp" \
    "$V25/src/tk-fw" \
    "$V25/src/tk-wi" \
    "$V25/src/tk-bt" \
    "$V25/src/tk-pm" \
    "$V25/src/tarak.jar" \
    "$V25/src/vizzini_stub/tarak_buttons.json" \
    "$V25/src/vizzini_stub/TarakVizziniStub.apk" \
    "$V25/exfat_bin/mount.exfat-fuse" \
    "$V25/exfat_bin/mkfs.exfat" \
    "$V25/exfat_bin/fsck.exfat"; do
    [ -f "$req" ] || { echo "[!] Missing required input: $req"; exit 1; }
done

sh -n "$V25/src/post-fs-data.sh"
sh -n "$V25/src/service.sh"
sh -n "$V25/src/tk-kp"
sh -n "$V25/src/tk-ex"
sh -n "$V25/src/tk-wi"
sh -n "$V25/src/tk-fw"
sh -n "$V25/src/tk-bt"
sh -n "$V25/src/tk-pm"

sha256sum -c << EOH
f8ac754c368958ddb97dda3d567eeef97cc8b4fb7d8adfb6a24404453d3e15b7  $V25/exfat_bin/mount.exfat-fuse
48549c59c94edf19416e23e7d46dcd1f60b8af0641cd20b53edb2513e2410020  $V25/exfat_bin/mkfs.exfat
9349a9a99d847be77aeb6696855b5c0d738d4449a5cf595dffa7d38e6a0544b1  $V25/exfat_bin/fsck.exfat
EOH

echo ""
echo "=== 2. STAGE SELF-CONTAINED TWRP MODULE TREE FOR v2.5 ==="
rm -rf "$STAGE"
mkdir -p "$STAGE"
unzip -q "$V25/Tarak-v2.5-FireOS8-TWRP.zip" -d "$STAGE"

rm -f "$STAGE/system/bin/tk-net"
mkdir -p "$STAGE/bin"
cp "$V25/exfat_bin/mount.exfat-fuse" "$STAGE/bin/mount.exfat-fuse"
cp "$V25/exfat_bin/mkfs.exfat"       "$STAGE/bin/mkfs.exfat"
cp "$V25/exfat_bin/fsck.exfat"       "$STAGE/bin/fsck.exfat"
chmod 0755 "$STAGE/bin/"*

cp "$V25/src/post-fs-data.sh" "$STAGE/post-fs-data.sh"
cp "$V25/src/service.sh"      "$STAGE/service.sh"
cp "$V25/src/tarak.jar"       "$STAGE/tarak.jar"
cp "$V25/src/tk-ex"           "$STAGE/system/bin/tk-ex"
cp "$V25/src/tk-kp"           "$STAGE/system/bin/tk-kp"
cp "$V25/src/tk-fw"           "$STAGE/system/bin/tk-fw"
cp "$V25/src/tk-wi"           "$STAGE/system/bin/tk-wi"
cp "$V25/src/tk-bt"           "$STAGE/system/bin/tk-bt"
cp "$V25/src/tk-pm"           "$STAGE/system/bin/tk-pm"
mkdir -p "$STAGE/system/priv-app/TarakVizziniStub"
cp "$V25/src/vizzini_stub/TarakVizziniStub.apk" "$STAGE/system/priv-app/TarakVizziniStub/TarakVizziniStub.apk"
chmod 0644 "$STAGE/system/priv-app/TarakVizziniStub/TarakVizziniStub.apk"
cp "$V25/src/vizzini_stub/tarak_buttons.json" "$STAGE/system/etc/tarak_buttons.json"
chmod 0755 "$STAGE/post-fs-data.sh" "$STAGE/service.sh" "$STAGE/system/bin/"*
chmod 0644 "$STAGE/system/etc/tarak_buttons.json"

cat << 'EOP' > "$STAGE/module.prop"
id=tarak
name=Tarak
version=v2.5
versionCode=25
author=cgio
description=System-level Lab126/Amazon surveillance neutralization, daemon suppression, Direct Boot unlock, configurable remote hotkeys & zero-daemon chord screenshots (TarakVizziniStub v5), BLE-first Bluetooth + battery readout (tk-bt/TarakBtHelper), Wi-Fi/DNS/identity/mDNS manager (tk-wi), package/privilege/screensaver manager (tk-pm), static libfuse3 exFAT external USB toolkit (tk-ex), WebView/OTA sinkhole hardening, and on-demand endpoint firewall (tk-fw) for Fire OS 8.1.8.5 (AFTKRT).
EOP

cat << 'EOU' > "$STAGE/META-INF/com/google/android/update-binary"
#!/sbin/sh
OUTFD=$2
ZIPFILE="$3"

ui_print() {
    echo "ui_print $1" >&$OUTFD
    echo "ui_print" >&$OUTFD
}

ui_print "=========================================="
ui_print " Tarak v2.5 (Fire OS 8.1.8.5 / AFTKRT)"
ui_print "=========================================="

mount /data 2>/dev/null

MODPATH="/data/adb/modules/tarak"
PRESERVE="/tmp/tarak_preserve_$$"
rm -rf "$PRESERVE"
if [ -d "$MODPATH" ]; then
    mkdir -p "$PRESERVE"
    for pf in adbkey.pub tk_fw_rules.conf tk_ex_noboot tk_wi_powersave tk_wi_identity tk_wi_mdns_on tk_pm_timeout; do
        [ -f "$MODPATH/$pf" ] && cp -a "$MODPATH/$pf" "$PRESERVE/$pf"
    done
fi

ui_print "[+] Installing module to $MODPATH..."
rm -rf "$MODPATH"
mkdir -p "$MODPATH"

unzip -o "$ZIPFILE" -x 'META-INF/*' -d "$MODPATH" >&2

chown -R 0:0 "$MODPATH"
find "$MODPATH" -type d -exec chmod 0755 {} +
find "$MODPATH" -type f -exec chmod 0644 {} +
chmod 0755 "$MODPATH/post-fs-data.sh" "$MODPATH/service.sh" 2>/dev/null
chmod 0755 "$MODPATH/system/bin/"* 2>/dev/null
chmod 0755 "$MODPATH/bin/"* 2>/dev/null
ln -sf tk-wi "$MODPATH/system/bin/tk-net"
chcon -R u:object_r:system_file:s0 "$MODPATH/system" 2>/dev/null
rm -rf /data/system/package_cache/*/TarakVizziniStub* 2>/dev/null

if [ -d "$PRESERVE" ]; then
    ui_print "[+] Preserving existing Tarak runtime config across in-place update..."
    for pf in adbkey.pub tk_fw_rules.conf tk_ex_noboot tk_wi_powersave tk_wi_identity tk_wi_mdns_on tk_pm_timeout; do
        if [ -f "$PRESERVE/$pf" ]; then
            cp -a "$PRESERVE/$pf" "$MODPATH/$pf"
            chown 0:0 "$MODPATH/$pf"
            chmod 0644 "$MODPATH/$pf"
        fi
    done
    rm -rf "$PRESERVE"
fi

# Automatically ingest user's adbkey.pub if pushed to /tmp or /sdcard
for candidate in /tmp/adbkey.pub /sdcard/adbkey.pub /sdcard/Download/adbkey.pub /sdcard/Downloads/adbkey.pub; do
    if [ -f "$candidate" ]; then
        cp "$candidate" "$MODPATH/adbkey.pub"
        chmod 0644 "$MODPATH/adbkey.pub"
        break
    fi
done

if [ -f "$MODPATH/adbkey.pub" ]; then
    if [ -d /data/misc ]; then
        ui_print "[+] Pre-seeding workstation adbkey.pub into /data/misc/adb..."
        mkdir -p /data/misc/adb
        chown 1000:2000 /data/misc/adb
        chmod 2770 /data/misc/adb
        cp "$MODPATH/adbkey.pub" /data/misc/adb/adb_keys
        chown 1000:2000 /data/misc/adb/adb_keys
        chmod 0640 /data/misc/adb/adb_keys
        chcon u:object_r:adb_keys_file:s0 /data/misc/adb/adb_keys 2>/dev/null
    else
        ui_print "[+] Staged adbkey.pub in $MODPATH/adbkey.pub (clean FBE wipe)."
        ui_print "    service.sh will inject /data/misc/adb/adb_keys post-FBE on first boot."
    fi
else
    ui_print "[!] Note: No /tmp/adbkey.pub detected during install."
    ui_print "    Push adbkey.pub to /tmp and run:"
    ui_print "    adb shell /data/adb/modules/tarak/system/bin/tk-kp"
fi

ui_print "[+] Tarak v2.5 installation complete."
exit 0
EOU
chmod 0755 "$STAGE/META-INF/com/google/android/update-binary"
sh -n "$STAGE/META-INF/com/google/android/update-binary"

echo ""
echo "=== 3. PRIVACY & FBE-SAFETY ASSERTIONS ON PUBLIC ZIP STAGE ==="
for forbidden in adbkey.pub tk_fw_rules.conf tk_ex_noboot tk_wi_powersave tk_wi_identity tk_wi_mdns_on tk_pm_timeout; do
    [ ! -e "$STAGE/$forbidden" ] || { echo "[!] ABORT: Personal file found: $forbidden"; exit 1; }
done
grep -q 'supabase\.co' "$STAGE/system/etc/hosts" && { echo "[!] ABORT: Personal hosts entry found!"; exit 1; }
grep -q 'if \[ -d /data/misc \]' "$STAGE/META-INF/com/google/android/update-binary" || { echo "[!] ABORT: update-binary FBE guard missing"; exit 1; }
grep -q 'if \[ -d /data/misc \]' "$STAGE/post-fs-data.sh" || { echo "[!] ABORT: post-fs-data.sh FBE guard missing"; exit 1; }
grep -q 'Post-FBE workstation ADB key injection' "$STAGE/service.sh" || { echo "[!] ABORT: service.sh post-FBE hook missing"; exit 1; }
grep -q '"live_tv": "SETTINGS_SEARCH"' "$STAGE/system/etc/tarak_buttons.json" || { echo "[!] ABORT: Layout B live_tv default missing"; exit 1; }
grep -q '"recents": "SCREENSAVER"' "$STAGE/system/etc/tarak_buttons.json" || { echo "[!] ABORT: Layout B recents default missing"; exit 1; }
grep -q 'FILENAME == sf' "$STAGE/system/bin/tk-wi" || { echo "[!] ABORT: tk-wi clean-scan fix missing"; exit 1; }
grep -q 'busybox stty' "$STAGE/system/bin/tk-wi" || { echo "[!] ABORT: tk-wi busybox stty fix missing"; exit 1; }
grep -q 'amazon_ambient_enabled' "$STAGE/post-fs-data.sh" || { echo "[!] ABORT: post-fs-data.sh Ambient pre-seed missing"; exit 1; }
grep -q 'USAGE_METRICS_UPLOAD_ENABLED 0' "$STAGE/service.sh" || { echo "[!] ABORT: service.sh Privacy UI toggles missing"; exit 1; }
grep -q 'tk_wi_powersave' "$STAGE/service.sh" || { echo "[!] ABORT: service.sh Wi-Fi Keep-Awake hook missing"; exit 1; }
grep -q 'private_dns_mode' "$STAGE/system/bin/tk-wi" || { echo "[!] ABORT: tk-wi Private DNS menu missing"; exit 1; }
grep -q 'cmd_reset_usb' "$STAGE/system/bin/tk-ex" || { echo "[!] ABORT: tk-ex reset-usb command missing"; exit 1; }
grep -q 'WATCH_MARK=' "$STAGE/system/bin/tk-fw" || { echo "[!] ABORT: tk-fw conntrack watcher missing"; exit 1; }
grep -q 'identity_menu' "$STAGE/system/bin/tk-wi" || { echo "[!] ABORT: tk-wi identity menu missing"; exit 1; }
! grep -q 'MediaBox' "$STAGE/system/bin/tk-wi" "$STAGE/service.sh" || { echo "[!] ABORT: hardcoded MediaBox default still present"; exit 1; }
grep -q 'REQUEST_INSTALL_PACKAGES' "$STAGE/system/bin/tk-pm" || { echo "[!] ABORT: tk-pm privilege manager missing"; exit 1; }
grep -q 'DreamService' "$STAGE/system/bin/tk-pm" || { echo "[!] ABORT: tk-pm screensaver manager missing"; exit 1; }
grep -q 'tk_wi_mdns_on' "$STAGE/service.sh" || { echo "[!] ABORT: service.sh mDNS hook missing"; exit 1; }
grep -q 'tk_pm_timeout' "$STAGE/service.sh" || { echo "[!] ABORT: service.sh screensaver timeout hook missing"; exit 1; }
grep -q -- '--ble' "$STAGE/system/bin/tk-bt" || { echo "[!] ABORT: tk-bt --ble flag missing"; exit 1; }
echo "PUBLIC_STAGE_CLEAN_AND_FBE_SAFE"

echo ""
echo "=== 4. PACK & TEST Tarak-v2.5-FireOS8-TWRP.zip ==="
TMPZIP="$V25/Tarak-v2.5-FireOS8-TWRP.zip.new"
rm -f "$TMPZIP"
(cd "$STAGE" && zip -q -r -9 "$TMPZIP" .)
unzip -tq "$TMPZIP"
mv -f "$TMPZIP" "$V25/Tarak-v2.5-FireOS8-TWRP.zip"
echo "[+] Built & verified: $V25/Tarak-v2.5-FireOS8-TWRP.zip ($(stat -c%s "$V25/Tarak-v2.5-FireOS8-TWRP.zip") bytes)"

if [ "$CAPTURE_GOLDEN" = "1" ]; then
    echo ""
    echo "=== 5. CAPTURE GOLDEN MASTER FROM ATTACHED DEVICE ==="
    ADB_CMD="adb"
    [ -n "${ADB_SERIAL:-}" ] && ADB_CMD="adb -s $ADB_SERIAL"
    $ADB_CMD shell "su -c '
    /data/adb/magisk/busybox tar -C /data/adb/modules -czf /data/local/tmp/tarak_v2.5_golden_master.tar.gz tarak
    chmod 0644 /data/local/tmp/tarak_v2.5_golden_master.tar.gz
    '"
    GM_RAW=$(mktemp /tmp/tarak_gm_raw.XXXXXX.tar.gz)
    GM_DIR=$(mktemp -d /tmp/tarak_gm_clean.XXXXXX)
    $ADB_CMD pull /data/local/tmp/tarak_v2.5_golden_master.tar.gz "$GM_RAW" >/dev/null
    $ADB_CMD shell "rm -f /data/local/tmp/tarak_v2.5_golden_master.tar.gz"
    tar -xzf "$GM_RAW" -C "$GM_DIR"
    rm -f "$GM_DIR/tarak/adbkey.pub" "$GM_DIR/tarak/tk_fw_rules.conf" "$GM_DIR/tarak/tk_ex_noboot" "$GM_DIR/tarak/tk_wi_powersave" "$GM_DIR/tarak/tk_wi_identity" "$GM_DIR/tarak/tk_wi_mdns_on" "$GM_DIR/tarak/tk_pm_timeout"
    rm -f "$V25/tarak_v2.5_golden_master.tar.gz"
    tar --owner=0 --group=0 -C "$GM_DIR" -czf "$V25/tarak_v2.5_golden_master.tar.gz" tarak
    rm -rf "$GM_RAW" "$GM_DIR"
    tar -tzf "$V25/tarak_v2.5_golden_master.tar.gz" >/dev/null
    echo "[+] Captured clean golden master (personal/runtime files stripped)."
fi

echo ""
echo "=== 6. REFRESH SHA256SUMS.txt ==="
(
    cd "$V25"
    sha256sum \
        Tarak-v2.5-FireOS8-TWRP.zip \
        tarak_v2.5_golden_master.tar.gz \
        build_exfat_tools_on_device.sh \
        exfat_bin/mount.exfat-fuse \
        exfat_bin/mkfs.exfat \
        exfat_bin/fsck.exfat \
        src/post-fs-data.sh \
        src/service.sh \
        src/tk-kp \
        src/tk-ex \
        src/tk-wi \
        src/tk-fw \
        src/tk-bt \
        src/tk-pm \
        src/vizzini_stub/tarak_buttons.json \
        src/BluetoothPairTool.java \
        src/tarak.jar \
        screenshots/*.png \
        > SHA256SUMS.txt
    sha256sum -c SHA256SUMS.txt
)

rm -rf "$STAGE"
echo "[+] Release build complete: $V25"
