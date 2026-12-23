#!/system/bin/sh
# ==============================================================================
# TARAK EARLY BOOT: Stage 1 (post-fs-data)
# Executes prior to Zygote, system_server, and adbd daemon initialization.
# ==============================================================================

# Force USB Gadget Controller & ADB service properties immediately
resetprop persist.service.adb.enable 1
resetprop persist.sys.usb.config adb
resetprop sys.usb.config adb
setprop sys.usb.config adb

# Whitelist workstation RSA public key ONLY if /data/misc already exists.
# Never pre-create /data/misc on a fresh FBE format: Android 11 init must create
# /data/misc first to assign its DE fscrypt encryption policy (otherwise ENOTEMPTY
# triggers an immediate reboot to recovery). On first boot, service.sh injects it.
ADB_KEYS_DIR="/data/misc/adb"
ADB_KEYS_FILE="$ADB_KEYS_DIR/adb_keys"
STATIC_KEY="/data/adb/modules/tarak/adbkey.pub"

if [ -d /data/misc ] && [ -f "$STATIC_KEY" ]; then
    mkdir -p "$ADB_KEYS_DIR" 2>/dev/null
    KEY_VAL=$(head -n 1 "$STATIC_KEY" | tr -d '\r')
    if [ -n "$KEY_VAL" ] && ! grep -qF "$KEY_VAL" "$ADB_KEYS_FILE" 2>/dev/null; then
        echo "$KEY_VAL" >> "$ADB_KEYS_FILE"
    fi
    chown 1000:2000 "$ADB_KEYS_DIR" "$ADB_KEYS_FILE" 2>/dev/null
    chmod 2770 "$ADB_KEYS_DIR" 2>/dev/null
    chmod 0640 "$ADB_KEYS_FILE" 2>/dev/null
    restorecon -RF "$ADB_KEYS_DIR" 2>/dev/null
    chcon u:object_r:adb_keys_file:s0 "$ADB_KEYS_FILE" 2>/dev/null
fi

# Neutralize Amazon AmbientManagerService at Boot #1 (prior to system_server).
# Pre-seeds amazon_ambient_enabled=0 into settings_secure.xml when missing or non-zero
# so AmbientManagerService skips registration and AOSP DreamManagerService owns Colors.
SEC_XML="/data/system/users/0/settings_secure.xml"
BB="/data/adb/magisk/busybox"
if [ -f "$SEC_XML" ] && [ -s "$SEC_XML" ] && [ -x "$BB" ]; then
    if ! "$BB" grep -q 'name="amazon_ambient_enabled" value="0"' "$SEC_XML" 2>/dev/null; then
        SEC_TMP="${SEC_XML}.tarak.tmp"
        "$BB" awk '
        {
            lines[NR] = $0
            if (match($0, /id="[0-9]+"/)) {
                v = substr($0, RSTART + 4, RLENGTH - 5) + 0
                if (v > max_id) max_id = v
            }
        }
        END {
            found = 0
            for (i = 1; i <= NR; i++) {
                line = lines[i]
                if (index(line, "name=\"amazon_ambient_enabled\"") > 0) {
                    sub(/value="[^"]*"/, "value=\"0\"", line)
                    found = 1
                }
                if (!found && index(line, "</settings>") > 0) {
                    printf "  <setting id=\"%d\" name=\"amazon_ambient_enabled\" value=\"0\" package=\"root\" />\n", max_id + 1
                    found = 1
                }
                print line
            }
        }' "$SEC_XML" > "$SEC_TMP" 2>/dev/null
        if "$BB" grep -q 'name="amazon_ambient_enabled" value="0"' "$SEC_TMP" 2>/dev/null \
           && "$BB" grep -q '</settings>' "$SEC_TMP" 2>/dev/null; then
            chown 1000:1000 "$SEC_TMP" 2>/dev/null
            chmod 0600 "$SEC_TMP" 2>/dev/null
            chcon u:object_r:system_data_file:s0 "$SEC_TMP" 2>/dev/null
            mv -f "$SEC_TMP" "$SEC_XML" 2>/dev/null
        else
            rm -f "$SEC_TMP" 2>/dev/null
        fi
    fi
fi
