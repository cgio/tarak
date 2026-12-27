# Tarak (v2.5) — Fire OS 8.1.8.5 Reverse-Engineering & Technical Reference
**Target Platform:** Amazon Fire TV Stick 4K Max 2nd Gen (`karat` / `AFTKRT` / **Fire OS 8.1.8.5** / Android 11 API 30)
**Scope:** Internal companion to `README.md` cataloging verified Magisk masks, XML feature stubs, `init` `.rc` triggers, native Wi-Fi ADB & `persist.adb.wifi.guid` DSN isolation, `logd`/eMMC write elimination, decoded `fosservices.jar` `WifiDiagsUtil` & `NetWatchDog` controls, `TarakVizziniStub` v5 (`SCREENSHOT` & `CHORD`) architecture, the Kumquat remote `SETTING_BUTTON_PRESSED` / `.kl` audit and power-off hardware constraints, `tk-fw` & 42-domain `hosts` internals, `tk-bt` / `TarakBtHelper` Classic BR/EDR Binder-handoff and `classifyPeripheral` CoD internals, USB OTG (`mtu3`/`xhci-mtk`) & `udc-core` FunctionFS analysis, static `libfuse3` / `exfatprogs` on-device Alpine chroot compilation and `tk-ex` PID 1 namespace architecture, the WebView & native HAL dependency closure audit, offline `oobe.apk`/`FireTVKeyPolicyManager` audit findings, the Android 11 Toybox `stty -g` TTY trap, TWRP `update-binary` & runtime traps, platform licensing boundaries, and future-build discovery commands.

---

## 1. Persistent APK Neutralization (6 Magisk `.replace` Masks)

`ActivityManagerService` ignores `enabled=3` (`DISABLED_USER`) on `UID 1000` system APKs carrying the `PERSISTENT` manifest flag, spawning them at boot regardless of `pm disable`. Masking the APK directory with an empty `.replace` marker via Magisk removes the package from `PackageManagerService` prior to Zygote startup.

| Module Overlay Path (`/data/adb/modules/tarak/...`) | Package / Process Target | Role & Empirical Verification |
| :--- | :--- | :--- |
| `system/system_ext/priv-app/com.amazon.vizzini/.replace` | `com.amazon.vizzini` | Alexa voice/SIM persistent process. Replaced by `tk-bt` + `TarakBtHelper` for direct Classic BR/EDR & BLE pairing (Section 8) and `TarakVizziniStub` for inert provider satisfaction and button/chord routing (Section 6). |
| `system/system_ext/priv-app/com.amazon.tcomm/.replace` | `com.amazon.tcomm` | Persistent outbound cloud socket daemon (Amazon Ashburn endpoints). |
| `system/system_ext/priv-app/com.amazon.tv.mattercohost/.replace` | `com.amazon.tv.mattercohost` | Lab126 Matter co-host background daemon. |
| `system/system_ext/app/whad_app/.replace` | `whad_app` | Whisperplay / ad-hoc mesh companion APK (pairs with halted `whad_cc`). |
| `system/app/com.amazon.neo.delegateservice/.replace` | `com.amazon.neodelegate` | `UID 1000` `PERSISTENT` delegate formerly hosting `com.amazon.device.services`. |
| `system/system_ext/priv-app/TIFObserverService/.replace` | `com.amazon.tifobserver` | Second `UID 1000` `PERSISTENT` tenant of `com.amazon.device.services` (~5.9 MB PSS). Masking alongside `neodelegate` evicts `com.amazon.device.services` completely from RAM with zero `com.mediatek.tvinput` bindings or crashes. |

---

## 2. Feature-Flag XML Neutralization (`/system_ext/etc/permissions/`)

Fire OS system services gate multiple telemetry and diagnostic subsystems behind `PackageManager.hasSystemFeature(String)`. Tarak overlays **12 individual XML files** under `/data/adb/modules/tarak/system/system_ext/etc/permissions/` (`0644`, `root:root`) with a 55-byte empty stub:

~~~xml
<?xml version="1.0" encoding="utf-8"?>
<permissions />
~~~

> **CRITICAL:** Never place a `.replace` file inside `system/system_ext/etc/permissions/` or `system/etc/permissions/`. Masking an entire permissions directory strips core Android and Fire OS SDK permissions and breaks boot. Always overlay individual XML filenames.

### 2.1 Verified Stubbed XMLs (12 Active)

| Filename (`/system_ext/etc/permissions/`) | Feature Flag(s) Stripped | Verified Runtime Effect |
| :--- | :--- | :--- |
| `eve_feature.xml` | `fireos.software.eve` + `.audio`, `.autotrace`, `.fluidity`, `.launch`, `.memory`, `.service`, `.install` | Silences `W/Eve` runtime audio-drop, memory, and active-app monitoring inside `system_server`. |
| `amazonsignalcatcher_feature.xml` | `fireos.software.signalcatcher` | Disables `AmazonSignalCatcherService` crash/ANR telemetry collection. |
| `perfstats_feature.xml` | `com.amazon.perfstats` | Strips framework feature flag; pairs with `persist.perfstats.enable=0`. |
| `inloc_features.xml` | `com.amazon.feature.inloc` | Strips indoor location feature flag; pairs with stopped `inlocservice`. |
| `adep_features.xml` | `com.amazon.feature.adep` | Disables Amazon Device Event Pipeline feature advertisement. |
| `advertisingidmanager_features.xml` | `com.amazon.feature.hybrid_adid` | Disables Hybrid Advertising ID feature declaration. |
| `logd_features.xml` | `amazon.service.amazon_logd` | Stops Java-side `AmazonDropBoxManagerService` from ingesting `Log.kernel@*.txt.zip` and `Log.main@*.txt.zip` into `/data/system/dropbox/`. *(Does not stop native `/system/bin/logd` flash writes and leaves finalized zips uncollected; see Section 4.)* |
| `wifidiags_features.xml` | `com.amazon.feature.wifidiags` | Removes feature from `pm list features`. *(Note: `WifiDiagsUtil` and `NetWatchDog` still initialize independently and require the Intent kill/muzzle sequence in Section 5.)* |
| `com.amazon.ceviche.xml` | `com.amazon.ceviche` | Removes Ceviche event-tracking feature flag. |
| `com.amazon.drcs.xml` | `com.amazon.drcs` | Removes Device Remote Config Sync (DRCS) feature flag. |
| `com.amazon.neo.minerva.xml` | `com.amazon.neo.minerva` | Removes NeoMinerva metrics feature flag. |
| `amazonsensormanager_remote_discovery_features.xml` | `com.amazon.feature.amazon_sensor_manager.remote_discovery` | Removes remote sensor discovery telemetry feature flag. |

### 2.2 Do-Not-Touch & Caution XMLs

| File Path | Reason to Preserve |
| :--- | :--- |
| `/system/etc/permissions/karat_features.xml` | Declares core hardware capabilities (`ultra_hd`, `color_depth_adjustment`, `usb_storage`, `external_storage`, `adaptable_storage`, `hevc_ltr.supported`, `always_hdr.supported`, `always_sdr.supported`, `hdmi_arc.supported`, `hdmi_low_latency.supported`, `hdmi_off_in_sleep.supported`). |
| `/system_ext/etc/permissions/fosframework-metadata.xml` | Declares versioned `com.fireos.sdk.*` capabilities queried by framework and system services. |
| `/system/etc/permissions/tv_core_hardware.xml` & `/vendor/etc/permissions/*` | Core Android TV hardware, Wi-Fi, Wi-Fi Direct, and Passpoint feature flags. |
| `/system_ext/etc/permissions/firetv_features.xml` | **Mixed file:** bundles telemetry (`com.amazon.feature.minerva_metrics`, `contextual_screensaver`, `cookie_consent_enabled`) alongside `dynamic_key_mapping` and `burton_ui`. Do not replace with an empty stub; edit selectively if ever targeted. |
| `/system_ext/etc/permissions/atz_feature_tv.xml` | Declares `com.amazon.feature.atz_prediction_on_single_nw_connect` (Automatic Time Zone prediction); left intact. |
| `/system_ext/etc/sysconfig/implicit-broadcast-allowlist.xml` | Whitelists legacy MAP/SSO account broadcasts and `com.amazon.intent.SYNC`; harmless once MAP/SSO packages are disabled. |

---

## 3. Native `init` Daemons, `.rc` Triggers, `system.prop` & Wi-Fi ADB Isolation

### 3.1 `system.prop` Overrides

~~~properties
# Amazon Fire OS Hardware DSN Override (16 alphanumeric ASCII chars)
ro.serialno=0000000000000000
ro.boot.serialno=0000000000000000

# Native init kill switch for Lab126 perfstatsd (/system_ext/etc/init/init.perfstatsd.rc)
persist.perfstats.enable=0
~~~

* **`perfstatsd` (`/system_ext/etc/init/init.perfstatsd.rc`):** Directly watches `persist.perfstats.enable` (`0` executes `stop perfstatsd`; `1` executes `start perfstatsd`). Setting `0` in `system.prop` prevents `perfstatsd` from launching at boot and stops creation of `/data/perfstats/arcus_config.json`.
* **Other Halted Lab126 Native Daemons:** `whad_cc`, `neo-coordinator`, `neo-init`, `perfmonitord`, `inlocservice` (`/system_ext/etc/init/init.inlocservice.rc`, `on property:sys.boot_completed=1`), `integrity_logger`, `wlan_stats` (`/vendor/etc/init/init.wlan_stats.rc`, `on property:sys.boot_completed=1`), and `smarthomed`.
* **Verified Non-Amazon / Watchdog-Protected Native Daemons (Do Not Stop):**
  * **`gbe` (`/vendor/bin/gbe`, `/vendor/etc/init/gbe.rc`):** MediaTek vendor GPU/performance boost daemon (`vendor.performance.gbe=0`).
  * **`logd` (`/system/bin/logd`, `/system/etc/init/logd.rc`):** Core Android logging daemon; stopping permanently breaks `logcat`.
  * **`media.metrics` (`/system/bin/mediametrics`):** Standard AOSP Android 11 service monitored directly by `system_server`'s Watchdog. Collects local playback/codec telemetry in memory via Binder with zero outbound sockets; stopping risks a Watchdog reboot.

### 3.2 Native Wi-Fi ADB (`TCP:5555`), Loopback Restriction & `persist.adb.wifi.guid` Isolation
* **Native Boot Persistence (`/init.mt8696.rc:34`):** Fire OS 8's vendor init script unconditionally runs `setprop service.adb.tcp.port 5555` inside `on boot`, causing `/apex/com.android.adbd/bin/adbd` to listen on `:::5555` alongside USB on every boot. Paired with Tarak's pre-seeded `/data/misc/adb/adb_keys` and `adb_enabled=1`, remote PC-to-Stick ADB (`adb connect <IP>:5555`) works natively across reboots with zero on-screen authorization prompt and zero extra Magisk modules.
* **Remote Wi-Fi ADB vs. Lab126 Local Loopback Restriction:** What Lab126 patched out in Fire OS 8's `adbd` (and what third-party local-ADB Magisk modules replace) is strictly **on-device loopback ADB (`127.0.0.1`)** from apps running on the Stick itself. Remote workstation TCP connections over Wi-Fi or `eth0` are unaffected and operate concurrently with USB ADB (`adb -s <IP>:5555`).
* **`persist.adb.wifi.guid` Hardware DSN Leak Prevention:** Android 11 `adbd` (`adb/daemon/mdns.cpp`) generates `persist.adb.wifi.guid` once from `ro.serialno` if empty (persisting it in `/data/property/persistent_properties`) and advertises it as the LAN mDNS wireless debugging service name. On a clean flash where `ro.serialno` is already masked to `0000000000000000` before `AdbDebuggingManager` initializes, Android natively generates `persist.adb.wifi.guid` from the masked zeros plus its own random 6-character suffix (e.g., `adb-0000000000000000-yl7AgL`), satisfying `service.sh`'s `adb-0000000000000000-*` guard with zero hardware DSN leakage. Devices upgraded in-place from an unmasked state retain their real serial until `service.sh` dynamically overwrites any non-matching value to `adb-0000000000000000-tarak` (safe because `adbd` only asserts `CHECK(!guid.empty())`). *(Note: the Linux kernel USB gadget exposes `androidboot.serialno` over a direct USB cable prior to Magisk `system.prop`; over Wi-Fi ADB, only `<IP>:5555` and the masked `persist.adb.wifi.guid` appear on the LAN.)*
* **`connac2x` Wi-Fi Power-Save ARP Drops & Keep-Awake (`tk-wi` `[p]` + `service.sh`):** Stock Fire OS 8 leaves 802.11 PSM active (`iw dev wlan0 get power_save` -> `Power save: on`). Once idle/in screensaver (`mWakefulness=Dreaming`), MediaTek's `connac2x` firmware aggressively drops broadcast ARP `who-has` frames, causing workstation `adb connect` attempts to fail with Layer 2 `No route to host` (`EHOSTUNREACH`) until the Stick wakes or emits outbound traffic. Empirical testing confirmed `iw dev wlan0 set power_save off` survives `SLEEP`/wake and `iw scan`, but resets back to `on` whenever `wlan0` toggles or re-associates. Because `karat` is AC wall-powered, `service.sh` applies `/system/bin/iw dev wlan0 set power_save off` at boot, inside the `+20s`/`+25s` post-Wi-Fi sweep, and inside the hourly sweep (unless opt-out flag `/data/adb/modules/tarak/tk_wi_powersave` exists), while `tk-wi` re-applies it on Wi-Fi enable/connect and exposes `[p]` to toggle persistently.
* **Native Android 11 Private DNS / DoT (`tk-wi` `[n]`):** Although Amazon's Settings UI hides Android's Private DNS panel and omits post-connection DNS editing for saved Wi-Fi networks, Android 11's `netd` DNS-over-TLS stack remains fully functional via `settings put global private_dns_mode hostname|opportunistic|off` and `private_dns_specifier <host>`. `tk-wi` `[n]` provides a provider-agnostic interface that validates `status{success}` live against `dumpsys dnsresolver` and offers an immediate revert to `off` on typo/validation failure. *(Note: `dumpsys dnsresolver` continues displaying legacy DHCP/fallback slots such as `8.8.8.8 <no data>` under UDP/TCP metadata, but when `Private DNS mode: STRICT` reports `status{success}`, standard resolution routes exclusively over TLS port 853.)*
* **Device Identity Hygiene, Idle `mdnsd` Suppression & Hardware-Boundary Omissions (`tk-wi` `[i]` + `service.sh`):**
  * **Idle `mdnsd` (`UDP:5353`):** `/system/etc/init/mdnsd.rc` defines `mdnsd` as `disabled` + `oneshot` with socket activation (`/dev/socket/mdnsd`). Early boot traffic wakes `mdnsd` even though `dumpsys servicediscovery` (`NsdService`) carries `total records=0` under Tarak. Because `mdnsd` is `oneshot`, `stop mdnsd` inside `service.sh` (and the `+20s`/`+25s` sweep) closes `UDP:5353` cleanly without init respawning it unless opt-in flag `/data/adb/modules/tarak/tk_wi_mdns_on` exists (toggled via `tk-wi` `[i]` -> `[3]`).
  * **Opt-In RFC-1123 Device/BT/LAN Naming:** `WifiConfigStore.xml` holds `<null name="wifi_p2p_device_name" />` by default (`dumpsys wifi`'s `XXX` is a placeholder), leaving `global device_name`, `secure bluetooth_name`, and `net.hostname` as the active user-facing/LAN identifiers. `tk-wi` `[i]` enforces strict RFC-1123 ASCII (`^[A-Za-z0-9][A-Za-z0-9_-]{0,31}$`) persisted via `/data/adb/modules/tarak/tk_wi_identity`, while leaving stock defaults untouched unless explicitly configured so Tarak never introduces a project-specific default fingerprint.
  * **Why `ro.product.model` and `wlan0` MAC Spoofing Are Intentionally Skipped:** Hardware Widevine L1 `system_id`/keys live in MediaTek TrustZone/RPMB (`amzn_drmprov`); streaming apps cross-check `Build.MODEL` against TEE identity, and Fire OS 8 media/audio HALs branch on `AFTKRT`/`karat`. For `wlan0`, Fire OS 8 disables connected MAC randomization (`mWifiLogProto.isMacRandomizationOn=false`), and `iw phy0 info` confirms the MediaTek SDIO `wlan` driver advertises no runtime MAC-randomization capability—so forced interface MAC overrides risk SDIO reconnect instability and break static DHCP leases / Wi-Fi ADB targeting.
  * **Package/Privilege & Screensaver Persistence (`tk-pm` + `service.sh`):** `tk-pm` manages `REQUEST_INSTALL_PACKAGES`, `MANAGE_EXTERNAL_STORAGE` (handling both UID-mode and package-mode `cmd appops` entries), and `SYSTEM_ALERT_WINDOW`, plus `DreamService` discovery (`cmd package query-services --brief -a android.service.dreams.DreamService`) and persistent idle timeout (`/data/adb/modules/tarak/tk_pm_timeout`). `service.sh` guards its AOSP `Colors` screensaver seed behind `""|null|com.amazon.*` so third-party daydreams survive reboots. `dumpsys deviceidle enabled` empirically returns `0` on wall-powered `karat`, confirming Doze/battery-optimization whitelisting is a no-op and intentionally omitted from `tk-pm`.

---

## 4. Lab126 Patched `logd`, `/data/metrics` VPartition & Zero-Wear RAM `tmpfs`

### 4.1 How Lab126 Instrumented `/system/bin/logd`
Unlike stock AOSP `logd`, Amazon's `/system/bin/logd` links directly against `libsqlite.so` and `libz.so` and embeds four in-process telemetry subscribers initialized during boot by `logd-reinitLUI` (`/system/bin/logd --reinitLUI`):
* `logd.init.LOGD_VITALS` -> Continuously writes SQLite WAL records to `/data/vitals/vitals.db` and `/data/vitals/vitals.db-wal` (observed growing to 1.0–3.6 MB even while idle).
* `logd.init.LOG_DUMPER` / `LOGD_ROTATOR` -> Continuously writes `0700` rolling archives to `/data/logd/Log.{kernel,main,system,events}@*.txt.zip.tmp`, rotating completed ~533 KB archives to `Log.*@*.txt.zip`.
* `logd.init.LOGCAT_METRICS_SUBSCRIBER` & `logd.init.SPAM_DETECTOR` -> Subscribe to `/dev/metrics` and `/dev/vitals`.

Meanwhile, `/system_ext/etc/init/vpartition_new.rc` mounts a loopback `ext4` image (`/data/vp/metrics.img`) onto `/data/metrics` (`noatime`) specifically for Minerva high-priority metric batches (`/data/metrics/transfer` and `/data/metrics/minerva`). Tarak remounts `/data/metrics` read-only in `service.sh` without interfering with `vpm_unmount` (`shutdown critical`) on power-off.

### 4.2 Empirical Failure Modes (Do Not Repeat)
1. **Do NOT mount `/data/logd` or `/data/vitals` read-only:** `/system/bin/logd` contains `ERROR starting rotator thread failed for 3 times, exit!`. Failing archive writes causes `logd` to abort and breaks `logcat`.
2. **Do NOT mount `tmpfs` over `/data/logd` or `/data/vitals` in `post-fs-data.sh`:** Magisk's `post-fs-data.sh` runs *before* `/system_ext/etc/init/amazon_logd_new.rc` executes `mkdir /data/logd`. Android 11 `init` attempts to assign an `fscrypt` File-Based Encryption policy to top-level `/data/*` directories; `tmpfs` rejects the ioctl (`Inappropriate ioctl for device`), causing `init` to treat it as a fatal encryption fault and immediately reboot into TWRP recovery (confirmed via `/sys/fs/pstore/console-ramoops-0`).
3. **Do NOT rely on `logd-reinitLUI` or `logd-shutdownLUI` to swap file descriptors:** Once `logd` opens eMMC handles at ~4.5s into boot, `start logd-reinitLUI` is a no-op (`LOGD_VITALS is already started`), and `start logd-shutdownLUI` exits `0` in ~22 ms without releasing open FDs to `/data/vitals/vitals.db*` or `/data/logd/*.zip.tmp`.
4. **Do NOT leave `/data/logd` `tmpfs` unpruned when `logd_features.xml` is stubbed:** Normally, `AmazonDropBoxManagerService` drains and deletes finalized `Log.*@*.txt.zip` files from `/data/logd`. With `logd_features.xml` stubbed, those ~533 KB archives accumulate uncollected (observed reaching `2.3M / 4.0M` [58%] over a 14.5-hour idle soak), risking `ENOSPC` rotator failure over multi-day uptimes without periodic cleanup.

### 4.3 Verified Zero-Wear Solution & Hourly Janitor (`service.sh`, Post-FBE)
Mounting RAM-backed `tmpfs` in `service.sh` executes well after `init`'s `post-fs-data` FBE policy check. Stopping `logd` briefly, purging stale eMMC files, mounting `tmpfs` with Amazon's exact `/dev/logd` SELinux context (`u:object_r:runtime_event_log_tags_file:s0`), and restarting `logd` hands it fresh RAM paths without disturbing `system_server` or breaking `logcat`:

~~~sh
if ! grep -q " /data/vitals " /proc/mounts 2>/dev/null; then
    stop logd 2>/dev/null
    sleep 1
    rm -rf /data/logd/* /data/vitals/* 2>/dev/null
    mkdir -p /data/logd /data/vitals 2>/dev/null
    grep -q " /data/logd " /proc/mounts 2>/dev/null || \
        mount -t tmpfs -o mode=0770,uid=1036,gid=1007,size=4M,context=u:object_r:runtime_event_log_tags_file:s0 tmpfs /data/logd 2>/dev/null
    mount -t tmpfs -o mode=0700,uid=1036,gid=1036,size=8M,context=u:object_r:runtime_event_log_tags_file:s0 tmpfs /data/vitals 2>/dev/null
    start logd 2>/dev/null
fi
~~~

* **UID/GID Ownership:** `/data/logd` = `1036:1007` (`logd:log`, `0770`); `/data/vitals` = `1036:1036` (`logd:logd`, `0700`).
* **Hourly Archive Janitor:** After completing the delayed post-Wi-Fi sweep (Section 5.3), the same detached subshell (tracked via `/dev/tarak_sweep.pid` under `init` `PPID 1` so manual re-runs never stack duplicates) loops every 3600 seconds executing `rm -f /data/logd/*.txt.zip 2>/dev/null`. This prunes only finalized zips while leaving `logd`'s four active `.txt.zip.tmp` descriptors untouched, capping `/data/logd` around ~320 KB (~8% of `4M`) indefinitely with zero eMMC writes.

---

## 5. `WifiDiagsUtil` & `NetWatchDog` Control Interface (Decoded From `fosservices.jar`)

`Lcom/amazon/android/service/wifidiags/WifiDiagsUtil;` runs inside `system_server` (`RUN_TEST_CONTINUOUSLY`), pinging localhost, gateway, and DNS servers every 100–160 seconds, probing `http://firetvcaptiveportal.com/generate_204` and `https://web.diagnostic.networking.aws.dev/4c16ec46-b9da-49b2-847c-e9f3ffcf9070?measurement=http204` (sunk to `0.0.0.0` via `hosts`), and writing `/data/misc/WifiDiags/WifiDiagsResults.json`.

### 5.1 Decoded `WifiDiagsUtil` Intent Actions & Extra Keys
Offline DEX static-field parsing of `/system/framework/fosservices.jar` proved that **every** `WifiDiags` control Intent reads its argument from the extra key **`val`** (not `enable`). Passing `--ez enable false` caused `getBooleanExtra("val", true)` to default to `true`, silently re-arming the monitor.

| Intent Action (`com.amazon.android.service.wifidiags.*`) | Extra Field Constant | Extra Key Name & Type |
| :--- | :--- | :--- |
| `SET_ENABLEWIFIDIAGS` | `INTENT_EXTRA_ENABLEWIFIDIAGS_FIELD` | `val` (`boolean`) |
| `SET_PERFORMHTTPTEST` | `INTENT_EXTRA_PERFORMHTTPTEST_FIELD` | `val` (`boolean`) |
| `SET_PERFORMPINGTEST` | `INTENT_EXTRA_PERFORMPINGTEST_FIELD` | `val` (`boolean`) |
| `SET_TESTINTERVALSECONDS` | `INTENT_EXTRA_TESTINTERVALSECONDS_FIELD` | `val` (`int`) |
| `SET_METRICSINTERVALMINUTES` | `INTENT_EXTRA_METRICSINTERVAL_FIELD` | `val` (`int`) |
| `TRIGGERNETRECOVERY` | `INTENT_EXTRA_TRIGGERNETRECOVERY_FIELD` | `val` |
| `STOP_WIFI_DIAGS` / `START_WIFI_DIAGS` | *(none)* | *(none)* |

### 5.2 Companion Trap: `NetWatchDog` 36-Minute Wi-Fi Radio Bounce
`Lcom/amazon/android/service/wifidiags/NetWatchDog;` (`NetWatchDogQueueThread`) runs as a companion watchdog inside `system_server` expecting periodic `resetNetWatchdog()` keepalives from `WifiDiagsUtil`. Cleanly exiting `WifiDiagsUtil` (`action=exitingWifiDiags`) without muzzling `NetWatchDog` starves its timer and triggers a clockwork **36-minute Wi-Fi bounce loop**:
* **`mNetWatchDogTimeoutMs` (180s / 3 min):** Expires and calls `setWifiEnabled(false)`, sleeps `TOGGLE_WIFI_DELAY = 1000` ms, then calls `setWifiEnabled(true)` (`wpa_supplicant` logs `reason=3 (DEAUTH_LEAVING) locally_generated=1` and restarts on a new PID).
* **`NETWORK_WATCHDOG_MAX_RESET_ATTEMPTS = 2`:** Fires a second toggle 3 minutes later, then logs `E NetWatchDog: error=networkRecoveryFailed, action=backoff, timeout=30m`—repeating the 3-minute double-tap every 36 minutes indefinitely.
* **Native Muzzle (`SkipNetworkRestartReceiver`):** Offline DEX bytecode inspection of `NetWatchDog.initNetWatchdog` and live `dumpsys activity broadcasts` confirmed that `SkipNetworkRestartReceiver` registers with no `requiredPermission` and is the **sole listener in Fire OS 8 (`karat`)** for the Echo-lineage intent **`com.amazon.echo.csm.oobe.action.OOBE_STARTED`**. Broadcasting it unconditionally sets `mSkipNetworkRestart = true` (`access$1202`), bypassing all watchdog Wi-Fi toggles without side effects.
* **Release-Build Silence & `p2p0` Timing Note:** `SkipNetworkRestartReceiver.onReceive` gates its `event=skipNetworkRestartReceiver` `Log.d` behind `Build.IS_DEBUGGABLE` (`false` on release Fire OS 8.1.8.5), so `logcat` remains silent when it latches. Because `SkipNetworkRestartReceiver` also clears `mSkipNetworkRestart` on `android.net.wifi.p2p.CONNECTION_STATE_CHANGE` `DISCONNECTED` events during early boot (or full Wi-Fi radio off/on toggles), `OOBE_STARTED` must be broadcast in the delayed post-boot sweep after `wlan0` and `p2p0` settle.

### 5.3 Verified Clean Exit, Muzzle & Janitor Block (`service.sh`)
Executed in a single detached post-boot sweep (`+20s` and `+45s`) so Wi-Fi link-up and `p2p0` initialization cannot re-arm either subsystem, then transitions into the hourly `/data/logd` janitor:

~~~sh
# --- Delayed post-Wi-Fi sweep: muzzle NetWatchDog, exit WifiDiags, & prune /data/logd ---
[ -f /dev/tarak_sweep.pid ] && kill "$(cat /dev/tarak_sweep.pid)" 2>/dev/null
(
    for d in 20 25; do
        sleep "$d"
        am force-stop com.amazon.tv.parentalcontrols 2>/dev/null
        am broadcast -a com.amazon.echo.csm.oobe.action.OOBE_STARTED 2>/dev/null
        am broadcast -a com.amazon.android.service.wifidiags.SET_PERFORMHTTPTEST --ez val false 2>/dev/null
        am broadcast -a com.amazon.android.service.wifidiags.SET_PERFORMPINGTEST --ez val false 2>/dev/null
        am broadcast -a com.amazon.android.service.wifidiags.SET_ENABLEWIFIDIAGS --ez val false 2>/dev/null
        am broadcast -a com.amazon.android.service.wifidiags.STOP_WIFI_DIAGS 2>/dev/null
        [ ! -f /data/adb/modules/tarak/tk_wi_powersave ] && /system/bin/iw dev wlan0 set power_save off 2>/dev/null
    done
    while sleep 3600; do
        rm -f /data/logd/*.txt.zip 2>/dev/null
        [ ! -f /data/adb/modules/tarak/tk_wi_powersave ] && /system/bin/iw dev wlan0 set power_save off 2>/dev/null
    done
) </dev/null >/dev/null 2>&1 &
echo $! > /dev/tarak_sweep.pid
~~~

* **Expected Confirmation:** `logcat` prints `WifiDiagsUtil: event=STOP_WIFI_DIAGS, action=exitingWifiDiags`; across multi-hour soaks past the 36-minute mark, `pidof wpa_supplicant` remains unchanged and `dumpsys wifi | grep -c CMD_START_CONNECT` stays flat with zero `CTRL-EVENT-DISCONNECTED` events.

---

## 6. `TarakVizziniStub` v5 Priv-App, Kumquat Remote Audit & Zero-Daemon Chord Screenshots

### 6.1 Root Cause of `com.amazon.tv.settings.v2` Startup Crashes
Offline DEX inspection of `/system/system_ext/priv-app/com.amazon.tv.settings.v2/com.amazon.tv.settings.v2.apk` identified two distinct reasons native Settings failed after disabling Amazon's launcher and masking `com.amazon.vizzini`:
1. **Top-Level Tile Hub Lives in Stock Launcher:** `android.settings.SETTINGS` resolves to `CTSDummySettingsHandler`, whose `onCreate()` simply fires `ACTION_MAIN` + `CATEGORY_HOME` with extra `navigate_node=l_settings` expecting `com.amazon.tv.launcher` to draw the classic card grid. With the stock launcher disabled, `CTSDummySettingsHandler` and `HudActivity`'s **Apps**/**Settings** tiles dead-end.
2. **Unconditional `com.amazon.vizzini.locale` Observer Crash:** Whenever *any* `settings.v2` activity spawns, `SettingsApplication.initIfPossible()` (and `DynamicLocaleConfigArcusSyncCallback.onSuccess()`) unconditionally instantiates `LocaleListProvider` -> `AlexaSupportedLocaleManager` -> `BaseContentObserver.<init>()`, calling `ContentResolver.registerContentObserver()` on `content://com.amazon.vizzini.locale/...`. Because `com.amazon.vizzini` is `.replace`-masked, `IContentService` throws an uncaught `SecurityException: Failed to find provider com.amazon.vizzini.locale` on the main thread, killing the process ~35 ms after rendering. Meanwhile, `AlexaSupportedLocaleManager.fetchValue()` already catches null/empty `Cursor` returns cleanly.

### 6.2 Architecture of `com.tarak.vizzinistub` v5 (8.1 KB Magisk `priv-app`)
Tarak v2.5 retains `TarakVizziniStub.apk` (`versionCode=5`, `8,239` bytes, `minSdk=24`, `targetSdk=30`), a zero-service, zero-network priv-app built from `src/vizzini_stub/` using a standalone Python binary `AndroidManifest.xml` packer (`build_manifest.py`) and a persistent local signing keystore kept outside the release tree (`~/Downloads/tarak_keys_PRIVATE/tarak_stub.jks`). `build_and_deploy.sh` supports `ADB_SERIAL=...` (auto-selecting a single target when both USB and Wi-Fi ADB are active) and preserves any existing `/sdcard/tarak_buttons.json` across redeploys.

* **Module Overlay Paths:**
  * `/data/adb/modules/tarak/system/priv-app/TarakVizziniStub/TarakVizziniStub.apk` (`0644`, `root:root`)
  * `/data/adb/modules/tarak/system/etc/permissions/privapp-permissions-tarak.xml` (`0644`, `root:root`)
  * `/data/adb/modules/tarak/system/etc/tarak_buttons.json` (`0644`, `root:root`; seeded to `/sdcard/tarak_buttons.json` on first boot)
* **`StubProvider`:** Exported, no-op `ContentProvider` claiming `com.amazon.vizzini.locale;com.amazon.vizzini`. Satisfies `IContentService` for both the fatal `com.amazon.vizzini.locale` observer and `content://com.amazon.vizzini/settings/alexa/alexa_anytime` with zero Alexa code or background threads.
* **`RecentsTrampolineActivity` (Zero-Daemon Intent & Chord Router):** Translucent (`@android:style/Theme.Translucent.NoTitleBar`, `noHistory=true`, `excludeFromRecents=true`) activity claiming four implicit Intent filters, reading `/sdcard/tarak_buttons.json` live on every press (falling back to `/system/etc/tarak_buttons.json`), supporting full-line `//` comments, ordered `|` fallback chains, `CHORD:<group>:<ACTION>` combos, and immediate `finish()` + `overridePendingTransition(0, 0)`.

| Physical Trigger (Kumquat `0171:0427`) | Kernel Scancode | System Intent Dispatched (`uid 1000`) | JSON Key | v2.5 Default |
| :--- | :--- | :--- | :--- | :--- |
| Overlapping Squares (`key 748 RECENTS`) | `02ec` (`748`) | `com.amazon.tv.action.NAVIGATE_TO_RECENTS` | `recents` | `SCREENSAVER` *(online)* |
| Launcher Settings Icon | *(app intent)* | `android.settings.SETTINGS` *(after disabling `CTSDummySettingsHandler`)* | `settings` | `SETTINGS_SEARCH` |
| Physical Gear (`key 249 SETTINGS`) | `00f9` (`249`) | `amazon.intent.action.SETTING_BUTTON_PRESSED` *(stock; Section 6.6)* | *(stock)* | Quick Settings slide-out |
| Live TV / Guide (`key 362 LIVE_TV`) | `KEY_PROGRAM` | `ACTION_VIEW` `livetv://showGuideButtonContent` | `live_tv` | `SETTINGS_SEARCH` *(offline)* |
| Bottom Button 1 (Prime) | `02e9` | `ACTION_VIEW` `amzns://apps/android?p=com.amazon.firebat&libraryItemId=deeplink_prime_video...` | `btn_1` | `NONE` |
| Bottom Button 2 (Netflix) | `02e8` | `ACTION_VIEW` `amzns://apps/android?asin=B00OGRMULA&clickStreamReftag=r_btn_app_1` | `btn_2` | `NONE` |
| Bottom Button 3 (Disney+) | `02ea` | `ACTION_VIEW` `amzns://apps/android?asin=B07Y8SJGCV&clickStreamReftag=r_btn_app_12` | `btn_3` | `NONE` |
| Bottom Button 4 (Peacock) | `02eb` | `ACTION_VIEW` `amzns://apps/android?asin=B08BG9MPT9&clickStreamReftag=r_btn_app_77` | `btn_4` | `NONE` |
| Alexa / Mic (`key 217 ALEXA`) | `KEY_SEARCH` | `com.amazon.intent.action.SEARCH` **`pkg=com.amazon.vizzini`** | *(unclaimed)* | *(drops silently)* |

*(Note: Individual `asin` or `clickStreamReftag` values can also be used directly as JSON keys to support alternate regional Fire TV remote layouts.)*

### 6.3 Zero-Daemon `CHORD:<group>:<ACTION>` & Silent Lossless `SCREENSHOT` Internals
* **Single-Slot In-Memory Chord Matcher:** Rather than running a persistent `/dev/input/event*` listener daemon, `RecentsTrampolineActivity` holds a single synchronized static state tuple (`lastChordGroup`, `lastChordSlot`, `lastChordNs`) with zero disk I/O. Pressing any button bound to `CHORD:<group>:<ACTION>` checks whether a *different* slot in the same `<group>` fired within `chord_ms` (default **`500` ms**, minimum `50` ms, live-editable in `/sdcard/tarak_buttons.json`). On match, all three fields reset to `null`/`0` immediately—so rapid repeated chords can never cross-pair or accumulate stack state—and `<ACTION>` executes. Single presses or repeated presses of the same button stay silent and never trigger.
* **Empirical Fire TV Remote 2-Key Rollover:** Live `logcat -v time` captures of simultaneous one-thumb presses across the bottom-left column (`btn_1` + `btn_3`) confirmed the Fire TV BLE remote transmits both `amzns://` Intents **181–279 ms** apart across 8 trials, giving roughly a 2× margin inside the `500` ms default window.
* **Silent Lossless `SCREENSHOT` Pipeline:** Executes inside a HUP-guarded (`trap '' HUP`), detached `su -c` subshell using `TarakVizziniStub`'s existing silent Magisk policy:
  1. Sleeps `0.15s` so the translucent trampoline finishes tearing down before SurfaceFlinger grabs the framebuffer.
  2. Caps concurrency at max 3 overlapping `screencap` processes (`pidof screencap | wc -w`)—enabling rapid intentional consecutive captures with no artificial cooldown while preventing OOM spikes.
  3. Generates millisecond-precision filenames in Java (`screen_YYYYMMDD_HHMMSS_SSS.png`) to prevent same-second collisions, writes lossless PNG output via `screencap -p` to `<file>.tmp`, and performs an atomic `mv` rename (removing `.tmp` on failure) inside `/sdcard/Pictures/Screenshots/`.
  4. Emits **no Toast notifications** so consecutive rapid captures never bake a previous Toast into the next frame.
  5. **Empirical Verification:** Live chord testing confirmed 0 captures on single-button presses and 6/6 clean `1920 x 1080`, `8-bit/color RGBA`, non-interlaced lossless PNGs (~2.5 MB each, zero `.tmp` leftovers), including rapid back-to-back captures **439 ms** and **443 ms** apart. *(Hardware Widevine L1 DRM video surfaces render black in SurfaceFlinger by design.)*
* **Opt-In Posture:** All four bottom buttons ship as `"NONE"` in `/system/etc/tarak_buttons.json` so zero capture capability is active unless explicitly configured in `/sdcard/tarak_buttons.json`.

### 6.4 Android 11 Permission Traps, Silent `SLEEP`/`SCREENSHOT` & `package_cache` Hygiene
1. **Priv-App Whitelist (`ro.control_privapp_permissions=enforce`):** Fire OS 8 enforces strict priv-app permission whitelisting at boot. Only `signature|privileged` permissions belong in `privapp-permissions-tarak.xml`:
   ~~~xml
   <?xml version="1.0" encoding="utf-8"?>
   <permissions>
       <privapp-permissions package="com.tarak.vizzinistub">
           <permission name="com.amazon.tv.settings.permission.VIEW_SETTINGS_SEARCH" />
           <permission name="com.amazon.tv.permission.LAUNCHER_SETTINGS" />
       </privapp-permissions>
   </permissions>
   ~~~
2. **`MANAGE_EXTERNAL_STORAGE` vs. `READ_EXTERNAL_STORAGE`:** On Android 11, Magisk-mounted `targetSdk=28` priv-apps have `READ_EXTERNAL_STORAGE` soft-restricted (`APPLY_RESTRICTION` / `Uid mode: ignore`), blocking `/sdcard/tarak_buttons.json` reads. Declaring `android.permission.MANAGE_EXTERNAL_STORAGE` with `targetSdkVersion=30` and setting `appops set --uid com.tarak.vizzinistub MANAGE_EXTERNAL_STORAGE allow` in `service.sh` lifts the restriction cleanly. Because `MANAGE_EXTERNAL_STORAGE` has `prot=signature|appop|preinstalled` (not `privileged`), it must **not** be placed in `privapp-permissions-tarak.xml`.
3. **Silent Root for `SLEEP` & `SCREENSHOT` + `SCREENSAVER` `ACTION_UP` Debounce:** `SCREENSAVER` launches `com.android.systemui/.Somnambulator` with zero special permissions after a scoped 400 ms `Thread.sleep(400)` inside `RecentsTrampolineActivity.launchTarget()` (because `FireTVKeyPolicyManager` dispatches keycode `307` on `ACTION_DOWN`, a warm ~32 ms launch enters `Dreaming` before thumb release, causing `PhoneWindowManager` to intercept `ACTION_UP` as `WAKE_REASON_WAKE_KEY` and abort `Colors` / third-party daydreams; other targets incur zero delay). `android.permission.DEVICE_POWER` and `READ_FRAME_BUFFER` are `signature`-only (not grantable to self-signed priv-apps), so `SLEEP` (`input keyevent 223`) and `SCREENSHOT` (`screencap -p`) invoke `su -c`. To prevent any Magisk Superuser popup, `service.sh` dynamically resolves `com.tarak.vizzinistub`'s UID and writes a silent policy row (`policy=2, logging=0, notification=0`) into Magisk's SQLite database. The stub holds zero `INTERNET` permission and never interpolates arbitrary JSON strings into shell commands (only a fixed `yyyyMMdd_HHmmss_SSS` timestamp).
4. **Android 11 `package_cache` Trap:** Overwriting `TarakVizziniStub.apk` in place inside an existing `/system/priv-app/TarakVizziniStub/` directory does not alter the directory timestamp, causing `PackageManagerService` to serve the cached manifest from `/data/system/package_cache/` on reboot. Both `build_and_deploy.sh` and TWRP `update-binary` explicitly purge `/data/system/package_cache/*/TarakVizziniStub*` on every install/upgrade.

### 6.5 Verified `com.amazon.tv.settings.v2` Sub-Menu Matrix

| Activity (`com.amazon.tv.settings.v2/...`) | Manifest Permission Gate | Observed Behavior Under Tarak v2.5 |
| :--- | :--- | :--- |
| `.search.SettingsSearchActivity` | `VIEW_SETTINGS_SEARCH` (`signature\|privileged`) | **Primary native hub** (bound to overlapping-squares button and third-party launcher Settings tiles). Two-pane search dialer + suggested settings index covering My Account, Bluetooth, Display, Device, Preferences, etc. (`r` -> Restart -> My Fire TV -> Restart; `s` -> Sleep). |
| `.tv.device.DeviceActivity` | `NONE` | **My Fire TV** (About, hardware/network status, `0000000000000000` masked DSN, Restart, Developer Options). |
| `.tv.display_sounds.DisplayAndSoundsActivity` | `LAUNCHER_SETTINGS` (`signature\|privileged`) | Resolution, HDR, audio output, HDMI-CEC (largely overlaps remote Gear slide-out quick menu). |
| `.tv.preferences.PreferencesActivity` | `LAUNCHER_SETTINGS` (`signature\|privileged`) | Partial functionality (disabled Amazon sub-panels inert; local settings functional). |
| `.tv.accessibility.AccessibilityActivity` | `LAUNCHER_SETTINGS` (`signature\|privileged`) | High-contrast text, Dialogue Boost levels, and Closed Captions all functional. |
| `.tv.network.NetworkActivity` | `NONE` | Lists connected and visible Wi-Fi networks using Android's `WifiConfigStore.xml`. *(Note: fully toggling the Wi-Fi radio off/on re-initializes `p2p0`, which can clear `NetWatchDog`'s `mSkipNetworkRestart` latch until `OOBE_STARTED` is re-broadcast; `tk-wi` remains the clean ADB/direct manager.)* |
| `.hud.HudActivity` | `INSTALL_PACKAGES` | Large clock/date overlay with working **Sleep** tile (**Apps**, **Mirroring**, and **Settings** tiles inert without stock launcher/mirroring services). |
| `.tv.controllers_bluetooth_devices.ControllersAndBluetoothActivity` | `NONE` | Opens safely without crashing, but native BLE/remote pairing remains broken without `vizzini`/`blepa`; use `tk-bt` (Section 8) for direct Classic BR/EDR & BLE pairing. |
| `.tv.applications.ApplicationsActivity` | `NONE` | Opens blank selection bar (expected with Amazon app management components disabled; use ADB or a third-party app manager). |

### 6.6 Kumquat Remote Gear / Recents / Live TV Audit, Offline-First Layout B & Power-Off Policy (v2.5)
Empirical `getevent`, `dumpsys input`, `dumpsys activity broadcasts`, `logcat`, and `dumpsys package permissions` tracing on `karat` (paired with the stock BLE **Kumquat** remote, `bus=0x0005, vendor=0x0171, product=0x0427, version=0x0069`, `/system/usr/keylayout/Vendor_0171_Product_0427.kl`) established the complete dispatch chain across all three system keys:

* **Gear (`SETTINGS`, scan code `249` / `KEYCODE_SETTINGS` `176`) — `signature|amazon` Permission Wall:** Both short-press and long-press dispatch the ordered implicit broadcast `amazon.intent.action.SETTING_BUTTON_PRESSED` from `system_server` (`uid 1000`), gated by `com.amazon.permission.RECEIVE_SETTING_BUTTON_PRESSED_ACTION` whose protection level is **`signature|amazon`** (lacking `privileged`). Android therefore blocks any self-signed `/system/priv-app` from intercepting Gear without `.kl` overlays:
  * **Receiver #0 (`priority=997`, `resultAbort=true`):** `com.amazon.tv.quicksettings.ui/.SettingButtonPressReceiver` launches `OverlaySettingsService` (the stock right-edge Quick Settings sidecar: Display, Audio, Display Mirroring, Sleep Timer, Accessibility — works offline, zero dead tiles, and cleanly overlays full `SettingsSearchActivity`) and aborts the broadcast.
  * **Receiver #1 (`priority=0`):** `com.amazon.tv.settings.v2/.hud.SettingsButtonReceiver` — if Receiver #0 is disabled, the broadcast falls through here and opens the legacy 4-tile `HudActivity` (where Apps, Settings, and Mirroring are dead without `com.amazon.tv.launcher`, and no settings-table toggle exists to hide dead tiles).
* **Overlapping-Squares (`RECENTS`, scan code `748` / keycode `307`) & Bottom 4 Buttons — `CustomAppLauncher` Offline Network Gate:** Clean-flash offline tracing revealed that `FireTVKeyPolicyManager` routes `KEYCODE_RECENTS` (and `btn_1`–`btn_4`) through `com.amazon.policy.keypolicymanager.CustomAppLauncher`, which checks network connectivity before emitting `com.amazon.tv.action.NAVIGATE_TO_RECENTS`. While offline, `CustomAppLauncher` logs `Launching Home Activity due to network issues.` and bounces straight to `HOME`.
* **Live TV / Guide (`livetv://`) — Zero Network Gate:** Dispatched directly via `GenericKeyShortPressEvent.handleKeyEvent()` -> `com.tarak.vizzinistub/.RecentsTrampolineActivity` with **no connectivity gate**, operating identically offline and online.
* **Offline-First Layout B Decision (Zero `.kl` Overlays):** Rather than maintaining per-remote `.kl` files or stranding full Settings behind an active Wi-Fi connection on a clean flash, v2.5 keeps **Gear** on stock `quicksettings.ui` (zero dead tiles), binds **`live_tv`** to **`SETTINGS_SEARCH`** (guaranteed offline access to the full dual-pane Settings hub regardless of launcher), and maps **`recents`** (overlapping squares) to **`SCREENSAVER`** (visually matching a screen cover, active once online).
* **Power-Off Hardware Constraint (No Software Shutdown):** MediaTek `MT8696` USB-powered Sticks have no battery, no physical power button, and `VBUS` auto-power-on wiring; when powered down via software (`reboot -p`), Bluetooth is completely dead and the BLE remote cannot wake the Stick, requiring a physical USB brick unplug or switched power strip cycle. Software shutdown is therefore intentionally omitted to prevent false "bricked device" reports.

---

## 7. `tk-fw`: On-Demand Endpoint Inspector, In-Place `hosts` & `xt_owner` Firewall

`tk-fw` (`/data/adb/modules/tarak/system/bin/tk-fw`) is a zero-daemon shell utility designed to inspect and block app-specific telemetry backends (such as Firebase, Crashlytics, or hardcoded Supabase/Sentry project domains) without occupying Android's VPN slot or breaking wildcard media/wallpaper URLs.

### 7.1 Two-Tier `/system/etc/hosts` Layout & Inode Preservation
* **Core Blocklist (42 Empirically Verified Entries):** Organized into four surgical groups with zero runtime CPU/RAM overhead in `netd`:
  * **Amazon Captive Probes, Diagnostics & Telemetry (7):** `firetvcaptiveportal.com`, `fireoscaptiveportal.com`, `dp-gw-na.amazon.com`, `device-metrics-us.amazon.com`, `kindle-time.amazon.com`, `web.diagnostic.networking.aws.dev`, `dev.amazoncheck.com`.
  * **Global Third-Party Ad, Analytics & Crashlytics Telemetry (9):** `app-measurement.com`, `firebaseinstallations.googleapis.com`, `firebase-settings.crashlytics.com`, `crashlyticsreports-pa.googleapis.com`, `pagead2.googlesyndication.com`, `www.googleadservices.com`, `google-analytics.com`, `firebaselogging-pa.googleapis.com`, `firebaseremoteconfig.googleapis.com`.
  * **Amazon WebView (`libwebviewchromium.so`) Native C++ Silk & Safe Browsing Telemetry (6):** `global.cmcs.service.amazonsilk.com`, `global.safebrowsing.service.amazonsilk.com`, `clients2.google.com`, `safebrowsing.google.com`, `safebrowsingohttpgateway.googleapis.com`, `google-ohttp-relay-safebrowsing.fastly-edge.com`. Strictly required in `hosts` because `pm disable` cannot stop in-process C++ sockets compiled inside the 95 MB `libwebviewchromium.so` (Section 10).
  * **Fire TV OTA, Arcus & Device Config Failsafes (20):** `amazoneu-ota-prod.amazon.com`, `amzdigital-a.akamaihd.net`, `amzdigitaldownloads.edgesuite.net`, `andr-30-aftkrt-0.api.amazonvideo.com`, `andr-30-aftkrt-657010610.api.amazonvideo.com`, `arcus-useast.amazon.com`, `arcus-uswest.amazon.com`, `d1s31zyz7dcc2d.cloudfront.net`, `d1s31zyz7dcc2d.cloudfront.ota-cloudfront.net`, `d1s31zyz7dcc2d.cloudfront.prod.ota-cloudfront.net`, `d2jmp5j6kma5v6.cloudfront.net`, `dd6dycghj50pd.cloudfront.net`, `device-messaging-na.amazon.com`, `firmware.amazon.com`, `fota-secure-dn.amazon.com`, `ota-cloudfront.amazon.com`, `ota-cloudfront.net`, `prod.ota-cloudfront.net`, `softwareupdates.amazon.com`, `updates.amazon.com`. *(Note: `/etc/hosts` matches exact hostnames only and does not support wildcards; if desired, add `*.ota-cloudfront.net` at the router DNS layer.)*
* **User Blocklist Marker (`# === TK-FW USER BLOCKLIST ===`):** All domains added via `tk-fw` append below this marker; `[u]` only lists/removes entries below it, keeping core entries read-only (`[c]`). Single-app backend subdomains (e.g., `<project-id>.supabase.co`) remain strictly opt-in under the user blocklist rather than the public core list so third-party app logins or sync features are never silently broken.
* **In-Place Write Requirement:** Magisk bind-mounts `/data/adb/modules/tarak/system/etc/hosts` onto `/system/etc/hosts` by inode. Replacing the file with `mv` detaches the bind mount until reboot; `tk-fw` strictly overwrites in place (`cat "$tmp" > "$HOSTS"`), preserving the shared inode so `netd` resolves newly blocked domains to `0.0.0.0` (loopback) immediately.

### 7.2 Static APK Scanning & Live Socket Decoding
* **Static Scanner (`[s]`):** Extracts `classes*.dex` and `*.json` straight from the installed APK via BusyBox `unzip -p`, runs `strings -n 8` + `awk` URL parsing, strips standard XML/schema/example noise, and deduplicates via BusyBox `sort -u`. When >40 unique domains are found, offers interactive regex filtering (`[f <regex>]` / `[a]`) without re-unzipping. *(Note: static DEX scans naturally include inert library metadata—such as NewPipeExtractor's built-in `bandcamp.com`/`soundcloud.com` extractors inside media players or icon/license credits inside WebView wrappers—so pair static inspection with live observation before blocking.)*
* **Live Socket Observer (`[l]`):** Parses `/proc/net/{tcp,tcp6,udp,udp6}` directly in BusyBox `awk`, decoding little-endian IPv4 addresses and Android's `0000000000000000FFFF0000` IPv4-mapped IPv6 sockets, mapping numeric UIDs to package names via `/data/system/packages.list`, and translating hex TCP states (`01`=`ESTAB`, `02`=`SYN_SENT`, `06`=`TIME_WAIT`, `08`=`CLOSE_WAIT`). Because the Linux kernel detaches the owning socket struct upon entering `TIME_WAIT` (`state=06`, reporting `uid=0`), `tk-fw` labels those entries `(closed/TIME_WAIT)` so closed app connections are not mistaken for root traffic.
* **Conntrack Burst Watcher (`[w]` / `--watch <pkg>`):** Point-in-time `/proc/net/tcp*` snapshots miss short-lived HTTPS bursts (such as apps dynamically downloading JSON endpoint lists at startup). Because `karat`'s 5.10 kernel omits the `xt_LOG` target (`/proc/net/ip_tables_targets` includes `CONNMARK` and `NFLOG`, not `LOG`), `tk-fw` instead inserts a temporary IPv4/IPv6 `mangle OUTPUT` rule (`-m owner --uid-owner <uid> -j CONNMARK --set-mark 31232` — `0x7a00`, verified non-colliding with Android `netd`'s `mark=0` entries) and polls `/proc/net/nf_conntrack`, where finished flows remain visible for 30–120 s. **Two empirical traps avoided:** (1) BusyBox `nslookup` defaults to querying `8.8.8.8` when `/etc/resolv.conf` is absent on Android, so `[w]` deliberately emits zero reverse-PTR lookups; and (2) `mksh` inside `adb shell -t "su -c ..."` does not reliably deliver `SIGINT` to loop traps, so the watch loop uses `read -r -t 1` to stop cleanly on **`[Enter]`**, remove the temporary `mangle` rules, and drop directly into the endpoint-blocking review menu. *(For on-device TLS SNI / DNS hostname capture without giving up the VPN slot, pair with open-source `PCAPdroid` in root `pcapd` mode.)*
* **Persistent `iptables` / `ip6tables` Enforcement (`TK_FW_OUT`):** Uses Fire OS 8's built-in `xt_owner` kernel match (`-m owner --uid-owner <uid> ! -d 127.0.0.0/8 -j REJECT` and IPv6 `::1/128` equivalent) plus `-d <ip> -j REJECT` under chain `TK_FW_OUT` jumped from `OUTPUT` position 1. Rules persist in `/data/adb/modules/tarak/tk_fw_rules.conf` (omitted from distributable TWRP zips) and are re-applied on every boot by `service.sh` (`tk-fw --restore`).

---

## 8. `tk-bt` & `TarakBtHelper.apk`: Classic BR/EDR Discovery, Live Binder Handoff & CoD Classification

With `com.amazon.vizzini` and `com.amazon.device.blepa` neutralized, `tk-bt` (`com.tarak.tools.BluetoothPairTool` inside `tarak.jar`) handles direct Bluetooth discovery, bonding, and profile attachment. Deep runtime and DEX analysis on Fire OS 8 (Android 11 / API 30) uncovered three Android 11 framework constraints that prevented standalone `app_process` CLI binaries from reliably discovering Classic BR/EDR devices or binding `HidHost`/`A2DP` across reboots.

### 8.1 Android 11 `app_process` & Profile Binding Failure Modes
1. **Silent `BroadcastQueue` Drop (`app == null`):** Standalone `app_process` binaries have no `ActivityManagerService` `ProcessRecord`. When `tk-bt` registered a dynamic `BroadcastReceiver` for `DISCOVERY_STARTED`, `DISCOVERY_FINISHED`, or `ACTION_FOUND`, `BroadcastQueue` logged `Skipping deliver ... process gone or crashing` and silently dropped every Classic Extended Inquiry Result (`EVT_0x2f`) even though the MediaTek combo radio was actively receiving inquiry frames. The dead `app_process` receiver (`ClassicDiscoveryReceiver`) is completely removed from `BluetoothPairTool.java`, eliminating all `Skipping deliver` `logcat` spam.
2. **Why `IActivityManager.peekService()` Fails After Bluetooth Restarts / Cold Boots:** In AOSP `ActiveServices.peekServiceLocked()`, Android looks up cached service binders via `r.record.bindings.get(r.record.intent)`. When `AdapterService` restarts `A2dpService` or `HidHostService` via `startService(cmp)`, `r.record.intent` is set to the actionless component `{cmp=com.android.bluetooth/.a2dp.A2dpService}`, whereas the live profile binding sits under `{act=android.bluetooth.IBluetoothA2dp cmp=...}`. The map lookup misses and returns `null` for the remainder of the boot.
3. **Why `IBluetoothManager.bindBluetoothProfileService()` Rejects `A2DP` & `HID_HOST`:** Offline DEX disassembly of `/system/framework/services.jar` (`Lcom/android/server/BluetoothManagerService;->bindBluetoothProfileService`) confirmed Android 11 restricts that legacy IPC strictly to `BluetoothProfile.HEADSET` (`CONST: 1`, unused on Fire TV). `A2DP` (`2`) and `HID_HOST` (`4`) moved onto `BluetoothProfileConnector` (`Context.bindServiceAsUser()`), which requires a real AMS `ProcessRecord`.
4. **Why a User APK Cannot Call `HidHost.connect()` Directly:** Offline DEX inspection of `/system/app/Bluetooth/Bluetooth.apk` confirmed:
   * `A2dpService$BluetoothA2dpBinder.{connect,disconnect,setActiveDevice,setConnectionPolicy,getConnectionState}` delegates directly to `A2dpService` without `BLUETOOTH_PRIVILEGED`.
   * `HidHostService$BluetoothHidHostBinder.{connect,disconnect,setConnectionPolicy}` explicitly enforces `Utils.enforceBluetoothPrivilegedPermission` (`signature|privileged`).

### 8.2 Verified Solution: `IActivityManager.startInstrumentation()` Binder Handoff
Because `com.android.bluetooth` enforces `BLUETOOTH_PRIVILEGED` against `Binder.getCallingUid()` when `connect()` is invoked—not against whoever originally bound the service—Tarak splits discovery/binding from privileged profile invocation cleanly across two zero-daemon components:

* **`TarakBtHelper.apk` (`com.tarak.bt/.BtScanRunner`, `7,675` bytes):** Open-source, auditable instrumentation runner built from `src/bt_helper/` (`BtScanRunner.java`, pure-Python AXML `build_manifest.py`, and `build_and_deploy.sh`). Bundled at `/data/adb/modules/tarak/TarakBtHelper.apk` and auto-installed on first `tk-bt` run (`pm install -r -g`) if `pm path com.tarak.bt` is absent. Leaves zero idle process in RAM once instrumentation finishes.
* **Direct Binder Handoff (`mode=bind` & `mode=scan`):** `tk-bt` switches its in-memory identity from UID `0` to UID `1000` (`system`) for AppOps alignment and invokes `IActivityManager.startInstrumentation()` directly with an `IInstrumentationWatcher.Stub`:
  * **`mode=bind` (~150 ms on startup):** `BtScanRunner` runs under a real AMS `ProcessRecord`, binds `HidHostService` and `A2dpService`, and passes the live raw `IBinder` handles straight back to `tk-bt` inside the finished `Bundle` (`putBinder("hid"|"a2dp")` -> `getBinder()`). `tk-bt` (UID `1000`) then invokes `IBluetoothHidHost.connect()` and `IBluetoothA2dp.connect()` with full `BLUETOOTH_PRIVILEGED` authority—surviving cold boots and `svc bluetooth` restarts (`peekService()` remains only as a secondary fallback).
  * **`mode=scan` (Pass 1/2 Classic BR/EDR Inquiry + RNR):** `BtScanRunner` registers a real AMS-backed receiver for `DISCOVERY_STARTED`, `DISCOVERY_FINISHED`, `ACTION_FOUND`, and `ACTION_NAME_CHANGED`, runs `adapter.startDiscovery()`, streams hits via `sendStatus()`, and returns live profile binders in `finish()`.

### 8.3 Classic Inquiry & Remote Name Request (RNR) Timing, CoD Classification & Identity Notes
* **BLE-First Discovery, Fast-Pair Checkpoint & 18-Second RNR Ceiling:** Fire TV remotes advertise in pairing mode (amber LED) for ~30–45 seconds; running an 18-second Classic inquiry upfront risked expiring that window. `v2.5` flips the order to **Pass 1/2: 5-second BLE (`BluetoothLeScanner`)** first: if an unbonded remote is advertising, `tk-bt` pauses at `t=5s` with a **Fast-Pair** prompt to bond immediately (or press **Enter** to continue), and also exposes `tk-bt --ble` for 5-second BLE-only scans. When no unbonded remote triggers Fast-Pair, `tk-bt` rolls straight into **Pass 2/2: Classic BR/EDR Inquiry + RNR (18s ceiling)** via `com.tarak.bt/.BtScanRunner`—matching Fluoride's `0x0a` (12.8s) `HCI_Inquiry` plus post-inquiry Remote Name Request (exiting early on `DISCOVERY_FINISHED`, typically ~13.5–15s).
* **Zero-Latency HID Battery Readout (`getDeviceBatteryTag`) & CoD Fix (`classifyPeripheral`):** Linux's `uhid`/HID power-supply driver continuously exposes connected BLE remote battery percentages at `/sys/class/power_supply/hid-<MAC>-battery/capacity` (verified live at `52%` on `hid-C0:95:CF:4A:93:B6-battery`). `v2.5` (`tarak.jar`, `15,427` bytes, SHA-256 `f5e044b413d8c34cf88bcdba9f5797e8e9db53f4742e319deee305a2fa5b97fb`) reads that sysfs node directly (falling back to cached `BluetoothDevice.getBatteryLevel()` via reflection for connected audio gear) to render `[BAT: XX%]` / `[BAT: XX% LOW]` (`<= 20%`) on the bonded-devices table with zero extra Bluetooth polling, alongside `classifyPeripheral(int devClass)` for accurate `KEYBOARD` / `MOUSE` / `GAMEPAD` / `REMOTE` bitmask classification.
* **Empirical Hardware Verification:**
  * **Amazon Fire TV Remote (BLE Kumquat):** Classifies cleanly as `REMOTE`, bonds, and reattaches `HidHost`.
  * **GuliKit ES Pro (Classic BR/EDR XInput Gamepad, `06:71:10:16:19:75`):** Bonds, maps cleanly onto `/dev/input/event6` via `/system/usr/keylayout/Vendor_045e_Product_02e0.kl`, auto-reconnects on wake, and reports `[HID=CONNECTED]` in `tk-bt`.
  * **Status Between 3ANC (Classic BR/EDR A2DP Earbuds, `00:00:AB:D0:B2:F9`):** Resolves `"Between 3ANC"` during Pass 1 RNR, bonds (`10 -> 11 -> 12`) in ~2s, confirms `A2dpService STATE_CONNECTED (2)`, hands audio cleanly between earbuds and TV HDMI on case insertion/removal, and survives >1-hour idle pause without dropout.
* **Cryptographic Identity & Zero-Daemon Reconnect Policy:** Classic BR/EDR peripherals authenticate via fixed hardware BD_ADDR plus a 128-bit cryptographic Link Key persisted in `/data/misc/bluedroid/bt_config.conf` (BLE devices with rotating addresses resolve via a bonded IRK—never by device name string). `tk-bt` intentionally avoids running a background reconnect polling daemon; if multipoint earbuds connect to a competing host after a Stick reboot, running `c <MAC>` inside `tk-bt` pages the bonded device on demand.

---

## 9. USB OTG (`mtu3`/`xhci-mtk`), `udc-core` FunctionFS Loop & Static `exFAT` Storage (`tk-ex`)

### 9.1 Bootloader (`LK`), `mtu3` USB Controller & Hardware Diagnostics
* **Device Tree & Kernel State:** `/sys/firmware/devicetree/base/soc/usb@11201000` sets `default_mode=peripheral` with child `xhci@11200000`, while `extcon_iddig` and `odm/extcon_iddig` are `status = disabled`.
* **Wall-Powered Refusal (`y_cable=0`):** On direct wall-powered boots (`usb_extconn=4` `STANDARD_CHARGER` on the OEM brick, or `usb_extconn=3` `NONSTANDARD_CHARGER` on USB-C PD chargers or defective OTG adapters), Amazon's `mtu3` driver intentionally aborts probe (`mtu3 11201000.usb: Can't support extended connector line type ... error -1`), leaving `/sys/class/udc` and `/sys/bus/usb/devices` empty. Manual sysfs bind attempts (`echo 11201000.usb > /sys/bus/platform/drivers/mtu3/bind`) fail with `bind_rc=1`.
* **Verified OTG Host Mode (`y_cable=1`):** A properly wired Micro-USB OTG Y-cable (verified with **AuviPal 2-in-1 Micro-USB OTG Y-Cable**; budget adapters like the ~$6 AreMe cable failed `y_cable=1` and introduced power-rail brownout reboot loops on 5.25V/1A bricks) boots with `/proc/cmdline` `y_cable=1 usb_extconn=2`, binding `11201000.usb` -> `mtu3` (`/sys/class/udc/11201000.usb`, `/config/usb_gadget/g1/UDC`) and initializing `11200000.xhci` (`xhci-mtk`) root hubs `usb1` (480 Mbps) and `usb2` (10000 Mbps).
* **Hub, Gigabit Ethernet & `sys.usb.config=adb` Compatibility:** Tested with a Cable Matters 4-in-1 USB 3.0 Hub (`0bda:5411`) + Realtek RTL8153B GbE (`0bda:8153`, auto-bound via `r8152 v1.11.11` as `eth0`; falls back cleanly to onboard ROM if optional `rtl_nic/rtl8153b-2.fw` is absent) + dual USB flash drives on both the OEM 5.25V/1A brick and an Anker 511 20W charger. Tarak's forced `persist.sys.usb.config=adb` / `sys.usb.config=adb` causes **zero conflict** with OTG Host enumeration, hubs, `eth0`, or external storage while Wi-Fi ADB (`:5555`) remains active.

### 9.2 Stock Fire OS 8 `udc-core` / `adbd` 1 Hz FunctionFS Churn
On wall-powered (`y_cable=0`) boots, stock Fire OS 8 exhibits a continuous 1 Hz FunctionFS retry loop:
1. `adbd`'s `UsbFfs` worker writes descriptors to `/dev/usb-ffs/adb/ep0`, sets `sys.usb.ffs.ready=1`, and waits 1s for `FUNCTIONFS_BIND`.
2. `/system/etc/init/hw/init.usb.configfs.rc:20` fires on `sys.usb.ffs.ready=1 && sys.usb.config=adb && sys.usb.configfs=1` and attempts `write /config/usb_gadget/g1/UDC 11201000.usb`, failing with `udc-core: couldn't find an available UDC or it's busy` (`No such device`).
3. `adbd` times out every ~1.05s (~0.6% `init` + ~0.2% `adbd` CPU, ~6 `dmesg` lines/s + ~10 `logcat` lines/s).
* **Hard Constraint:** `init.usb.configfs.rc` executes `stop adbd` whenever `sys.usb.config=none`. **Never** set `sys.usb.config=none` to silence wall-powered churn or Wi-Fi ADB (`:5555`) will die.
* **Natural OTG Resolution:** Under `y_cable=1`, `11201000.usb` is bound to `mtu3`, satisfying `init.usb.configfs.rc` automatically and dropping `udc-core` spam to **`0`**.

### 9.3 Kernel Storage Limits, `ext4` Pitfalls & Stock SELinux `fuseblk` Compatibility
* **Kernel & ABI Baseline:** Built-in filesystems: `vfat`, `ext4` (`CONFIG_EXFAT_FS` and `CONFIG_NTFS_FS` unset; `CONFIG_FUSE_FS=y`, `CONFIG_EXT4_FS_POSIX_ACL=y`, `CONFIG_MODULES=y`). Userspace ABI: `armeabi-v7a` (`ARMv8 Processor rev 0 (v8l)`, `vfpv4`, `neon`, `idiva`, `idivt`).
* **Why FAT32 and Unencrypted `ext4` Fall Short:**
  * Stock `vold` portable mounts require FAT32 (4 GiB − 1 byte file ceiling, truncating long 4K DVR recordings).
  * Unencrypted `ext4` passes >4 GiB writes and live TiviMate 1080p recording, and `vold` parks it silently as `unmountable` with zero Fire OS error popups—**but** files written via Android MediaProvider (`u0_a243`) land as `0600` (`10243:10243`, padlocked on desktop Linux until `chmod 0666`), files created on desktop Linux land as `u:object_r:unlabeled:s0` (triggering `mediaprovider_app` `avc: denied { getattr }` unless mounted with `defcontext=u:object_r:media_rw_data_file:s0`), FUSE `statfs` reports internal `/data` (`12G`) unless direct-binded (which breaks cross-app reads on `0600` files without ACLs), and Windows/macOS lack native `ext4` drivers. *(Also note: testing app permissions via `su <uid>` yields false-negative `Permission denied` because Magisk `su` strips supplementary group `9997` `everybody`.)*
* **Stock SELinux `fuseblk` Support (Zero Custom Policy):** Inspection of `/vendor/etc/selinux/vendor_sepolicy.cil` confirmed Fire OS 8 already defines:
  ~~~lisp
  (genfscon fuseblk / (u object_r fuseblk ((s0) (s0))))
  ~~~
  with `fuseblk` included in both `sdcard_type` and `mlstrustedobject`. Mounting `exFAT` via `fuseblk` therefore receives `u:object_r:fuseblk:s0` automatically with **0 `avc: denied` hits** and **0 `magiskpolicy` patches**, while giving seamless cross-app R/W and native Windows/macOS/Linux portability.

### 9.4 Reproducible On-Device Static `exFAT` Build Pipeline (`build_exfat_tools_on_device.sh`)
To avoid workstation cross-compiler bloat and cloud CI dependencies, `build_exfat_tools_on_device.sh` builds all three ARMv7 static-PIE ELFs natively on `karat` inside a temporary Alpine `3.23.8` `armv7` chroot (`ef53a3a88f1a4d1ff7c3487b2d388ad55b192e3d59cb250e2e24731422a58c5c`) with `fuse3-static` (`3.18.3-r0`), `util-linux-dev`, and `util-linux-static` (`libblkid`), then strips, pulls, and removes the chroot cleanly (verified bit-for-bit reproducible across runs while live-streaming TiviMate):

| Deployed Module Path (`/data/adb/modules/tarak/bin/`, `0755`) | Size | Upstream Source & Link Profile | Verified SHA-256 |
| :--- | :--- | :--- | :--- |
| `bin/mount.exfat-fuse` | `411,568` B (`402K`) | `relan/exfat` `v1.4.0` (`libfuse3`, GPLv2+, ARM EABI5 static-PIE) | `f8ac754c368958ddb97dda3d567eeef97cc8b4fb7d8adfb6a24404453d3e15b7` |
| `bin/mkfs.exfat` | `227,252` B (`222K`) | `exfatprogs` `1.4.5` (supports `-P mbr` whole-disk partitioning, static-PIE) | `48549c59c94edf19416e23e7d46dcd1f60b8af0641cd20b53edb2513e2410020` |
| `bin/fsck.exfat` | `104,924` B (`103K`) | `exfatprogs` `1.4.5` (read-only `-n` & repair, static-PIE) | `9349a9a99d847be77aeb6696855b5c0d738d4449a5cf595dffa7d38e6a0544b1` |

### 9.5 `tk-ex` Architecture, Mount Propagation & Empirical Benchmarks
* **PID 1 Global Mount Namespace (`su -mm`):** `/system/bin/tk-ex` (`32,582` bytes, 963 lines) automatically re-executes inside PID 1's global mount namespace (`su -mm`) so bare `tk-ex` invocations from `PATH` propagate mounts into Android's app storage namespaces.
* **Direct-Bind True Capacity Pattern:**
  1. Mounts `exfat` at `/data/media/0/<LABEL>` via `mount.exfat-fuse -o uid=1023,gid=9997,umask=0000,noatime /dev/block/sdX1 /data/media/0/<LABEL>` (unlabeled drives fall back to `USB_EX`; unencrypted `ext4` fallback mounts with `defcontext=u:object_r:media_rw_data_file:s0`).
  2. Bind-mounts `/data/media/0/<LABEL>` over `/mnt/user/0/emulated/0/<LABEL>` so `/storage/emulated/0/<LABEL>` reports the USB drive's **true capacity** (e.g., `60G` / `58G`) instead of internal `/data` (`12G`).
  3. Stock `vold` parks `exfat` partitions silently as `unmountable` with zero Fire OS toast/banner spam.
* **Zero-Daemon Boot Hook (`service.sh`):** Runs one-shot `/data/adb/modules/tarak/system/bin/tk-ex mount --boot 2>/dev/null` immediately after `tk-fw --restore` (skippable via `/data/adb/modules/tarak/tk_ex_noboot` managed by `tk-ex boot off|on|status`; exits immediately when no USB drive is attached).
* **Subcommands & Safety Gates:**
  * `status` (screen-safe default omitting hardware serials/UUIDs; flags orphaned stale FUSE mounts if a drive detached without ejecting and prints an undetected-drive recovery tip when `/dev/block/sd*` is empty) and `status -i` (opt-in `sysfs` VID:PID, manufacturer, product, serial, hub port, link speed, UUID).
  * `mount [dev]` (multi-drive `exfat` + `ext4` fallback), `eject [label|dev|--all]` (bind-first unmount, base unmount, FUSE daemon exit verification, empty stub dir removal, plus orphaned `mount.exfat-fuse` stale-mount teardown across Android's `/mnt/{installer,androidwritable,user,pass_through}` views), `check <dev> [--repair]` (refuses mounted targets; runs `fsck.exfat -n` by default).
  * `reset-usb [--force]`: opt-in software re-initialization of MediaTek's xHCI host controller (`/sys/bus/platform/drivers/xhci-mtk/11200000.xhci` `unbind` -> `sleep 2` -> `bind`) to recover a wedged OTG USB bus remotely over Wi-Fi ADB without physically power-cycling. Refuses while a live USB drive is mounted and warns/prompts before resetting if USB Ethernet (`eth0`) is active.
  * `format <dev> [LABEL]`: enforces strict `/dev/block/sd*` allowlist (blocks `mmcblk0*`), refuses mounted volumes, displays capacity + USB hardware ID/serial/port, requires typing `FORMAT <dev>`, runs `mkfs.exfat -P mbr` on whole disks (`sda`/`sdb`), and offers immediate mounting.
* **App Storage Permissions (`persist.sys.fuse=true`, No `DocumentsUI`):** Because Fire OS 8 omits `DocumentsUI`, apps that do not already hold All Files Access (e.g., VFiles `fr.vroot.vfiles`, whereas TiviMate `ar.tvplayer.tv`, MiXplorer `com.mixplorer.beta`, and Just (Video) Player `-legacy` `com.brouken.player` browsed `/storage/emulated/0/<LABEL>` directly) require `appops set <pkg> MANAGE_EXTERNAL_STORAGE allow && am force-stop <pkg>`.
* **Empirical Validation Results & Traps:**
  * **Throughput, >4 GiB (`7.4 GiB`) Playback & 32-bit `busybox dd` Quirk:** Sequential write of `4,404,019,200` bytes (`4.1 GiB`) completed in `220.85 s` (**`19 MB/s`** sustained, ~152 Mbps). Full-length `7.4 GiB` (`7.98 GB`, `2:10:40`) `.ts` playback off exFAT verified cleanly in **Just (Video) Player `-legacy` (`v0.221`)** with `fsck.exfat -n` clean afterward. **Tooling trap:** Magisk's 32-bit `/data/adb/magisk/busybox dd` hits a signed 32-bit `off_t` seek ceiling at 2 GiB (`EOVERFLOW`), whereas Android's `/system/bin/dd` (`toybox`, compiled with 64-bit `LFS`) and `mount.exfat-fuse` handle >4 GiB offsets natively.
  * **Background Scheduled DVR Across `SLEEP` & Multi-Byte UTF-8:** Fire OS 8 disables Android Doze (`mLightEnabled=false`, `mDeepEnabled=false`; `mScreenOffTimeoutSetting=300000`, `mSleepTimeoutSetting=1200000`). TiviMate's `RecordingAlarmReceiver` woke silently from `input keyevent SLEEP` (HDMI off) and wrote multi-byte Japanese UTF-8 `.ts` recordings (`96M` and `245M`, e.g., `駅旅__駅からはじまる物語___3_12_21_26_08_44_PM.ts`) directly onto `/storage/emulated/0/TARAK_USB/Recordings/` with zero filename mangling.
  * **Passive OTG Power Sag & Live `11200000.xhci` Recovery:** Unthrottled multi-GB local bulk copies on a passive OTG Y-cable can droop 5V and detach `/dev/block/sda1`, leaving an orphaned `mount.exfat-fuse` stack and wedged USB bus. Clearing the stale mount via `tk-ex eject` and re-binding `11200000.xhci` via `tk-ex reset-usb` restored the drive cleanly over Wi-Fi ADB with zero reboot; steady live DVR writes (~1 MB/s) run reliably on passive OTG, while multi-GB bulk transfers belong on a powered hub or PC.
  * **Multi-Drive Hub, On-Device Format & Footprint:** Cold-boot auto-mount verified `TARAK_USB` (`sda1`, `60G`, `176 KB`–`760 KB` RSS, `0%` idle CPU). Plugging a second SanDisk Ultra drive (`sdb`) into the hub, running `tk-ex format sdb TARAK2_USB` (`exfatprogs 1.4.5`, MBR + `6F66-E3C8`), mounting both concurrently (`TARAK_USB` at `176 KB` RSS + `TARAK2_USB` at `452 KB` RSS), running targeted `tk-ex eject TARAK2_USB`, and verifying `tk-ex check sdb1` (`/dev/block/sdb1: clean. directories 1, files 0`) left `TARAK_USB` completely undisturbed with **0** `avc: denied` hits.

---

## 10. Shared-Framework, WebView & Native HAL Dependency Closure Audit

An offline and live audit of shared Java frameworks, `AmazonWebView.apk`, and remaining non-AOSP native `.so`/vendor HAL binaries closed all residual telemetry vectors outside neutralized packages:

| Audited Component | Findings | Tarak Action |
| :--- | :--- | :--- |
| `/system/framework/fosframework.jar` (`BOOTCLASSPATH`) | Only `schemas.amazon.com` and `placeholder.com` found across DEX strings. Fire OS does **not** inject hidden phone-home endpoints into third-party apps via the shared Java framework. | None required (verified clean). |
| `com.amazon.webview.chromium` (`AmazonWebView.apk`, 95 MB) — Native C++ (`libwebviewchromium.so`) | Only **3** Amazon/Silk hostnames exist in the entire APK: `global.cmcs.service.amazonsilk.com` and `global.safebrowsing.service.amazonsilk.com` (compiled into `libwebviewchromium.so`), plus `arcus-uswest.amazon.com` (DEX backing `AWVArcusService`). Component disables cannot block in-process C++ sockets. | Sinkholed both Silk hosts + 4 Google Safe Browsing/OHTTP hosts + `arcus-uswest.amazon.com` in `/system/etc/hosts` (Section 7.1). |
| `com.amazon.webview.chromium` — Hidden Manifest Services | Manifest audit uncovered **4** non-exported Chromium telemetry/crash services omitted from `dumpsys package` intent-filter summaries: `MetricsUploadService`, `MetricsBridgeService`, `CrashReceiverService`, and `AwMinidumpUploadJobService`. | All 4 disabled via `pm disable` in `service.sh` alongside `AWVMetricsService`, `AWVArcusService`, and `AWVArcusContentProvider` (**7** disabled components total). Verified **zero** `logcat` bind/start spam across TiviMate, Nuvio, and AIOStreams. |
| `com.amazon.webview.chromium` — Required Runtime Components | Modern Chromium WebView queries `SafeModeContentProvider` during startup initialization. | **Keep enabled:** `SafeModeContentProvider`, `SafeModeService`, `SafeModeVariationsSeedContentProvider`, `JsSandboxService0`, `FileProvider`. |
| `/system/lib/libamazon_remotes.so` | `socket`/`connect` symbols with zero URLs or hostnames; strings confirm strictly local Unix domain socket IPC (`btremoted_client` / `pcm_socket`) for voice remote PCM audio from `btremoted`. | Cleared (local IPC only). |
| `/vendor/bin/hw/fireos.hardware.mediametrics@1.0-service`, `fireos.hardware.drmprov@2.0-service`, `fireos.hardware.hdcp@1.0.so`, `libmediacodeclogger.so`, `libfos_mediacodeclogger_jni.so`, `/system/bin/mediametrics` | Zero network symbols (`socket`/`connect`/`getaddrinfo`/`SSL_connect`/`curl_easy_init`), zero URLs/domains, and zero open `/data/` eMMC file descriptors (Binder and local `logd` FDs only). | Cleared. Keep `/system/bin/mediametrics` running (`system_server` Watchdog dependency). |

---

## 11. Offline Audit: Fire OS 8.1.8.5 OOBE (`oobe.apk`), `FireTVKeyPolicyManager` & Remote Hardware

Offline DEX bytecode inspection of `/system/priv-app/com.amazon.tv.oobe`, `/system/framework/fosservices.jar`, `/system/system_ext/priv-app/com.amazon.tv.quicksettings.ui`, and `com.amazon.tv.settings.v2` settled all pre-OOBE retail bypass, button-lock, and remote-hardware questions on `karat`:

* **No Retail Userspace OOBE Skip Exists on `karat`:**
  * Third-party Fire TV Smart TVs run `assets/flowconfig/PrimaryFlow/smartTv.json` and pass `DeviceInfo.isSmartTV()` (unlocking Fast-Forward skips on `NetworkPage` and `AccountPageBase`). First-party Fire TV Sticks run `PrimaryFlow/smp.json`, which enforces `native_networkPage` and `native_accountPage` with no offline skip rule.
  * `LocalePage` remote key sequences dead-end on `karat`: `res/Il.json` (`Blue, Yellow, Blue, Green` — Hotel Mode for B2B Fire TV for Hospitality) is gated by `DeviceInfo.isHotelModeSupported()` / `isCommercialHospitalityTV`; `res/U7.json` (`Left, Back, Back, Right` — Store Mode) requires `isSmartTV()`, `com.amazon.store_mode_v2`, and `com.amazon.kor.demo` (not installed on `karat`).
  * `NonUserModeModal` still invokes `MAPAccountManager.registerAccount()` against Amazon's `registration_domain`.
  * `OOBEMultipageActivity`'s developer fast-skip is gated against `Build.TYPE == "user"`. **Do not** alter `ro.build.type` to `userdebug`/`eng`: doing so re-awakens dormant Lab126 debug/diagnostic receivers gated by `Build.IS_DEBUGGABLE` and risks Widevine/streaming client friction with zero upside once `com.amazon.tv.oobe` is disabled in TWRP.
* **Dual Userspace Lock Architecture (Why `service.sh` Asserts All Four Flags):**
  * `FireTVKeyPolicyManager` (`handleHomeKeyInteractive`, `handleLongPressOnHome`, `handleSearchEvent`, `isAppBlockListed`), `CustomAppLauncher` (`NAVIGATE_TO_RECENTS` + partner app buttons), `KeyMapManagerUtil`, and `KeySequenceEvent` all gate remote buttons on `global com.amazon.tv.oobe.RESTRICT_REMOTE_BUTTONS` (with `handleHomeKeyInteractive` also checking `global device_provisioned`).
  * `com.amazon.tv.quicksettings.ui` (`GlobalKeyHandler`, `StartBroadcastReceiver`, `UtilsKt.handleQSLaunchEvent`) and `com.amazon.tv.settings.v2` (`SettingsApplication.onCreate`) independently check `secure user_setup_complete` via `isOobeComplete()`, dropping the **Gear** button with `"Ignoring key event because OOBE is not complete."`.
  * Asserting all four flags written by `oobe.apk`'s `Utils.setSystemFlagsOnUserSetup()` inside `service.sh` (`device_provisioned=1`, `user_setup_complete=1`, `tv_user_setup_complete=1`, `com.amazon.tv.oobe.RESTRICT_REMOTE_BUTTONS=0`) unlocks every hardware button immediately after a clean TWRP wipe without ever running OOBE.
* **Smart Third-Party `HOME` Launcher Preservation (`service.sh`):** Rather than unconditionally forcing one hardcoded launcher on boot, `service.sh` inspects `cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME`. Any already-selected third-party launcher (e.g., ChillHub, LauncherTV) is preserved across reboots; fallback assignment only runs if `HOME` is empty or points to `*com.amazon.*` / `*FallbackHome*`.
* **QuickSettings Slide-Out Menu & Remote Hardware Footprint:**
  * `com.amazon.tv.quicksettings.ui` declares 10 internal tile/setting IDs (`qs_main`, `qs_info`, `qs_hidden_sound`, `qs_inputs`, `qs_picture`, `qs_profile`, etc.); the hidden ones are Smart TV HDMI/picture or Amazon profile panels inapplicable to `karat`. `StartQSUIActivity` is only an unused launcher wrapper—Gear invokes `OverlaySettingsService` directly via `SettingButtonPressReceiver` (Section 6.6).
  * The stock Kumquat Fire TV remote (`0171:0427`) is a low-power BLE GATT peripheral with no Wi-Fi radio and no autonomous device-profiling scanner. Push-to-talk mic audio streams over a proprietary BLE GATT characteristic consumed by `com.amazon.vizzini`/`blepa` (both neutralized), and no remote DFU updater packages remain enabled (`com.amazon.fireinputdevices` only provides keyboard layout/input device profiles).

---

## 12. Protected Components, Packaging Constraints & Empirical Runtime Traps

| Subsystem / Package | Constraint & Tarak Mitigation |
| :--- | :--- |
| `com.amazon.tv.parentalcontrols` | Registered in `/data/system/device_policies.xml` as `permission-provider="com.amazon.tv.parentalcontrols/.RestrictionsProvider"`. Protected by `PackageManagerService` against `pm disable` and resistant to `am force-stop`. Mitigated via `appops` (`RUN_IN_BACKGROUND ignore`, `RUN_ANY_IN_BACKGROUND ignore`), holds zero sockets, and is evicted automatically by `lmkd` under foreground app load. Do not `.replace`-mask. |
| `amazon.fireos` / `ArcusJobScheduler` (`#10495`) | `ArcusService.onStart()` crashes `system_server` at early boot if `ArcusJobScheduler` is disabled. Keep component enabled and cancel job `#10495` post-boot via `cmd jobscheduler cancel -u 0 amazon.fireos 10495`. |
| `com.amazon.webview.chromium` | Surgically disables 7 telemetry/crash components (`AWVMetricsService`, `AWVArcusService`, `AWVArcusContentProvider`, `MetricsUploadService`, `MetricsBridgeService`, `CrashReceiverService`, `AwMinidumpUploadJobService`) while keeping `SafeMode*`, `JsSandboxService0`, and `FileProvider` enabled so WebView rendering runs cleanly with zero `logcat` spam (Section 10). |
| `/system/bin/mediametrics` (`media.metrics`) | Monitored by `system_server`'s Watchdog. Verified zero network symbols/sockets and zero `/data/` file writes; leave running to avoid Watchdog reboots. |
| `com.amazon.tv.settings.v2` | Keep `.system.FallbackHome` enabled for Direct Boot CE storage unlock (`mUserLru: [0]`). Disable `.compliance.CTSDummySettingsHandler` so `android.settings.SETTINGS` routes cleanly to `TarakVizziniStub`. With `TarakVizziniStub` v5 installed (Section 6), the `com.amazon.vizzini.locale` `SecurityException` is eliminated and native Settings sub-menus open cleanly. |
| `ScanResultUtilCallback.onHashPII` | Calling `cmd wifi list-scan-results` triggers Lab126's MD5 PII obfuscator and an unsynchronized OpenSSL `HMAC_Update` race in `system_server`. `tk-wi` / `tk-net` bypasses it entirely via raw kernel `nl80211` (`iw`) beacons. |
| Android 11 FBE Two-Stage Clean-Flash (`encryption=Require`) & TWRP Sideload FIFO Lock | Stock Fire OS 8 `init.rc` and `init.usb.rc` enforce `encryption=Require` on `/data/misc` and `/data/adb`. Pre-creating `/data/adb` inside TWRP right after `twrp format data` before Android boots once triggers `ENOTEMPTY` and a recovery boot loop. Clean flashes therefore use a two-stage flow: flash `stock.bin` + `RS8185-3885-tz.zip` (rebooting straight back into recovery afterward so leftover TWRP sideload child processes never stall `twrp install` on `/tmp/twadbfifo`) + `magisk.zip`, boot once offline to OOBE so `init` FBE-encrypts `/data/misc` and `/data/adb`, then re-enter TWRP via `amonet`'s `boot-recovery.sh` to flash `Tarak-v2.5-FireOS8-TWRP.zip`. Backed by FBE guards (`if [ -d /data/misc ]`) in `update-binary`, `post-fs-data.sh`, `tk-kp`, and post-FBE `adb_keys` injection in `service.sh`. |
| Android 11 Toybox 0.8.3 `stty` (`-g` & `iuclc`) + Clean-Scan `awk` Bugs (`tk-wi` / `tk-net`) | Toybox `stty` exhibits two separate `termios` bugs on Fire OS 8: (1) `stty -g` round-trips corrupt `c_iflag`/`VMIN`/`VTIME`, and (2) entering raw mode (`stty -echo -icanon min 1 time 0`) flips **`iuclc` ON**, forcing the kernel PTY to lowercase every uppercase Wi-Fi password character and trigger `wpa_supplicant` `WRONG_KEY` failures. Additionally, `awk`'s `NR == FNR` skipped all scan rows on a clean `/data` with a 0-byte `$SAVED_FILE`. Fixed by preferring `/data/adb/magisk/busybox stty` with explicit `-iuclc` and cooked flags in `restore_tty()`, switching the scan printer to `FILENAME == sf`, upgrading `d` (forget) to accept numeric ID or exact SSID, and hardening `[a]` Net-ADB restart with `(trap '' HUP; sleep 1; stop adbd; start adbd) </dev/null >/dev/null 2>&1 &`. |
| `CustomAppLauncher` Offline Gate (`KEYCODE_RECENTS` & `btn_1`–`btn_4`) | Fire OS 8's `CustomAppLauncher` aborts `KEYCODE_RECENTS` and `amzns://` branded buttons when offline (`Launching Home Activity due to network issues.`) before `TarakVizziniStub` is invoked, whereas `Live TV` (`GenericKeyShortPressEvent`) has no network check. v2.5 resolves this via Layout B (`live_tv: SETTINGS_SEARCH`, `recents: SCREENSAVER`). |
| `AmbientManagerService` Boot #1 Dream Hijack (`IMessenger` vs. `IDreamService`) | Inside `fosservices.jar`, `AmbientManagerService.onStart()` gates registration on `isAmbientSupportedInternal()` -> `Settings.Secure` `amazon_ambient_enabled` (not `com.amazon.software.ambient`). Writing `amazon_ambient_enabled=0` only in `service.sh` runs *after* `system_server` starts, allowing `AmbientManagerService` to hijack `DreamManagerService` on Boot #1 and send `IMessenger` transactions to `com.android.dreams.basic/.Colors` (which expects `IDreamService`), wedging `mCurrentDreamToken` until reboot. Fixed in `post-fs-data.sh` by atomically pre-seeding `amazon_ambient_enabled="0"` into `/data/system/users/0/settings_secure.xml` (`0600`, `1000:1000`, `u:object_r:system_data_file:s0`) prior to `system_server` startup—requiring zero `karat_features.xml` overlay and guaranteeing Boot #1 offline burn-in protection. |
| Offline RTC & Clean-Flash Timezone (`GMT`) | `karat` has no battery-backed RTC (offline boots start at the ROM build date until Wi-Fi/NTP or `rdate` syncs), and bypassing OOBE with `auto_time_zone=0` leaves `persist.sys.timezone=GMT`. Set any IANA/Olson timezone immediately with zero reboot via `service call alarm 3 s16 <IANA_Zone>` (calling `IAlarmManager.setTimeZone()`). |
| TWRP `update-binary` `chmod 0644`, `tk-net` Symlink & Magisk App Flash | `update-binary` runs a blanket `find "$MODPATH" -type f -exec chmod 0644 {} +`, so v2.5 explicitly restores `chmod 0755 "$MODPATH/bin/"*` alongside `$MODPATH/system/bin/*` to keep `mount.exfat-fuse`, `mkfs.exfat`, and `fsck.exfat` executable. Rather than relying on `zip -y` (not consistently honored across TWRP `unzip` builds), `system/bin/tk-net` is omitted from the zip and created explicitly via `ln -sf tk-wi "$MODPATH/system/bin/tk-net"`. Because the Magisk app replaces `update-binary` with `module_installer.sh`, `Tarak-v2.5-FireOS8-TWRP.zip` must be flashed in **TWRP**. |
| `su <uid>` Storage Test False Negatives | Testing app access to `/storage/emulated/0/<LABEL>` via `su <uid>` produces false-negative `Permission denied` because Magisk `su` strips supplementary group `9997` (`everybody`). Verify cross-app storage access with real app launches (e.g., TiviMate / VFiles / MiXplorer). |
| `I/MediaCodecLogger`, `E/PactArcusHelper`, `I/AmazonProfileService` | In-framework/in-`system_server` log chatter with zero outbound sockets. `MediaCodecLogger` (`libmediacodeclogger.so`) writes are trapped in RAM `tmpfs` (`vitals.db`). `PactArcusHelper` and `AmazonProfileService` logs are benign caught exceptions/no-ops confirming `neopactservice` and Arcus are neutralized. |
| Idle Amazon Java Footprint | Only **two** active Amazon Java processes remain at idle: `com.amazon.imp` and `com.amazon.tv.inputpreference.service` (plus cached `parentalcontrols` until `lmkd` reclaims it). |

---

## 13. Platform Layering, Licensing Boundaries & v2.5 Release Parity

### 13.1 Software Layer & Licensing Separation on `AFTKRT` (`MT8696T`)
| Layer | Origin | License | Role on `karat` |
| :--- | :--- | :--- | :--- |
| **Linux Kernel & SELinux LSM (`security/selinux`)** | Linux / NSA origins (mainlined 2003) | **GNU GPLv2** | Kernel-level Mandatory Access Control (MAC) engine enforcing loaded policy; neutral mechanism, not vendor lock-in. |
| **Userspace SELinux (`libselinux`)** | SELinux Project | **Public Domain** (unencumbered, warranty disclaimer only—no EULA) | Userspace utilities and APIs (`chcon`, `restorecon`, context lookups). |
| **Android 11 Platform Base (`plat_sepolicy.cil`)** | Google / AOSP | **Apache 2.0** | Core Android runtime, framework, and baseline platform SELinux domains under Treble separation. |
| **Fire OS 8 Vendor & Userland Layer** | Amazon / Lab126 + MediaTek | **Proprietary** | Locked bootloader, vendor SELinux policy (`vendor_sepolicy.cil`), OEM telemetry/OTA daemons, and launcher/UI restrictions. |

Open-source standalone media OS alternatives (such as CoreELEC on Amlogic or LibreELEC) do not support `MT8696T`. Tarak operates strictly on-device against first-party telemetry, OTA, and UI restrictions in the proprietary Fire OS 8.1.8.5 layer while preserving the underlying GPLv2 Linux/SELinux and Apache 2.0 AOSP security architecture.

### 13.2 Verified v2.5 Release Artifacts (`SHA256SUMS.txt` Summary)
Built via `build_v2.5_release.sh` with automated privacy, FBE-safety, Layout B, `tk-wi` identity/DNS, `tk-bt` `--ble`, `tk-pm` AppOps/DreamService, `post-fs-data.sh` Ambient pre-seed, and `service.sh` Privacy/mDNS/screensaver stage assertions (strictly excluding private/runtime files `adbkey.pub`, `tk_fw_rules.conf`, `tk_ex_noboot`, `tk_wi_powersave`, `tk_wi_identity`, `tk_wi_mdns_on`, and `tk_pm_timeout` from the public TWRP zip, while preserving any existing copies on device across in-place TWRP dirty flashes):

| Artifact (`tarak_release_v2.5/`) | Verified SHA-256 |
| :--- | :--- |
| `Tarak-v2.5-FireOS8-TWRP.zip` (`560,483` B) | `c54d89d224b93b3019ee1fa531b9bba64adae2b6a1757bd4445d3493965805db` |
| `tarak_v2.5_golden_master.tar.gz` (`549,178` B) | `2502d63dc820b22451298530dc1ac3d16013e30ec46d204ff7acb9d9bbef5f79` |
| `build_exfat_tools_on_device.sh` (`5,052` B) | `46b1bca7b25ed22076e5cae13d2f18b7170d1732ca0e5b4ad33266cb0cc23306` |
| `src/post-fs-data.sh` (`3,326` B) | `49ee8debc56983d80a49d12364b60d778b936aaf522d7777ac19b8f16a235afd` |
| `src/service.sh` (`22,922` B) | `5ea5076a927bce7b09264cbf71f846d1a14168d8ef29adc6d2e6a84e24235cdc` |
| `src/tk-ex` (`32,582` B) | `be4d52a1467a7830248b3ed197da6b916da76e61ade3a1a81da3fe4031ba8557` |
| `src/tk-wi` (`28,837` B) | `def70dc6e51f82771b4985b15da2645ebef159113030790a4e2c6827a74e5c27` |
| `src/tk-fw` (`21,106` B) | `4604ddde6c848250982e7315fc061f9168bf74143d12427a1bd0105aa194512a` |
| `src/tk-bt` (`972` B) | `1b3033dfbd6da8851093437264ceb184cfbf2b063c29cbfae43af5dd6cc69779` |
| `src/tk-pm` (`18,661` B) | `6db82f18e3f10807640d843e84df348dff968b6625823ce372bfcf7c58411db1` |
| `src/vizzini_stub/TarakVizziniStub.apk` (`8,330` B) | `bf8f04ea17c2e166135ee54300ea0f0017c930429d1cf3fc8eb1f72b52abc583` |
| `src/vizzini_stub/tarak_buttons.json` (`928` B) | `d01dded2fa0fba6e70e65728a00a57b1d3f2d46a41eb9955bc43d71ec3648ae6` |
| `src/tarak.jar` (`15,427` B) | `f5e044b413d8c34cf88bcdba9f5797e8e9db53f4742e319deee305a2fa5b97fb` |

---

## 14. Candidate Properties Catalog (Extracted, Currently Unset)

The following property keys were extracted offline from `/system/framework/fosservices.jar` and `/system/bin/logd`. All returned empty (`[]`) via `getprop` on Fire OS 8.1.8.5 and were **intentionally left unset** in v2.5 pending bytecode default verification in future builds.

| Property Key | Source Binary | Suspected Purpose |
| :--- | :--- | :--- |
| `persist.sys.fwk.sideloadmetric` | `fosservices.jar` | Sideloaded APK launch/install metric emission toggle. |
| `persist.amazon.verify.on.launch` | `fosservices.jar` | Package verification check on app launch. |
| `persist.sys.perfdiag.enabled` | `fosservices.jar` | Framework performance diagnostics toggle. |
| `persist.background_lmk_logs` | `fosservices.jar` | Background low-memory-killer diagnostic logging. |
| `persist.wifi.hb_metric_period` / `persist.wifi.log_metric_period` | `fosservices.jar` | Wi-Fi heartbeat and metric logging intervals. |
| `debug.wifi_verbose_logging_enb` | `fosservices.jar` | Verbose Wi-Fi logging toggle. |
| `persist.eve.config_group` / `persist.eve.test_remote_config` | `fosservices.jar` | Eve telemetry remote config overrides (obsoleted by `eve_feature.xml` stub). |
| `ro.dropbox.age` / `ro.dropbox.max.files` / `ro.dropbox.quota.kb` / `ro.dropbox.sync.time` | `fosservices.jar` | DropBox retention and sync ceilings (obsoleted by `logd_features.xml` stub). |
| `ro.logd.archive.size` / `ro.logd.archive.timeout` / `ro.logd.chunk.size` / `ro.logd.chunk.timeout` | `/system/bin/logd` | Native `logd` archive/chunk rotation thresholds (mitigated via RAM `tmpfs` + hourly janitor). |
| `persist.logd.spam.count` / `persist.logd.spam.throttle` / `persist.logd.spam.time_ms` | `/system/bin/logd` | Native `logd` `SPAM_DETECTOR` throttling thresholds. |

---

## 15. Repeatable Discovery Playbook (Future Fire OS 8.x Updates)

When auditing a new Fire OS OTA image before adapting Tarak beyond `8.1.8.5`:

1. **Audit `init` `.rc` Property Kill Switches:**
   ~~~bash
   adb shell "su -c 'grep -rnE -A 2 \"^on property:\" /system/etc/init /system_ext/etc/init /vendor/etc/init 2>/dev/null | grep -B 1 -A 1 -E \"(stop |start )\"'"
   ~~~
2. **Audit New Feature XMLs (`/etc/permissions/`):**
   ~~~bash
   adb shell "su -c 'grep -rnE \"<feature[[:space:]]\" /system/etc/permissions /system_ext/etc/permissions 2>/dev/null | grep -iE \"amazon|fireos|metric|vital|diag|logd|minerva|arcus\" | sort'"
   ~~~
3. **Inspect Live File Descriptors, Logcat Chatter & Wi-Fi Watchdog Stability:**
   ~~~bash
   adb shell "su -c 'ls -l /proc/\$(pidof logd)/fd | grep /data/; printf \"wpa_supplicant=%s CMD_START_CONNECT=%s\n\" \"\$(pidof wpa_supplicant)\" \"\$(dumpsys wifi 2>/dev/null | grep -c CMD_START_CONNECT)\"; logcat -d -v tag | awk -F: \"{print \\\$1}\" | sort | uniq -c | sort -rn | head -n 25'"
   ~~~
4. **Verify OTG Host Mode, `fuseblk` SELinux Policy & Zero Denials:**
   ~~~bash
   adb shell "su -c 'grep -oE \"y_cable=[0-9]+|usb_extconn=[0-9]+\" /proc/cmdline; grep -n \"genfscon fuseblk\" /vendor/etc/selinux/vendor_sepolicy.cil; dmesg | grep -i \"avc: denied.*fuseblk\" || echo 0_FUSEBLK_AVC_DENIALS'"
   ~~~
5. **Offline `fosservices.jar` Inspection (Zero Device Risk):**
   Pull `/system/framework/fosservices.jar` (`adb pull /system/framework/fosservices.jar /tmp/fosservices.jar`) and inspect DEX strings or static field tables offline using Python rather than guessing Intent extras or property names on a live device:
   ~~~bash
   unzip -p /tmp/fosservices.jar '*.dex' | strings \
       | grep -E '^(persist|ro|sys|debug)\.[a-zA-Z0-9._-]+$' | sort -u
   ~~~
6. **Post-Bootloop Forensics in TWRP:**
   If any early-boot change (including `priv-app` permission whitelisting under `ro.control_privapp_permissions=enforce`) triggers recovery, always read `/sys/fs/pstore/console-ramoops-0` inside TWRP before rebooting—it preserves the exact kernel/`init` panic line that triggered recovery.
