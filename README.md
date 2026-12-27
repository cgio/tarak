# Tarak (v2.5) — First-Party Surveillance Neutralization, External exFAT Storage, Configurable Hotkeys, Native Settings, Bluetooth, Wi-Fi, Package Manager & Firewall Suite
**Target Hardware:** Amazon Fire TV Stick 4K Max 2nd Gen (`karat` / `AFTKRT` / **Fire OS 8.1.8.5** / Android 11 API 30)
**Companion Reference:** See `TECHNICAL_REFERENCE.md` for reverse-engineered Fire OS 8 internals, decoded `fosservices.jar` and `oobe.apk` controls, `TarakVizziniStub` v5 and `TarakBtHelper` Binder-handoff architectures, static `libfuse3` / `exfatprogs` on-device chroot compilation, `tk-ex` namespace internals and live `11200000.xhci` OTG recovery, native `adbd` Wi-Fi vs. loopback behavior, `connac2x` Wi-Fi Keep-Awake ARP mechanics, identity/mDNS boundaries (and why `ro.product.model` and `wlan0` MAC spoofing are skipped), `tk-pm` AppOps/DreamService internals, the Android 11 FBE two-stage clean-flash rules, the `tk-wi` Toybox `stty` (`-g` / `iuclc`) & empty-saved-list fixes, the Kumquat remote broadcast/offline-gate audit, the WebView/HAL dependency audit, `tk-fw` static/conntrack burst-watch internals, empirical boot/runtime traps, and future-build discovery commands.
**Release Archives & Checksums (SHA-256 — see `SHA256SUMS.txt` for the full release manifest):**
* `Tarak-v2.5-FireOS8-TWRP.zip` *(flash this in TWRP — self-contained installer with `update-binary`)*: `c54d89d224b93b3019ee1fa531b9bba64adae2b6a1757bd4445d3493965805db`
* `tarak_v2.5_golden_master.tar.gz` *(optional reference/audit archive — raw `/data/adb/modules/tarak` snapshot with personal/runtime files stripped; not flashed in TWRP)*: `2502d63dc820b22451298530dc1ac3d16013e30ec46d204ff7acb9d9bbef5f79`
* `exfat_bin/mount.exfat-fuse`: `f8ac754c368958ddb97dda3d567eeef97cc8b4fb7d8adfb6a24404453d3e15b7`
* `exfat_bin/mkfs.exfat`: `48549c59c94edf19416e23e7d46dcd1f60b8af0641cd20b53edb2513e2410020`
* `exfat_bin/fsck.exfat`: `9349a9a99d847be77aeb6696855b5c0d738d4449a5cf595dffa7d38e6a0544b1`

## 1. Purpose & Architecture
Standard "system hardening" focuses on external threat actors while leaving the device vendor's internal surveillance apparatus intact. Tarak is engineered specifically for **Fire OS 8.1.8.5** on `karat` to dismantle Amazon/Lab126's first-party living room telemetry, persistent cloud sockets, eMMC log wear, and behavioral data collection so the hardware operates purely as a local media platform.

**Appliance Interoperability & Longevity:** Tarak turns a locked-down living-room streaming stick into a quiet, interoperable local media appliance. It restores standard cross-platform compatibility that Fire OS 8 omits or restricts—standard external `exFAT` storage compatible with Linux, Windows, and macOS, standard AOSP Bluetooth HID/A2DP pairing, standard Android 11 Private DNS (DoT), and third-party launchers, keyboards, and media players—while shifting write churn off internal flash and making a TV viewed at a comfortable distance a practical alternative to close-range phone and tablet screens:

* **Lab126 Daemon & Persistent APK Neutralization:** Masks six persistent/privileged APKs via Magisk `.replace` overlays—`com.amazon.tcomm` (persistent outbound connections to Amazon's Ashburn infrastructure), `com.amazon.vizzini` (Alexa voice/SIM persistent process), `whad_app` (Lab126 Whisperplay/ad-hoc mesh), `com.amazon.tv.mattercohost`, `com.amazon.neodelegate` (`/system/app/com.amazon.neo.delegateservice`), and `com.amazon.tifobserver` (`/system/system_ext/priv-app/TIFObserverService`), completely evicting `com.amazon.device.services` from RAM. Halts native init daemons including `perfstatsd` (natively via `persist.perfstats.enable=0` in `system.prop`), `whad_cc`, `neo-coordinator`, `neo-init`, `perfmonitord`, `inlocservice`, `integrity_logger`, `wlan_stats`, and `smarthomed`.
* **Feature-Flag XML Neutralization (`/system_ext/etc/permissions/`):** Stubs 12 standalone Lab126 telemetry, diagnostics, and ad-ID feature XMLs via Magisk (`eve_feature.xml`, `amazonsignalcatcher_feature.xml`, `perfstats_feature.xml`, `inloc_features.xml`, `adep_features.xml`, `advertisingidmanager_features.xml`, `logd_features.xml`, `wifidiags_features.xml`, `com.amazon.ceviche.xml`, `com.amazon.drcs.xml`, `com.amazon.neo.minerva.xml`, and `amazonsensormanager_remote_discovery_features.xml`), cleanly disabling `Eve`, `SignalCatcher`, and `AmazonDropBoxManagerService` log-zip ingestion at boot.
* **Zero-Wear Flash Protection & RAM Janitor (`service.sh`):** Remounts Amazon's loopback `/data/metrics` virtual partition read-only and redirects Lab126's patched `logd` archive/SQLite writers (`/data/logd` and `/data/vitals`) onto post-boot RAM-backed `tmpfs` mounts (`4M` and `8M`, initialized after Android's `post-fs-data` FBE encryption check via a clean `logd` restart) so `vitals.db` and `Log.*.zip.tmp` never wear eMMC storage. A lightweight detached hourly janitor (tracked via `/dev/tarak_sweep.pid`) prunes finalized `/data/logd/*.txt.zip` archives while leaving active `.tmp` descriptors untouched, capping RAM usage below ~1 MB indefinitely.
* **System-Wide Package, Component, WebView, `WifiDiags` & `NetWatchDog` Clamping (`service.sh`):** Disables 145 non-core Amazon, Fire OS, and TTS packages across OTA update services, OOBE registration gates, Minerva/Arcus/Ceviche metrics and log-zipping daemons (`com.amazon.dp.logger`, `com.amazon.ssm`), cloud API routing (`com.amazon.tv.routing`), Alexa/ACR/Smart Home, ads/shopping/Appstore enforcers, LAN cast/Fling/DIAL listeners, first-party media/ambient/screensaver apps, and unauthenticated crash loops (`com.amazon.franktvinput`, `com.amazon.device.sync*`). Surgically disables 7 telemetry/crash components inside `com.amazon.webview.chromium` (`AWVMetricsService`, `AWVArcusService`, `AWVArcusContentProvider`, plus the 4 hidden Chromium services `MetricsUploadService`, `MetricsBridgeService`, `CrashReceiverService`, and `AwMinidumpUploadJobService`) with zero `logcat` spam while keeping Chromium rendering and `SafeMode` initialization intact; cancels `amazon.fireos` Arcus job `#10495` post-boot; restricts `DevicePolicyManager`-protected `com.amazon.tv.parentalcontrols` via `appops`; muzzles `NetWatchDog` via `com.amazon.echo.csm.oobe.action.OOBE_STARTED` (preventing its 36-minute Wi-Fi radio reset loop); and cleanly exits `WifiDiagsUtil` (`action=exitingWifiDiags`) via delayed post-Wi-Fi broadcasts (`SET_PERFORMHTTPTEST`, `SET_PERFORMPINGTEST`, `SET_ENABLEWIFIDIAGS` with `--ez val false`, followed by `STOP_WIFI_DIAGS`).
* **Global Telemetry Sinkhole & On-Demand Firewall (`hosts` + `tk-fw`):** Ships 42 empirically verified core `/system/etc/hosts` sinkhole entries blocking Amazon captive probes/diagnostics, third-party Firebase/Crashlytics/Analytics/Ads collectors, native C++ Silk and Google Safe Browsing endpoints compiled into `libwebviewchromium.so` (which component disables alone cannot stop), and Fire TV OTA/Arcus/device-config failsafe domains—without interfering with arbitrary wallpaper or streaming hosts. Pairs with `tk-fw`, an on-demand zero-daemon CLI for static APK endpoint scanning, live IPv4/IPv6 per-app socket observation, live per-app `CONNMARK`/`nf_conntrack` burst capture (`[w]` / `--watch`, zero external DNS queries), live in-place user `hosts` blocking (preserving Magisk's bind-mount inode), and persistent `iptables`/`ip6tables` + `xt_owner` IP/UID rules restored at boot.
* **Static `exFAT` External USB Toolkit & Zero-Daemon Auto-Mount (`tk-ex` + `bin/`):** Fire OS 8's kernel on `karat` omits native `exFAT` and `NTFS` drivers, restricting stock `vold` portable mounts to FAT32 (4 GiB − 1 byte file ceiling). Tarak v2.5 bundles three bit-for-bit reproducible, statically linked ARMv7 (`armeabi-v7a`) PIE binaries compiled natively on-device inside an Alpine `3.23.8` chroot (`mount.exfat-fuse` from `relan/exfat` v1.4.0 + `libfuse3`, plus `mkfs.exfat` and `fsck.exfat` from `exfatprogs` 1.4.5) under `/data/adb/modules/tarak/bin/`. Driven by `/system/bin/tk-ex` (self-elevating into PID 1's global mount namespace via `su -mm`), external exFAT (and unencrypted `ext4` fallback) drives auto-mount via a one-shot `service.sh` boot hook (`tk-ex mount --boot`, toggleable via `tk-ex boot off`) at `/storage/emulated/0/<LABEL>` with direct-bind true capacity reporting, stock SELinux `u:object_r:fuseblk:s0` labeling (zero `avc: denied` hits, zero custom `magiskpolicy` rules), multi-drive USB hub coexistence, ~176 KB–760 KB RSS per mounted drive with 0% idle CPU, verified >4 GiB (`7.4 GiB` / `7.98 GB`) exFAT streaming and background UTF-8 DVR recording across sleep, orphaned FUSE stale-mount cleanup, opt-in `tk-ex reset-usb` xHCI host-controller recovery, read-only/repair `fsck.exfat`, and strict safety-gated on-device whole-disk `-P mbr` formatting.
* **Native Settings Recovery, Configurable Remote Hotkeys & Opt-In Chord Screenshots (`TarakVizziniStub.apk` v5):** Ships an 8.1 KB Magisk `priv-app` (`/system/priv-app/TarakVizziniStub/TarakVizziniStub.apk`, `versionCode=5`, `targetSdkVersion=30`) paired with `/system/etc/permissions/privapp-permissions-tarak.xml`. Its no-op `ContentProvider` satisfies `com.amazon.vizzini.locale` and `com.amazon.vizzini` so `com.amazon.tv.settings.v2` sub-menus open cleanly without Alexa telemetry, while its zero-daemon `RecentsTrampolineActivity` routes **Live TV** (`livetv://`, defaulted to offline-capable full `SETTINGS_SEARCH`), **Overlapping-Squares** (`NAVIGATE_TO_RECENTS`, defaulted to `SCREENSAVER`), third-party launcher **Settings** tiles (`android.settings.SETTINGS`, after disabling Amazon's dead-end `CTSDummySettingsHandler`), and the **bottom four corporate buttons** (`amzns://`) through a live-editable `/sdcard/tarak_buttons.json` config supporting pipe fallback chains (e.g., `ar.tvplayer.tv|SETTINGS_SEARCH`), instant **Screensaver** (`Somnambulator`), silent one-press **Sleep**, silent lossless **`SCREENSHOT`** (`screencap -p` PNGs with millisecond timestamps and atomic `.tmp` rename), and generic in-memory **`CHORD:<group>:<ACTION>`** two-button combos (`chord_ms: 500`, disabled by default).
* **Lightweight AOSP Screensaver & Boot #1 Burn-In Protection:** Pre-seeds `amazon_ambient_enabled=0` into `/data/system/users/0/settings_secure.xml` during `post-fs-data` (before `system_server` initializes) so `AmbientManagerService` never registers, letting AOSP's built-in rainbow daydream (`com.android.dreams.basic/.Colors`) own automatic 5-minute idle burn-in protection (`screen_off_timeout=300000`, 20-minute sleep cutoff `sleep_timeout=1200000`) offline from Boot #1 with no reboot required.
* **Direct Boot (`{0=0}`) Unlock & Smart Launcher Preservation:** Retains `com.amazon.tv.settings.v2/com.amazon.tv.settings.v2.system.FallbackHome` enabled (while clamping telemetry/sync receivers across `settings.v2`, `imp`, and `quicksettings.ui`) so Credential Encrypted (CE) storage unlocks cleanly at boot. `service.sh` asserts all four OOBE completion and remote-unlock flags (`device_provisioned=1`, `user_setup_complete=1`, `tv_user_setup_complete=1`, `com.amazon.tv.oobe.RESTRICT_REMOTE_BUTTONS=0`) and respects whichever third-party `HOME` launcher you configure (such as ChillHub or LauncherTV), falling back automatically only if `HOME` is unset or reverts to Amazon.
* **Self-Contained Early USB + Native Wi-Fi ADB, DSN Isolation & Root Shell Provisioning (`post-fs-data.sh`, `service.sh` & `tk-kp`):** Replaces standalone early-ADB modules by forcing `sys.usb.config=adb` prior to Zygote initialization (guarded in `service.sh` so active ADB sessions are never bounced, and verified fully compatible with USB OTG Host mode), asserting `adb_enabled=1` and `adb_allowed_connection_time=0` in `Settings.Global`, injecting the workstation's `adbkey.pub` into `/data/misc/adb/adb_keys` (`0640`, `adb_keys_file`), preventing hardware serial leaks over LAN mDNS wireless debugging broadcasts (on a clean flash, Android derives `persist.adb.wifi.guid=adb-0000000000000000-<random6>` directly from the masked zeros; on in-place upgrades, `service.sh` forces `adb-0000000000000000-tarak`), and pre-authorizing `com.android.shell` (`UID 2000`) and `com.tarak.vizzinistub` inside Magisk's SQLite policy database. Paired with Fire OS 8's native `/init.mt8696.rc` `service.adb.tcp.port=5555` boot property, both USB and remote PC-to-Stick Wi-Fi ADB (`adb connect <IP>:5555`) work silently on every boot with zero on-screen prompts.
* **Lab126-Free Classic BR/EDR & BLE Bluetooth Pairing (`tarak.jar` / `tk-bt` + `TarakBtHelper.apk`):** Replaces Amazon's broken `ControllersAndBluetoothActivity` and `com.amazon.device.blepa` stack with a standalone AOSP Dalvik utility (`tarak.jar`, updated in v2.5 with accurate `classifyPeripheral` Class of Device bitmask handling so Fire TV remotes report as `REMOTE` rather than `GAMEPAD`) paired with a lightweight, open-source 7.5 KB instrumentation helper (`TarakBtHelper.apk`, auto-installed on first launch, zero idle RAM). Using `IActivityManager.startInstrumentation()`, `TarakBtHelper` acquires a real AMS `ProcessRecord` to capture full Classic BR/EDR Inquiry + Remote Name Request results (bypassing Android 11's `BroadcastQueue` drop of standalone `app_process` receivers) and hands live `IBluetoothHidHost` and `IBluetoothA2dp` binders back to `tk-bt` (UID 1000) across cold boots and Bluetooth restarts.
* **Unhashed Kernel Wi-Fi, Ethernet & Network ADB Manager (`tk-wi` / `tk-net`):** Bypasses Lab126's `ScanResultUtilCallback.onHashPII` SSID/BSSID obfuscation filter—and avoids its unsynchronized OpenSSL `HMAC_Update` race condition in `system_server`—by reading raw 802.11 beacon frames directly from the Linux kernel `nl80211` (`iw`) interface. Uses Magisk's `busybox stty` with explicit `-iuclc` and cooked-mode TTY restoration (immune to Android 11 Toybox 0.8.3 `stty -g` corruption and raw-mode uppercase-to-lowercase mangling), renders cleanly with zero saved profiles, exits cleanly on terminal disconnect, and provides a full CLI dashboard for 2.4GHz/5GHz Wi-Fi connections, masked `*` password entry, saved profile switching/forgetting (by ID or SSID), USB OTG Gigabit Ethernet (`eth0`, e.g., Realtek `r8152`) status, provider-agnostic system-wide **Private DNS (DoT)** management with live TLS verification (`[n]`), **Wi-Fi Keep-Awake** (`[p]`, `power_save off` enabled by default to eliminate idle `connac2x` ARP/`No route to host` drops), and HUP-safe Network ADB (`TCP:5555`) toggling.

### Architecture, Licensing Boundaries & Platform Context
To accurately describe what `tarak` modifies—and what it does not—it helps to separate the software layers running on the `AFTKRT` (`karat` / MediaTek `MT8696T`) platform:

| Layer | Origin | License | Role on `karat` |
|---|---|---|---|
| **Linux Kernel & SELinux LSM (`security/selinux`)** | Linux / NSA origins (mainlined 2003) | **GNU GPLv2** | Kernel-level Mandatory Access Control (MAC) engine. Enforces whatever policy is loaded; neutral mechanism, not vendor lock-in. |
| **Userspace SELinux (`libselinux`)** | SELinux Project | **Public Domain** (unencumbered, warranty disclaimer only—no EULA) | Userspace utilities and APIs (`chcon`, `restorecon`, context lookups). |
| **Android 11 Platform Base (`plat_sepolicy.cil`)** | Google / AOSP | **Apache 2.0** | Core Android runtime, framework, and baseline platform SELinux domains under Treble separation. |
| **Fire OS 8 Vendor & Userland Layer** | Amazon / Lab126 + MediaTek | **Proprietary** | Locked bootloader, vendor SELinux policy (`vendor_sepolicy.cil`), OEM telemetry/OTA daemons, and launcher/UI restrictions. |

#### Why Root-Level Administration Is Necessary on `MT8696T`
* **No Drop-In Alternative OS:** At the time of `tarak`'s development, open-source media OS alternatives such as **CoreELEC** (Amlogic-specific) and **LibreELEC** do not support the MediaTek `MT8696T` Fire TV Stick 4K Max (2nd Gen).
* **Owner Control of Purchased Hardware:** Because no alternative operating system can be flashed in place of Fire OS 8 on this hardware, gaining local root access and applying targeted system-level configuration is the only practical mechanism for a device owner to administer hardware they purchased and determine which services run on it.
* **Scope & Licensing Boundary:** `tarak` is a local, user-initiated system administration module for personally owned hardware. It operates strictly on-device against first-party telemetry, OTA, and UI restrictions sitting in the proprietary Fire OS 8 layer while preserving the underlying Linux/SELinux (GPLv2) and AOSP (Apache 2.0) security architecture. Upstream open-source and public-domain components remain governed by their own licenses rather than downstream device terms.
* **Interoperability & Security Research Basis:** Tarak is developed through independent on-device inspection of legally owned hardware for local system administration, cross-platform peripheral and software interoperability (USB `exFAT`, standard Bluetooth profiles, AOSP screensavers, third-party launchers/input methods), and first-party privacy/security auditing (documented in `TECHNICAL_REFERENCE.md`).
* **Clean-Room Distribution Boundary:** This repository contains original shell scripts, clean-room Java/APK utilities (`TarakVizziniStub`, `TarakBtHelper`, `tarak.jar`), configuration files, and documentation—plus statically linked open-source `exFAT` utilities (`relan/exfat` and `exfatprogs`) built reproducibly via `build_exfat_tools_on_device.sh`. No proprietary Amazon/Lab126 firmware images, APKs, JARs, keys, or vendor binaries are redistributed here; all system overrides occur strictly at runtime on hardware already running its owner's factory-installed OS.

### Known Limitations & Intentional Trade-Offs
Before flashing, note the deliberate boundaries of running Fire OS 8 without Amazon's cloud stack:
* **Firmware Specificity (`8.1.8.5`):** Tarak is engineered and verified specifically against **Fire OS 8.1.8.5** on `karat`. Because Lab126 tightly couples system services and permissions across vendor layers, even a single firmware point-step can shift internal hooks and require targeted adjustments to Tarak; treat Tarak and `TECHNICAL_REFERENCE.md` as a documented model if adapting to another build.
* **Frozen OS Baseline (`8.1.8.5`) & Security Maintenance:** Because Tarak blocks monolithic Amazon OTA updates to preserve bootloader/root control and prevent telemetry re-injection, the underlying Fire OS `8.1.8.5` (Android 11 / API 30 / Linux 5.10) base remains frozen unless adapted to a newer rootable build. In practice, keep the device behind a standard NAT router, keep Network ADB toggled off via `tk-wi` (`[a]`) when not actively administering the Stick, and keep user-facing network parsers (browsers such as TV Bro/GeckoView and media players) updated independently via APK. Users who wish to audit upstream vulnerabilities against this frozen base can track the [Android Security Bulletins](https://source.android.com/docs/security/bulletin) (Android 11 / AOSP) and [MediaTek Product Security Bulletins](https://corp.mediatek.com/product-security-bulletin) (`MT8696T`), using `TECHNICAL_REFERENCE.md` as a map if porting or patching locally.
* **No Software "Shut Down" (Intentional Omission):** Tarak deliberately omits a software power-off button or hotkey. Because a Fire TV Stick has no physical power button and Bluetooth is completely dead when powered off, the remote cannot wake a truly powered-off Stick—making a software shutdown easy to mistake for a bricked device. Use **Sleep** (via Settings Search or a mapped hotkey) for standby, or **physically unplug USB power / flip a switched outlet strip** when not in use for true zero-power isolation.
* **No Amazon Cloud Ecosystem:** Amazon Appstore, Prime Video/Music, Alexa voice & Mic button, Smart Home/Matter (`mattercohost`), Whisperplay/DIAL/Fling casting, and Amazon ambient screensavers are permanently neutralized. Sideload standalone Android TV apps (or an independent store/updater) via ADB.
* **Native Settings Sub-Menus:** Native Settings **Applications** (`ApplicationsActivity`) opens blank with Amazon's app-management hooks disabled—and minimal third-party launchers (such as LauncherTV) often omit app-management panels as well—so use **`tk-pm`** (Section 7) for app lifecycle, self-update/USB permissions, default launcher, and screensaver management. Native **Controllers & Bluetooth** pairing is inactive (use **`tk-bt`**, Section 3).
* **Hardware Identity Boundaries (`ro.product.model` & `wlan0` MAC — Intentionally Unmodified):** Tarak neutralizes the hardware DSN (`0000000000000000`), silences idle `mdnsd` (`UDP:5353`), and lets you customize discoverable Device/Bluetooth/LAN names via `tk-wi` (`[i]`), but deliberately leaves `ro.product.model` (`AFTKRT`) and the `wlan0` hardware MAC untouched:
  * **Why `ro.product.model` stays `AFTKRT`:** Hardware Widevine L1 keys and `system_id` live in MediaTek TrustZone/RPMB; streaming apps (e.g., Netflix/Disney+) cross-check `Build.MODEL` against those TEE keys, and Fire OS 8 Dolby/HDR/audio HALs branch on `AFTKRT`/`karat`. Spoofing the model risks SD DRM downgrades or HAL instability. On the LAN, `ro.product.model` is never broadcast passively—only open Network ADB (`TCP:5555`) exposes it, which you can toggle off anytime via `tk-wi` (`[a]`).
  * **Why `wlan0` MAC spoofing is skipped:** Fire OS 8's framework disables connected MAC randomization (`isMacRandomizationOn=false`), and `iw phy0 info` confirms the MediaTek SDIO `wlan` driver does not advertise runtime MAC randomization. Forcing `wlan0` MAC overrides risks MediaTek reconnect drops and breaks router static DHCP leases and Wi-Fi ADB IP targeting.
* **Remote Wi-Fi ADB vs. On-Device Loopback ADB:** Remote PC-to-Stick ADB over Wi-Fi (`adb connect <IP>:5555`) works natively out of the box with no extra Magisk module. What Lab126 restricted in stock `adbd` is strictly *on-device* loopback ADB (`127.0.0.1` from local apps running on the Stick itself); if you ever rely on an on-device app that requires local `127.0.0.1` ADB, pair Tarak with a separate local-ADB fix module.
* **External USB OTG Hardware Requirements:** OTG Host mode (`y_cable=1`) requires a properly wired Micro-USB OTG Y-cable and adequate 5V power headroom (cheap or poorly wired adapters fail to assert host mode or trigger brownout loops—see Section 6). Third-party apps that do not automatically hold All Files Access may need a one-time `appops` grant because Fire OS 8 omits `DocumentsUI`.
* **Bluetooth Reconnect & Multipoint Behavior:** `tk-bt` runs on demand with zero background polling daemon. Bonded HID controllers/remotes and A2DP headphones automatically reconnect when they wake and page the Stick (and return audio gracefully to TV HDMI when powered off or placed back in their case). If multipoint earbuds grab a nearby phone or tablet after a Stick reboot, run `c <MAC>` inside `tk-bt` to pull the A2DP audio link back to the Stick on demand.
* **DRM Screenshot Boundaries:** Standard Android TV UI, launchers, and unencrypted video capture losslessly via `SCREENSHOT`, while hardware Widevine L1 DRM video layers render black in SurfaceFlinger by design.
* **TWRP-Only Zip & Factory Resets:** `Tarak-v2.5-FireOS8-TWRP.zip` uses a custom TWRP `update-binary` (for `/tmp/adbkey.pub` ingestion, `bin/` permissions, and the `tk-net` symlink) and must be flashed from **TWRP**, not from inside the Magisk app. Never trigger Factory Reset from inside Android Settings (`My Fire TV`); always wipe and re-provision via **TWRP** (Section 2).

---

## 2. Provisioning: Clean Install via TWRP (`TWRP -> SU`)

Retail Fire OS 8.1.8.5 (`karat`) seals all userspace OOBE skip paths (`PrimaryFlow/smp.json` enforces network and account registration with no offline bypass, while `FireTVKeyPolicyManager` and `QuickSettingsUI` lock out Home, Recents, Hold-Home, and Gear until OOBE completes). Once a retail unit has been taken through initial temp-root -> persistent root + TWRP installation, this workflow flashes a clean `8.1.8.5` baseline and eliminates OOBE, Amazon registration, VoiceView workarounds, and separate early-ADB modules altogether.

By wiping the device clean in TWRP and installing Magisk plus `Tarak-v2.5-FireOS8-TWRP.zip` prior to first boot, ADB communication and root shell access are established automatically, all four OOBE completion/button-unlock flags are asserted on boot, and Amazon's telemetry daemons are neutralized before OS initialization.

### Why Tarak Pre-Seeds `adbkey.pub` in TWRP
On a normal Android device, connecting via ADB for the first time triggers an on-screen *"Allow USB debugging?"* popup that you must click with a paired remote. However, on a freshly wiped Fire Stick running Tarak:
1. Amazon's Out-Of-Box Experience (`com.amazon.tv.oobe`) and stock launcher are disabled so the device never phones home to Amazon.
2. Because OOBE is disabled, the remote is not yet paired on first boot, meaning you cannot click an on-screen USB debugging or Magisk Superuser popup (and no UI is running to display it).

To solve this, you push your PC's public ADB key (`adbkey.pub`) into TWRP's `/tmp` folder during installation. Tarak's installer copies that key into Android's trusted keyring (`/data/misc/adb/adb_keys`) before the OS boots for the first time, and `service.sh` pre-grants root access to `adb shell` (`UID 2000`)—giving your PC immediate, pre-authorized root ADB access on first boot over both USB and Wi-Fi.

### Prerequisites & Canonical Downloads

Gather these required files on your PC before starting (all links point to canonical upstream threads and releases):

| Component | Canonical Source | Purpose |
| :--- | :--- | :--- |
| **Android SDK Platform-Tools (`adb`)** | https://developer.android.com/tools/releases/platform-tools | Host `adb` / `fastboot` CLI |
| **Temp Root (`ghostlock-karat`)** | https://xdaforums.com/t/temp-root-fire-tv-stick-4k-2nd-gen-series-karat-mantra.4798627/ | Initial temp root on retail `<= 8.1.8.5` units |
| **Unlock, TWRP & `amonet-karat`** | https://xdaforums.com/t/unlock-root-twrp-unbrick-fire-tv-stick-4k-2nd-gen-series-karat-mantra.4798951/ | Bootloader unlock, TWRP, and `boot-recovery.sh` / `.bat` |
| **Stock `8.1.8.5` ROM (`stock.bin`)** | https://ftvdb.com/firetv/firmware/com.amazon.karat.android.os/ (alt: https://github.com/Pro-me3us/firestick_firmware) | Clean `karat` `RS8185.3885N` (`0033018555780`, match `RS8185-3885-tz.zip`; not `3898`) |
| **`karat` ROMs & TrustZone (`tz.zip`)** | https://xdaforums.com/t/rom-fire-tv-stick-4k-max-2nd-gen-karat.4799477/ | Matching `RS8185-3885-tz.zip` TrustZone package |
| **Magisk (`Magisk-vXX.X.apk` / `magisk.zip`)** | https://github.com/topjohnwu/Magisk/releases | Dual-use file: copy/rename `.apk` to `magisk.zip` for TWRP flashing, and keep `.apk` for the Android app |
| **ChillHub Launcher *(optional)*** | https://github.com/AppleChillVibez/ChillHub/releases | Clean ad-free TV launcher (`app.lumoslabs.chillhub`) |
| **LauncherTV *(optional)*** | https://github.com/alescdb/LauncherTV/releases | Minimal open-source TV launcher (`org.cosinus.launchertv`) |
| **LeanKeyboardF *(optional)*** | https://github.com/LeanKeyboardF/LeanKeyboardF/releases (XDA: https://xdaforums.com/t/leankeyboardf.4799086/) | Open-source TV keyboard (`com.EdS.LeanKeyboardF`) |
| **Just (Video) Player `-legacy` *(optional)*** | https://github.com/moneytoo/Player/releases | Lightweight ExoPlayer (`com.brouken.player`); use the `-legacy` APK on Fire OS 8 / Android 11 to browse `/storage/emulated/0/<LABEL>` directly without `DocumentsUI` SAF dialogs |
| **TV Bro `geckoIncluded` *(optional)*** | https://github.com/truefedex/tv-bro/releases | Open-source TV browser (`com.phlox.tvwebbrowser.gecko`); runs GeckoView natively (no engine toggle needed). Disable *Search suggestions*, use a blank home tab, and avoid the cloud *Send to this TV* relay unless needed |
| **MiXplorer *(optional)*** | https://mixplorer.com/ | Full-featured local/network file manager with native All Files Access for external USB storage |
| **VFiles *(optional)*** | Android TV file manager (`fr.vroot.vfiles`) | Lightweight TV file browser (grant `MANAGE_EXTERNAL_STORAGE` via Section 6 for external USB browsing) |

### STEP 1: TWRP FACTORY RESET & TWO-STAGE FBE MODULE DEPLOYMENT

> **WARNING:** THIS STEP WILL COMPLETELY FORMAT AND ERASE ALL USER DATA, APPS, AND ACCOUNTS ON THE DEVICE. ENSURE ANY IMPORTANT PERSONAL FILES ARE BACKED UP BEFORE CONTINUING.

> **Why Clean Flashes Use Two Stages (Android 11 FBE Rule):** Stock Fire OS 8 `init.rc` / `init.usb.rc` enforces `encryption=Require` on both `/data/misc` and `/data/adb`. If `/data/adb` is pre-created inside TWRP right after `twrp format data` before Android has booted once, `init` hits `ENOTEMPTY` trying to assign a File-Based Encryption policy and loops straight back into recovery. Booting **once offline** after flashing `stock.bin` + TrustZone + Magisk lets Android `init` FBE-encrypt `/data/misc` and `/data/adb` cleanly; re-entering TWRP via `amonet` then installs Tarak v2.5 with zero loop risk. *(When upgrading an already-booted Stick in-place without running `twrp format data`, ensure at least **~1 GB free on internal `/data`** for cache/ART headroom and flash `Tarak-v2.5-FireOS8-TWRP.zip` directly in Stage 1C—existing user apps, recordings, and Private DNS settings are preserved cleanly.)*

**Prerequisites & Multi-Device Hygiene:**
* Make sure your PC has generated its ADB key pair (`adbkey` and `adbkey.pub`) by running `adb start-server` at least once (see **Appendix A** if using a Live Linux USB).
* Magisk distributes a single two-for-one package: copy/rename `Magisk-vXX.X.apk` (e.g., `Magisk-v31.1.apk`) to `magisk.zip` for low-level TWRP boot-image patching in Stage 1A, and keep the `.apk` copy to install the Magisk manager app in Step 2.
* If another Fire TV Stick is connected over Wi-Fi ADB, run **`adb disconnect`** first and use `adb -d` (USB-only targeting) so commands never hit the wrong Stick.

**Stage 1A — Flash Clean `8.1.8.5` OS, TrustZone & Magisk in TWRP:**

Connect the `karat` stick to the PC via micro-USB and HDMI, disconnect any Wi-Fi ADB sessions, and enter TWRP:

~~~bash
adb disconnect
adb -d reboot recovery
~~~

> **NOTE:** Installation files are pushed to TWRP's RAM-backed `/tmp` so `/data` can be formatted cleanly without deleting installers. `stock.bin` is removed from `/tmp` immediately after flashing to free RAM. Do **not** skip `adb -d reboot recovery` after sideloading TrustZone—even though `adb devices` returns to `recovery` immediately, a leftover TWRP sideload worker (`ffs_epfile_io`) holds the CLI pipe open and will hang the next `twrp install` on `pipe_read` after flashing finishes.

~~~bash
# 1. Push stock 8.1.8.5 ROM image to RAM and factory-reset /data
adb -d push stock.bin /tmp/stock.bin
adb -d shell twrp wipe data
adb -d shell twrp format data

# 2. Flash stock ROM and immediately free /tmp RAM
adb -d shell twrp install /tmp/stock.bin
adb -d shell rm -f /tmp/stock.bin

# 3. Sideload matching TrustZone (short sleeps prevent racing TWRP's USB/MTP re-init),
#    then reboot back into TWRP to reset the CLI FIFO cleanly
adb -d shell twrp sideload
adb -d wait-for-sideload
sleep 2
adb -d sideload RS8185-3885-tz.zip
adb -d wait-for-recovery
sleep 3
adb -d reboot recovery

# 4. Wait for disconnect + fresh TWRP USB settle, then flash Magisk into boot
sleep 6
adb -d wait-for-recovery
sleep 5
adb -d push magisk.zip /tmp/magisk.zip
adb -d shell twrp install /tmp/magisk.zip
adb -d shell rm -f /tmp/magisk.zip

# 5. Reboot once offline to let Android init FBE-encrypt /data/misc and /data/adb
adb -d reboot
~~~

**Stage 1B — One-Time Offline Boot (FBE Initialization Only):**
* Let the first-boot loading animation finish uninterrupted until the stock Fire TV OOBE / remote-pairing screen settles—do **not** unplug power mid-animation.
* **Do NOT connect to Wi-Fi, pair a remote, or sign in.** Once OOBE is visible (typically 45–90 seconds), Android `init` has created and FBE-encrypted `/data/adb` and `/data/misc`.

**Stage 1C — Re-Enter TWRP via `amonet` & Flash Tarak v2.5 + `adbkey.pub`:**
* Stage `amonet`'s recovery script on your PC **first** (e.g., on Linux stop `ModemManager` and run `sudo bash ./boot-recovery.sh` until it prints `Waiting for device`), then unplug the Stick from USB and plug it straight back in to catch the preloader handshake.
* Wait until the TWRP main screen appears on TV (and `adb -d get-state` returns `recovery`), then push your PC's `adbkey.pub` and flash `Tarak-v2.5-FireOS8-TWRP.zip`:

~~~bash
# Push your PC's ADB public key to /tmp so Tarak's installer pre-authorizes your PC:
# - On Linux or macOS:
adb -d push ~/.android/adbkey.pub /tmp/adbkey.pub
# - On Windows (Command Prompt):
#   adb -d push "%USERPROFILE%\.android\adbkey.pub" /tmp/adbkey.pub
# - On Windows (PowerShell):
#   adb -d push "$env:USERPROFILE\.android\adbkey.pub" /tmp/adbkey.pub

# Flash Tarak v2.5 (extracts /data/adb/modules/tarak, sets bin/ +x & tk-net symlink,
# clears stub cache, and injects /tmp/adbkey.pub into FBE-encrypted /data/misc/adb)
adb -d push Tarak-v2.5-FireOS8-TWRP.zip /tmp/Tarak-v2.5-FireOS8-TWRP.zip
adb -d shell twrp install /tmp/Tarak-v2.5-FireOS8-TWRP.zip

# Wipe caches & reboot into Tarak v2.5
adb -d shell twrp wipe cache
adb -d shell twrp wipe dalvik
adb -d reboot
~~~

> **NOTE:** If you ever need to inject or rotate `adbkey.pub` manually in TWRP after `Tarak-v2.5-FireOS8-TWRP.zip` is already installed, push `adbkey.pub` to `/tmp/adbkey.pub` and run:
> `adb -d shell /data/adb/modules/tarak/system/bin/tk-kp`

#### Upgrading / Re-Flashing In Place (Dirty Flash)
When updating an already-provisioned Tarak Stick without running `twrp format data`, ensure at least **~1 GB free on internal `/data`** for cache/ART headroom, reboot into TWRP (`adb reboot recovery`), and run **Stage 1C only** (push `Tarak-v2.5-FireOS8-TWRP.zip` -> `twrp install` -> wipe `cache`/`dalvik` -> reboot). `update-binary` automatically preserves your existing `adbkey.pub`, `tk_fw_rules.conf`, and runtime preference flags (`tk_ex_noboot`, `tk_wi_powersave`, `tk_wi_identity`, `tk_wi_mdns_on`, `tk_pm_timeout`), while existing user apps, Private DNS, external recordings, and `/sdcard/tarak_buttons.json` remain untouched.

#### Uninstalling / Reverting to Stock
Because Tarak disables Amazon system packages via `pm disable-user` and writes persistent system/secure settings alongside its Magisk module overlay, **the cleanest way to revert completely to retail Fire OS is a clean TWRP re-flash** (run Stage 1A—`twrp format data`, `stock.bin`, matching `RS8185-3885-tz.zip`, and optionally `magisk.zip`—and stop before flashing Tarak). If you only want to remove the Magisk module overlay itself while keeping `/data`, delete `/data/adb/modules/tarak` from TWRP, though previously disabled Amazon packages will remain disabled until re-enabled or re-flashed.

### STEP 2: FIRST BOOT — WHAT TO EXPECT (BLACK SCREEN), SIDELOADING APPS & CLOCK/TIMEZONE

#### Why the TV Screen is Black on First Boot
When the Stick boots for the first time after Stage 1C, `service.sh` disables Amazon's stock launcher (`com.amazon.tv.launcher`), setup wizard (`com.amazon.tv.oobe`), and stock keyboard (`com.amazon.tv.ime`). Because a clean `stock.bin` image does not yet contain a third-party home launcher APK, Android has no home screen to draw—resulting in a **completely black screen** after the boot animation finishes.
* **This black screen is normal and expected.** The OS is fully booted, Direct Boot storage (`{0=0}`) is unlocked via `FallbackHome`, and pre-authorized root ADB is active and listening in the background (`adb -d get-state` -> `device`).
* The moment you sideload and launch your chosen third-party launcher below, the home screen will appear immediately. *(Clean v2.5 + ChillHub + LeanKeyboardF + Magisk uses only ~331 MB of internal `/data`, leaving ~12 GB / 97% free. Because Tarak pre-seeds `amazon_ambient_enabled=0` into `settings_secure.xml` during `post-fs-data` (before `system_server` starts), `AmbientManagerService` never registers and AOSP's rainbow screensaver triggers automatically from Boot #1 offline with no reboot required. Note: On modest-RAM Linux hosts, pushing the ~714 MB `stock.bin` can briefly pause the desktop while buffers flush—let it finish uninterrupted, and run pasted blocks inside `( set -e; ... )` so any USB hiccup stops cleanly.)*

#### Choosing Your Launcher & Keyboard (Optional / User-Selectable)
Tarak does not mandate a specific launcher or keyboard—sideload whichever TV launcher (e.g., ChillHub, LauncherTV, Projectivy) and TV IME (e.g., LeanKeyboard) you prefer, alongside the Magisk app APK. During first boot, `service.sh` pre-populates the default LeanKey IME setting strings, but Android's `InputMethodManagerService` cannot register a keyboard until its APK is actually installed—so enable/set your installed IME right after `adb install` (or reboot once):

~~~bash
# 1. Sideload your preferred TV launcher, TV keyboard, and Magisk app APK
adb -d install -g launcher.apk
adb -d install -g keyboard.apk
adb -d install -g Magisk.apk

# 2. Register and activate your installed keyboard (example: LeanKeyboardF)
#    (Run `adb -d shell ime list -s` to check the exact ID for any other keyboard)
adb -d shell ime enable com.EdS.LeanKeyboardF/.ime.LeanbackImeService
adb -d shell ime set com.EdS.LeanKeyboardF/.ime.LeanbackImeService

# 3. Assign your chosen launcher as the default HOME role holder and launch it
#    Example for ChillHub:
adb -d shell cmd package set-home-activity app.lumoslabs.chillhub/.LauncherActivity
adb -d shell am start -n app.lumoslabs.chillhub/.LauncherActivity
#    Example for LauncherTV:
# adb -d shell cmd package set-home-activity org.cosinus.launchertv/.Launcher
# adb -d shell am start -n org.cosinus.launchertv/.Launcher
~~~

#### Offline Clock & Local Timezone Setup (`GMT` Default on Clean Flash)
Fire TV Sticks have no battery-backed hardware RTC. While completely offline on first boot, the clock initializes to the ROM build date (`2026-09-26` on `8.1.8.5`), and `service.sh`'s boot-time `rdate -s rdate.cpanel.net` check exits quietly after ~18 seconds.
* **Time Sync:** As soon as you connect Wi-Fi via `tk-wi` / `tk-net` (Section 4), Android NTP (`auto_time=1`) automatically updates the clock (or run `adb -d shell "su -c '/data/adb/magisk/busybox rdate -s rdate.cpanel.net'"` manually).
* **Local Timezone (`GMT` Default):** Because OOBE is bypassed and `auto_time_zone=0` is enforced for privacy, a clean flash defaults `persist.sys.timezone` to `GMT`. Pick whichever method is easiest (takes effect immediately, zero reboot):
  * **On-TV Native Picker (Remote Only):** Press **Live TV** -> select **`t`** -> select **Time Zone** -> select **Time Zone** -> choose your region and zone.
  * **Direct ADB Picker Launch (or IANA/Olson CLI):**

~~~bash
# Option A: Open Fire OS's native Time Zone region picker directly on TV (silent root, no Magisk prompt)
adb -d shell "su -c 'am start -a com.amazon.device.settings.action.TIME_ZONE'"

# Option B: Set directly via IANA/Olson zone ID (e.g. America/New_York, Europe/London, Asia/Tokyo)
adb -d shell "su -c 'service call alarm 3 s16 America/New_York'"
~~~

*(Note: Once your remote or keyboard is paired in Section 3 below, open the Magisk app once from your launcher if it prompts to finalize `/data/adb/magisk` environment setup. `service.sh` preserves whichever third-party `HOME` launcher you assign across reboots.)*

---

## 3. Bluetooth Pairing & Management via ADB (`tk-bt`)

Because `com.amazon.vizzini` and `com.amazon.device.blepa` are disabled, Bluetooth remotes, keyboards, touchpads, Classic BR/EDR gamepads (e.g., GuliKit ES Pro / XInput), and Classic BR/EDR A2DP audio headphones/earbuds (e.g., Status Between 3ANC) are paired and managed directly using `tk-bt` over ADB. In v2.5, `BluetoothPairTool` includes a dedicated `classifyPeripheral` Class of Device (CoD) bitmask check so Fire TV remotes classify cleanly as `REMOTE` instead of `GAMEPAD`.

On its very first run, the `/system/bin/tk-bt` wrapper automatically installs the bundled 7.5 KB `TarakBtHelper.apk` (`com.tarak.bt`, source included under `src/bt_helper/`) if it is not yet installed. `TarakBtHelper` runs strictly on demand during discovery/binding and leaves zero resident daemon in RAM once `tk-bt` exits.

### Launching `tk-bt`
From the workstation terminal (always include `-t` so `adb` allocates an interactive TTY):

~~~bash
# Standard launch (BLE-first + Classic BR/EDR discovery):
adb shell -t tk-bt

# Fast 5-second BLE-only scan (ideal for Fire TV remotes):
adb shell -t tk-bt --ble

# Direct module path launch (works immediately at any time):
adb shell -t "su -c '/data/adb/modules/tarak/system/bin/tk-bt'"
~~~

### Bonded Remote & Peripheral Battery Readout
With Amazon's cloud/ambient UI disabled, stock low-battery remote popups do not appear on screen. Whenever `tk-bt` prints the bonded devices list, it reads `/sys/class/power_supply/hid-<MAC>-battery/capacity` directly from the Linux kernel HID driver (with a `BluetoothDevice.getBatteryLevel()` fallback for connected audio gear)—instantly displaying `[BAT: 52%]` (or `[BAT: 15% LOW]` at `<= 20%`) beside connected remotes with zero extra scanning latency.

### Pairing a New Peripheral
1. **Stage `adb -d shell -t tk-bt` (or `tk-bt --ble` for a remote) in your terminal, then put your peripheral into active pairing mode *first*** so it is advertising the moment the scan begins:
   * **Amazon Fire TV Remote:** Hold **Home** for ~10 seconds until the LED blinks amber.
   * **Keyboards, Mice, Gamepads, or Headphones:** Activate the peripheral's pairing mode. *(Tip for multipoint earbuds/headphones already paired to a nearby phone or tablet: temporarily disconnect or forget them on the competing host during initial pairing so they stay in active pairing mode instead of auto-grabbing the other host.)*
2. **Hit Enter to launch `tk-bt`**. It acquires live `HidHost` and `A2DP` profile binders via `TarakBtHelper`, displays all bonded devices alongside their active profile state (`HID=CONNECTED`, `A2DP=CONNECTED`, `ACL=OPEN / PROFILE=IDLE`, or `DISCONNECTED`) and live battery percentage, and runs a BLE-first discovery sequence without waking HDMI or triggering HDMI-CEC:
   * **Pass 1/2 (BLE Scan, 5s):** Runs a direct `BluetoothLeScanner` sweep first. If an **unbonded** Fire TV remote is actively advertising, `tk-bt` displays a **Fast-Pair** prompt immediately at `t=5s` so you can pair well inside the remote's amber-blink window without waiting for Classic BR/EDR (press **Enter** to skip Fast-Pair and continue to Pass 2).
   * **Pass 2/2 (Classic BR/EDR Inquiry + Remote Name Request, up to 18s):** Runs automatically via `com.tarak.bt/.BtScanRunner` when no unbonded BLE remote triggers Fast-Pair (or after pressing **Enter**), completing both the 12.8s `HCI_Inquiry` window and Remote Name Request resolution (exiting early as soon as `DISCOVERY_FINISHED` arrives).
3. Verify the full device name appears (e.g., `REMOTE "Amazon Fire TV Remote"`). *(If the remote's amber LED stopped blinking before pairing completed, re-hold **Home** ~10 seconds until blinking amber and press `r` to rescan.)*
4. Type the device number (`1-N`) and press **Enter**:
   * `tk-bt` automatically negotiates the cryptographic bond, runs SDP/GATT UUID discovery, writes the link key and `HidDescriptor` to `/data/misc/bluedroid/bt_config.conf`, and connects `HidHostService` (`/dev/input/event*` / `/dev/uhid`) or `A2dpService` (automatic HDMI-to-Bluetooth audio handoff).

### Interactive `tk-bt` Commands & Flags
* **`--ble` / `-b` (CLI flag):** Run a 5-second BLE-only scan (skips Classic BR/EDR entirely). `--help` prints usage.
* **`1` – `N`:** Pair and attach input/audio profiles for discovered device `#`.
* **`c <MAC>`:** Force profile attachment (`HidHost` / `A2DP`) for an already-bonded MAC address (e.g., `c 00:00:AB:D0:B2:F9` to pull bonded A2DP headphones back to the Stick).
* **`u <MAC>`:** Unbond and remove a MAC address from `bt_config.conf` (e.g., `u EF:F9:5C:8D:0D:46`).
* **`r`:** Run a fresh discovery scan.
* **`q`:** Quit `tk-bt`.

---

## 4. Wi-Fi, Ethernet & Network ADB Management (`tk-wi` / `tk-net`)

Fire OS 8 obfuscates SSIDs and BSSIDs inside `cmd wifi list-scan-results` via `ScanResultUtilCallback.onHashPII`, which also suffers from an unsynchronized OpenSSL `HMAC_Update` race condition in `system_server` under concurrent calls. `tk-wi` (also accessible via its symlink alias `tk-net`) bypasses Amazon's Java framework filter entirely by parsing raw 802.11 beacon frames directly from the Linux kernel's `nl80211` (`iw`) subsystem, uses Magisk's `busybox stty` with explicit `-iuclc` and cooked TTY restoration (avoiding Android 11 Toybox 0.8.3 `stty -g` corruption and raw-mode uppercase-to-lowercase password mangling), and exits cleanly if the terminal disconnects.

### Launching `tk-wi` / `tk-net`
From the workstation terminal (always pass `-t` for interactive TTY support):

~~~bash
# Standard launch (either command works):
adb shell -t tk-wi
adb shell -t tk-net

# Direct module path launch:
adb shell -t "su -c '/data/adb/modules/tarak/system/bin/tk-wi'"
~~~

### Remote ADB Over Wi-Fi (`TCP:5555`) & USB OTG Ethernet (`eth0`)
Fire OS 8's `/init.mt8696.rc` sets `service.adb.tcp.port=5555` natively on every boot. Once Wi-Fi (or a USB OTG Ethernet adapter such as a Realtek RTL8153B hub bound via kernel `r8152` on `eth0`) is connected, remote PC-to-Stick ADB works out of the box—using your pre-seeded `/data/misc/adb/adb_keys` with zero on-screen prompts and no local-ADB module needed. `tk-wi`'s top status banner displays active `wlan0` / `eth0` IPs and the exact connect command:

~~~bash
# Connect to the Stick over Wi-Fi or Ethernet (replace <STICK_IP> with the IP shown in tk-wi)
adb connect <STICK_IP>:5555

# If the Stick is ALSO plugged in via USB, pin commands explicitly to Network ADB with -s:
adb -s <STICK_IP>:5555 shell "su -c 'id'"
adb -s <STICK_IP>:5555 shell -t tk-wi
~~~

*(Note: Once connected via Wi-Fi ADB, you can unplug the USB data cable and power the Stick from its wall adapter or OTG Y-cable; `adb -s <STICK_IP>:5555` stays live across normal use and reconnects cleanly after reboots. Tarak enables **Wi-Fi Keep-Awake** (`iw dev wlan0 set power_save off`) by default across boot and `service.sh` sweeps to prevent MediaTek `connac2x` idle ARP drops (`No route to host`) during screensaver—revertible anytime via `[p]` inside `tk-wi`. Pressing `a` inside `tk-wi` disables or re-enables `TCP:5555` for the current session—if you disable it over Wi-Fi, re-enable via USB or reboot.)*

### Interactive `tk-wi` Commands & Password Masking
* **`1` – `N`:** Connect to discovered Wi-Fi network `#` (sorted by signal strength `dBm`, displaying real hardware BSSIDs and saved/connected tags).
  * **Password Prompt:** Echoes `*` for each character typed, supports `Backspace` deletion, toggles plaintext visibility when you press **`Tab`**, and cancels cleanly back to the main menu if you press **`Esc`** or submit an empty line.
  * **Saved Network Recognition:** If the selected network is already saved, `tk-wi` offers to reconnect immediately using stored credentials without re-entering the password.
* **`s <ID>`:** Switch/reconnect directly to a Saved Network ID (e.g., `s 5`).
* **`m`:** Manually connect to a visible or hidden SSID (`wpa2`, `wpa3`, or `open`). Type `q` or press `Enter` on an empty prompt to cancel.
* **`t`:** Toggle the Wi-Fi radio `ENABLED` / `DISABLED` (waits automatically for DHCP lease attachment on enable).
* **`d`:** Forget/delete a saved network from Android's `WifiConfigStore.xml` by numeric Saved Network ID **or** exact saved SSID name.
* **`n` (Private DNS / DoT):** Configure Android 11's native system-wide DNS-over-TLS (`Strict` custom hostname, `Automatic`, or `Off`) across both Wi-Fi and USB Ethernet (`eth0`) without consuming the VPN slot. Provider-agnostic by design (works with any DoT endpoint—e.g., encrypted resolvers or family-filtering resolvers for OS-level parental control without Amazon's cloud stack), validates `status{success}` live via `dumpsys dnsresolver`, and offers instant revert to `Off` if a typo or unreachable host fails TLS validation.
* **`p` (Wi-Fi Keep-Awake):** Toggle idle 802.11 radio sleep control (`power_save off` vs. stock `power_save on`, persisted across reboots and Wi-Fi reconnects). Enabled by default so wall-powered Sticks do not drop LAN ARP broadcasts (`No route to host`) during screensaver.
* **`i` (Device Identity Hygiene & mDNS Control):**
  * **Opt-In Custom Name (`[1]` / `[2]`):** Strictly validates an RFC-1123 ASCII name (`[A-Za-z0-9_-]`, 1–32 chars, starting with an alphanumeric character) and applies it persistently across reboots to `global device_name`, `secure bluetooth_name`, and `net.hostname` without altering `ro.product.model` or `wlan0` MAC. Leaves stock defaults untouched unless explicitly configured (avoiding any telltale project-specific default name), and `[2]` clears the override cleanly.
  * **mDNS Daemon (`[3]`):** Toggles `/system/bin/mdnsd` (`UDP:5353`). Stopped by default across boot and `service.sh` sweeps (since `NsdService` carries 0 active records under Tarak); opt back in anytime via `[3]` (persisted via `tk_wi_mdns_on`).
* **`a`:** Toggle Network ADB (`TCP:5555`) on or off for the current boot session via a HUP-safe `adbd` restart.
* **`r`:** Refresh dashboard and rescan nearby 2.4GHz / 5GHz networks.
* **`q`:** Quit `tk-wi`.

---

## 5. Endpoint Inspection & Firewall Management (`tk-fw`)

Third-party TV apps and launchers often bundle app-specific analytics backends (such as Supabase, Sentry, or custom APIs) that shouldn't be hardcoded globally—while blunt network blocks break legitimate features like custom wallpaper URL imports or streaming playback. `tk-fw` provides proactive APK endpoint inspection, live per-app socket observation, live conntrack burst capture for dynamically fetched runtime endpoints, and granular domain/IP/UID blocking with **zero background daemon overhead** and **without occupying Android's VPN slot**.

### Launching `tk-fw`
From the workstation terminal (always pass `-t` for interactive TTY support):

~~~bash
# Standard launch (once Magisk auto_mount maps /system/bin/tk-fw on boot):
adb shell -t tk-fw

# Direct module path launch:
adb shell -t "su -c '/data/adb/modules/tarak/system/bin/tk-fw'"

# Direct burst-watch launch for a single app package:
adb shell -t "su -c 'tk-fw --watch <package.name>'"
~~~

### Interactive `tk-fw` Commands
* **`s` (Scan Installed App APK):** Extracts plaintext external domains directly from an installed app's `classes*.dex` and JSON assets via BusyBox `unzip` + `strings`, cross-referencing each domain against Tarak's `hosts` (`[BLOCKED]` vs `[ OPEN ]`). For large APKs (>40 domains), prompts for an optional regex/keyword filter (e.g., `firebase|sentry|supabase`), supports live `[f <word>]` re-filtering and `[a]` show-all without re-scanning, lets you sinkhole selected numbers in one step, and offers to force-stop the app to flush cached DNS.
* **`l` (Live Per-App Socket Observer):** Reads active non-local IPv4 and IPv6 sockets from `/proc/net/{tcp,tcp6,udp,udp6}` (decoding dual-stack `::ffff:` IPv4-mapped addresses), maps UIDs to package names via `/data/system/packages.list`, displays socket states (`ESTAB`, `SYN_SENT`, `CLOSE_WAIT`, `UDP`, and `(closed/TIME_WAIT)` for kernel-detached closed sockets), and lets you block any remote IP (`i <#>`) or an entire app's UID (`a <#>`) immediately.
* **`w` (Watch Live App Connections — Conntrack Burst Capture):** Closes the gap between static APK string scanning and dynamically downloaded runtime endpoints (e.g., JSON/CDN endpoint lists fetched briefly at launch). Stamps a temporary IPv4/IPv6 UID `CONNMARK` (`31232`) in `mangle OUTPUT`, polls `/proc/net/nf_conntrack` to print deduplicated `PROTO IP:PORT` bursts in real time with **zero external DNS queries**, removes the temporary rule automatically when you press **`[Enter]`**, and lets you block captured IPs (`i <# ...>`) or the app's UID (`a`) directly from the summary.
* **`b` (Manual Block):** Block a domain (`example.com`), IPv4/IPv6 address (`1.2.3.4`), or entire app (`uid com.example.app`).
* **`u` (View / Unblock User Rules):** Lists and removes entries under `# === TK-FW USER BLOCKLIST ===` in `hosts` and persistent IP/UID rules in `/data/adb/modules/tarak/tk_fw_rules.conf` without touching core Tarak blocks.
* **`c` (View Core Tarak Hosts):** Read-only viewer for the 42 built-in Amazon, WebView C++, OTA/Arcus, and third-party telemetry sinkhole entries.
* **`q`:** Quit `tk-fw`.

### Live Persistence Notes
* Domain additions and removals write to `/data/adb/modules/tarak/system/etc/hosts` **in-place** (`cat >`, never `mv`), preserving Magisk's bind-mount inode on `/system/etc/hosts` so changes take effect immediately with no reboot required.
* Persistent IP and per-app UID rules are enforced under `iptables`/`ip6tables` chain `TK_FW_OUT` (via kernel `xt_owner`) and re-applied automatically on every boot by `service.sh` (`tk-fw --restore`).
* Android `/system/etc/hosts` matches exact hostnames only (no wildcards). If you run a router-level DNS filter, you can optionally add `*.ota-cloudfront.net` there to catch any future Fire TV OTA CDN subdomains.
* `tk-fw --watch` intentionally inspects raw kernel IP:port flows without injecting TLS certificates or sending reverse-PTR lookups to external resolvers. If you ever need per-app TLS SNI / DNS hostname inspection locally on-device without giving up the VPN slot, open-source **PCAPdroid** (`https://github.com/emanuele-f/PCAPdroid`) in root capture mode (`pcapd`) pairs cleanly alongside Tarak.

---

## 6. External USB Storage & On-Device `exFAT` Toolkit (`tk-ex`)

Fire OS 8 on `karat` compiles `vfat` and `ext4` into the kernel (`CONFIG_EXFAT_FS` and `CONFIG_NTFS_FS` are unset), leaving stock `vold` portable mounts stuck on FAT32's 4 GiB − 1 byte file ceiling—which truncates long 4K DVR recordings and blocks large local media files—while unencrypted `ext4` is not natively mountable on Windows or macOS.

Tarak v2.5 solves this cleanly with **zero background polling daemons** and **zero custom SELinux policy patches**:
* **Statically Linked `exFAT` Toolkit (`/data/adb/modules/tarak/bin/`):** Ships `mount.exfat-fuse` (`relan/exfat` v1.4.0 + `libfuse3`), `mkfs.exfat` (`exfatprogs` 1.4.5, with `-P mbr` whole-disk partitioning), and `fsck.exfat` (`exfatprogs` 1.4.5), all natively compiled on-device as reproducible ARMv7 static PIE ELFs.
* **Stock SELinux Compatibility & Direct-Bind True Capacity:** Fire OS 8's vendor SELinux policy already maps `fuseblk` to `u:object_r:fuseblk:s0` (`sdcard_type` + `mlstrustedobject`). `tk-ex` mounts exFAT volumes at `/data/media/0/<LABEL>` (`uid=1023,gid=9997,umask=0000,noatime`) and bind-mounts them over `/mnt/user/0/emulated/0/<LABEL>`, exposing the drive to Android apps at `/storage/emulated/0/<LABEL>` with **true USB drive capacity** (instead of reporting internal `/data`'s 12 GB), full cross-app read/write access, **0 `avc: denied` denials**, and clean plug-and-play round-trips with Linux, Windows, and macOS (zero permission padlocks). Unencrypted `ext4` drives are also supported as a fallback with `defcontext=u:object_r:media_rw_data_file:s0`.
* **Zero-Daemon Boot Auto-Mount:** `service.sh` executes a one-shot `tk-ex mount --boot` immediately after `tk-fw --restore`. If no USB drive is attached, it exits immediately; when drives are attached, each mounted exFAT FUSE worker idles at ~176 KB–760 KB RSS and `0%` CPU, exiting completely on `tk-ex eject`. (Stock `vold` parks `exfat` partitions silently as `unmountable` with zero Fire OS error popups.)

### OTG Hardware & Power Prerequisites
* **Verified OTG Wiring:** Amazon's `mtu3` USB controller only enables Host mode (`y_cable=1`) when an OTG Y-cable properly asserts the ID pin and isolates the power leg. Defective budget cables fail to assert `y_cable=1` or cause voltage-drop reboot loops under hub/drive load. Verified stable with an **AuviPal 2-in-1 Micro-USB OTG Y-Cable** paired with either the OEM 5.25V/1A brick or a 20W USB-C PD brick (e.g., Anker 511 + Cable Matters USB-C-to-Micro-USB cable) and a USB 3.0 hub + Gigabit Ethernet adapter (`r8152`).
* **Passive OTG Power & Bulk-Copy Note:** Steady live DVR writes (~1 MB/s, including verified >4 GiB `7.4 GiB` / `7.98 GB` streams and scheduled background UTF-8 recordings across `SLEEP`) run reliably on a passive Y-cable. Unthrottled multi-GB local bulk copies over a passive Y-cable can sag 5V and detach the USB drive; use a powered USB hub or transfer large multi-GB libraries directly on a PC. If a drive detaches without ejecting, `tk-ex status` flags the stale FUSE mount, `tk-ex eject` clears it, and `tk-ex reset-usb` re-initializes the `11200000.xhci` controller over Wi-Fi ADB without physically power-cycling.
* **Bonus `udc-core` Benefit:** Booting with a working OTG Y-cable (`y_cable=1`) binds `11201000.usb` (`mtu3` + `xhci-mtk`), which naturally eliminates stock Fire OS 8's wall-powered `adbd`/`udc-core` 1 Hz FunctionFS log churn while keeping Wi-Fi ADB (`:5555`) fully active.

### `tk-ex` Command Reference
Bare `tk-ex` is on `/system/bin` in `PATH` and automatically re-executes inside PID 1's global mount namespace (`su -mm`):

~~~bash
# 1. Screen-safe status (capacities, mount paths, FUSE PID/RSS/CPU; omits USB serials/UUIDs)
adb shell tk-ex status

# 2. Hardware-detail status (opt-in sysfs VID:PID, manufacturer, product, serial, hub port, speed, UUID)
adb shell tk-ex status -i

# 3. Mount all unmounted external exFAT/ext4 USB drives (or target one device like sda1 / sdb1)
adb shell tk-ex mount
adb shell tk-ex mount sda1

# 4. Safely eject a single drive by label or device (also clears orphaned stale mounts), or eject all
adb shell tk-ex eject TARAK_USB
adb shell tk-ex eject --all

# 5. Read-only filesystem integrity check (refuses mounted volumes; pass --repair to fix errors)
adb shell tk-ex check sda1
adb shell tk-ex check sda1 --repair

# 6. Safety-gated on-device whole-disk or partition exFAT format (requires interactive TTY -t)
#    Whole-disk (e.g. sdb) writes a fresh MBR partition table + exFAT volume (-P mbr)
adb shell -t "tk-ex format sdb TARAK2_USB"

# 7. Software-reset a wedged xHCI USB host controller over Wi-Fi ADB (refuses while mounted; warns if eth0 active)
adb shell tk-ex reset-usb

# 8. Control automatic USB mounting on cold boot (enabled by default)
adb shell tk-ex boot status
adb shell tk-ex boot off
adb shell tk-ex boot on
~~~

* **Multi-Drive Hub Support:** Multiple USB drives attached through a hub mount concurrently under their respective volume labels (e.g., `/storage/emulated/0/TARAK_USB` and `/storage/emulated/0/TARAK2_USB`; unlabeled drives fall back to `USB_EX`), with independent FUSE workers and targeted single-drive `eject`.
* **Built-In Format Safety Gates:** `tk-ex format` enforces a strict `/dev/block/sd*` allowlist (refusing internal eMMC `/dev/block/mmcblk0*`), refuses mounted volumes until ejected, displays the target's capacity, USB hardware model, VID:PID, serial, and hub port, and requires typing `FORMAT <dev>` verbatim before writing.

### Granting External Storage Access to Third-Party Apps
Fire OS 8 ships without Android's `DocumentsUI` file picker, so Storage Access Framework (SAF) dialogs cannot open. Apps that already request and receive All Files Access (such as TiviMate, MiXplorer, and **Just (Video) Player `-legacy`**—verified playing >4 GiB `.ts` streams directly off exFAT) see `/storage/emulated/0/<LABEL>` immediately. If another file manager or player (such as VFiles) cannot browse the mounted USB folder, grant `MANAGE_EXTERNAL_STORAGE` interactively via **`tk-pm`** (Section 7), via `adb shell tk-pm grant <package.name> storage`, or directly with `appops`:

~~~bash
# Replace <package.name> with the app's package ID (example: fr.vroot.vfiles)
adb shell "appops set <package.name> MANAGE_EXTERNAL_STORAGE allow && am force-stop <package.name>"
~~~

---

## 7. Package, Privilege & Screensaver Management (`tk-pm`)

Because native Fire OS Settings **Applications** (`ApplicationsActivity`) opens blank with Amazon's cloud hooks disabled—and minimal third-party TV launchers (such as LauncherTV) often omit app-management panels—`tk-pm` provides a clean terminal replacement with zero background daemon overhead. Since Tarak removes the Amazon Appstore, apps routinely rely on built-in self-updaters (`REQUEST_INSTALL_PACKAGES`), which `tk-pm` lets you audit and toggle alongside external USB storage (`MANAGE_EXTERNAL_STORAGE`), overlays (`SYSTEM_ALERT_WINDOW`), default `HOME` launchers, and third-party screensavers (`DreamService`).

### Launching `tk-pm` & CLI Subcommands
~~~bash
# Interactive package, privilege & screensaver manager:
adb shell -t tk-pm

# Non-interactive status table (filters out Amazon overlays & com.tarak.* by default; add --all to include):
adb shell tk-pm list

# Grant or revoke special privileges directly from CLI (update | storage | overlay):
adb shell tk-pm grant  org.smarttube.stable update
adb shell tk-pm grant  fr.vroot.vfiles storage
adb shell tk-pm revoke org.smarttube.stable update

# Jump directly to the Screensaver (DreamService) & idle timeout menu:
adb shell -t tk-pm screensaver

# Usage & column legend:
adb shell tk-pm --help
~~~

### Columns, Privileges & Per-App Actions
* **Summary Table Columns:**
  * **`UPD` (`update`):** `REQUEST_INSTALL_PACKAGES` — allows an app to self-update / install APKs without needing ADB for every update.
  * **`USB` (`storage`):** `MANAGE_EXTERNAL_STORAGE` — grants All Files & external USB (`/storage/emulated/0/<LABEL>`) access (manages both UID-mode and package-mode AppOps cleanly).
  * **`OVL` (`overlay`):** `SYSTEM_ALERT_WINDOW` — allows drawing overlays over other apps.
* **Per-App Lifecycle Actions:** **Launch** (`LEANBACK_LAUNCHER` with `LAUNCHER` fallback), **Force Stop**, **Clear Cache** (clears cache contents across internal/external cache directories while preserving SELinux contexts), **Clear Data** (typed `yes` confirmation), **Uninstall** (typed `yes` confirmation), plus context-aware **Set as Default Launcher** (shown for apps declaring a `HOME` activity) and **Set as Screensaver** (shown for apps declaring a `DreamService`).
* **Screensaver & Idle Timeout Persistence (`[s]`):** Auto-discovers installed non-Amazon `DreamService` components (such as AOSP `Colors` or third-party daydreams like Aerial Views), keeps `amazon_ambient_enabled=0`, and saves custom idle timeouts (`1–120` min) to `/data/adb/modules/tarak/tk_pm_timeout`. `service.sh` preserves non-Amazon screensavers and custom timeouts across reboots automatically. *(Note: `dumpsys deviceidle enabled` is `0` on wall-powered `karat`, so Doze/battery-optimization whitelisting is intentionally omitted rather than exposed as a no-op.)*

---

## 8. Native Settings Access, Configurable Remote Hotkeys, Power Navigation & Opt-In Lossless Screenshots

On stock Fire OS 8, the classic top-level Settings card grid lives inside the disabled Amazon launcher (`com.amazon.tv.launcher`), while the underlying settings panels inside `com.amazon.tv.settings.v2` crash on startup without `com.amazon.vizzini.locale`. Tarak's 8.1 KB `TarakVizziniStub` v5 priv-app restores access to those panels, fixes third-party launcher Settings icons, and turns dead hardware remote buttons into configurable single-press or two-button chord shortcuts with zero background daemons.

### Default Hardware Remote Shortcuts (Zero ADB Required — Offline-First Layout)
Mapped for the stock BLE Fire TV remote (**Kumquat**, `Vendor_0171_Product_0427.kl`, and compatible Amazon remotes):
* **Live TV / Guide Button (`live_tv`) -> Dual-Pane Settings Hub (`SETTINGS_SEARCH`, Offline Hub Access):** Dispatched through Fire OS 8's `GenericKeyShortPressEvent` with **zero network gate**, guaranteeing reliable one-button access to the two-pane **Settings Search** hub (**My Fire TV**, **Display & Sounds**, **Preferences**, **Accessibility**, **Network**, etc.) from any launcher or running app even on a freshly flashed offline Stick *(cloud-dependent or intentionally disabled Amazon sub-panels inside Settings remain inert by design)*. Pressing **Back** returns cleanly to the previous app or launcher. *(TiviMate users can bind `"live_tv": "ar.tvplayer.tv|SETTINGS_SEARCH"` in `/sdcard/tarak_buttons.json`.)*
* **Physical Gear Button (`SETTINGS`, scan code `249`) -> Stock Slide-Out Quick Settings (Works Offline):** Intentionally retained at stock Fire OS default for fast overlay access to **Display**, **Audio**, **Display Mirroring**, **Sleep Timer**, and **Accessibility**—even overlaying the full Settings screen without leaving active playback. *(Fire OS gates `amazon.intent.action.SETTING_BUTTON_PRESSED` behind a `signature|amazon`-only permission, and disabling `quicksettings.ui` falls through to Amazon's legacy `HudActivity` whose Apps/Settings/Mirroring tiles are dead; keeping Gear at stock avoids dead tiles and `.kl` overlay maintenance across remote revisions.)*
* **Overlapping-Squares Button (`recents`) -> Screensaver (`SCREENSAVER`, Active Network Required):** Visually mirrors a screen cover and drops directly into the AOSP rainbow daydream (`com.android.systemui/.Somnambulator`, or a third-party daydream such as AerialViews). *(Note: `SCREENSAVER` includes an intentional ~400 ms delay before launching `Somnambulator` because `FireTVKeyPolicyManager` dispatches `KEYCODE_RECENTS` on `ACTION_DOWN`—letting your thumb release first prevents `PhoneWindowManager` from treating `ACTION_UP` as a wake key and aborting the daydream on warm presses. Other buttons like **Live TV**, **Gear**, **Sleep**, and **Screenshot** have zero delay. Fire OS 8's `CustomAppLauncher` also gates `KEYCODE_RECENTS` and the bottom 4 branded buttons behind an active network check, which is why full Settings lives on offline-capable **Live TV**.)*
* **Launcher Settings Tiles (`settings` / `android.settings.SETTINGS`) -> Dual-Pane Settings Hub (Works Offline):** With Amazon's dummy `CTSDummySettingsHandler` disabled, tapping the built-in Settings icon inside ChillHub or other third-party launchers routes straight into `SettingsSearchActivity`.
* **Bottom 4 Branded Corporate Buttons (`btn_1` – `btn_4`) -> `NONE` (Disabled by Default):** Deliberately unmapped out of the box to prevent accidental presses or unwanted captures; each can be mapped individually or paired into zero-daemon chords in `/sdcard/tarak_buttons.json` (active once connected to a network).
* **Alexa / Mic Button:** Hardware presses dispatch `com.amazon.intent.action.SEARCH` hardcoded to the masked `com.amazon.vizzini` package and drop silently into nothing.

### Restart, Sleep & Power-Off Paths (Remote-Only)
* **Restart the Stick:** Press **Live TV** (or your launcher's Settings icon) to open Settings Search -> select **`r`** in the left keyboard pane -> select **Restart** in the right pane -> **My Fire TV** -> **Restart**.
* **Sleep / Standby:** Open Settings Search -> select **`s`** -> select **Sleep** (second item below Screensaver)—or bind any spare remote key to `"SLEEP"` in `/sdcard/tarak_buttons.json`.
* **True Power Off (Physical Isolation):** Software shutdown is intentionally omitted because Bluetooth is off once powered down and the remote cannot wake a dead Stick. Physically unplug USB power or flip a switched outlet strip whenever you want the device completely powered off.

### Customizing Hotkeys via `/sdcard/tarak_buttons.json` (No Reboot Required)
On first boot, `service.sh` seeds `/sdcard/tarak_buttons.json` from `/system/etc/tarak_buttons.json` and grants `TarakVizziniStub` `MANAGE_EXTERNAL_STORAGE` (via `appops`) plus silent Magisk root for `SLEEP` and `SCREENSHOT`. Edit `/sdcard/tarak_buttons.json` anytime via ADB or a file manager—changes take effect on the **very next button press** with no rebuild or reboot:

~~~json
{
  "chord_ms": 500,
  "recents": "SCREENSAVER",
  "settings": "SETTINGS_SEARCH",
  "live_tv": "ar.tvplayer.tv|SETTINGS_SEARCH",
  "btn_1": "NONE",
  "btn_2": "NONE",
  "btn_3": "NONE",
  "btn_4": "NONE"
}
~~~

* **Built-in target keywords:** `NONE`, `SETTINGS_SEARCH`, `MY_FIRE_TV`, `DISPLAY_SOUNDS`, `PREFERENCES`, `ACCESSIBILITY`, `NETWORK`, `SCREENSAVER`, `SLEEP`, `SCREENSHOT`, `CHORD:<group>:<ACTION>`, any installed Android package name (e.g., `com.nuvio.tv`, `com.teamsmart.videomanager.tv`), or any explicit `package/.Activity` component.
* **Pipe fallback chains (`|`):** Specify ordered fallbacks—for example, `"ar.tvplayer.tv|SETTINGS_SEARCH"` launches TiviMate if installed and opens the dual-pane Settings hub if not.
* **Comments:** Full-line `//` comments and informational `_notes` / `_examples` keys are supported directly in the file.

### Opt-In Lossless Screenshots (`SCREENSHOT` & Two-Button `CHORD`)
`SCREENSHOT` is **disabled by default** in stock `tarak_buttons.json` to stay consistent with Tarak's zero-capture philosophy. When enabled, it runs `screencap -p` silently in the background (no Toast overlays to pollute consecutive frames, atomic `.tmp` -> `.png` rename, max 3 concurrent processes, no cooldown) and saves full-resolution lossless PNGs to `/sdcard/Pictures/Screenshots/screen_YYYYMMDD_HHMMSS_SSS.png`.

To guard against accidental single-button presses on the compact bottom 2×2 grid while keeping one-thumb capture effortless, bind both vertical columns as zero-daemon **`CHORD`** pairs (`btn_1` + `btn_3` on the left column, `btn_2` + `btn_4` on the right column). Pressing any single button—or mashing the same button repeatedly—does nothing; pressing both buttons in either column together within `chord_ms` (default `500` ms) captures immediately and resets cleanly for rapid consecutive shots:

~~~bash
# Opt-in: enable two-column chord screenshots on the Stick (takes effect immediately)
adb shell 'cat << "EOF" > /sdcard/tarak_buttons.json
{
  "chord_ms": 500,
  "recents": "SCREENSAVER",
  "settings": "SETTINGS_SEARCH",
  "live_tv": "SETTINGS_SEARCH",
  "btn_1": "CHORD:L:SCREENSHOT",
  "btn_2": "CHORD:R:SCREENSHOT",
  "btn_3": "CHORD:L:SCREENSHOT",
  "btn_4": "CHORD:R:SCREENSHOT"
}
EOF'

# Pull saved lossless PNGs to your PC over USB or Wi-Fi ADB:
adb pull /sdcard/Pictures/Screenshots/ ./
~~~

*(Prefer single-press capture instead of a chord? Map any single key directly to `"SCREENSHOT"`, or use `"CHORD:1:SCREENSHOT"` across all four bottom buttons if you want any two bottom buttons to trigger capture. Note that `screencap -p` captures the active output framebuffer losslessly as PNG, bounded by the connected display's negotiated resolution—the sample PNGs in `screenshots/` were captured on a 1080p/FHD display and represent an FHD hardware baseline rather than the maximum possible capture resolution on 4K displays/sources. Widevine L1 DRM video surfaces render black in SurfaceFlinger by design.)*

### Direct ADB Launch Reference
Several `settings.v2` activities enforce `signature|privileged` permissions (`VIEW_SETTINGS_SEARCH` or `LAUNCHER_SETTINGS`), so invoke them via `su -c` when launching over ADB:

~~~bash
# Primary two-pane Settings Search hub (also bound to the Live TV remote button)
adb shell su -c "am start -n com.amazon.tv.settings.v2/.search.SettingsSearchActivity"

# My Fire TV (About, masked 0000000000000000 DSN, network status, Restart, Developer Options)
adb shell am start -n com.amazon.tv.settings.v2/.tv.device.DeviceActivity

# Display & Sounds (resolution, HDR, audio formats, HDMI-CEC)
adb shell su -c "am start -n com.amazon.tv.settings.v2/.tv.display_sounds.DisplayAndSoundsActivity"

# Preferences (local device preferences; disabled Amazon cloud panels remain inert)
adb shell su -c "am start -n com.amazon.tv.settings.v2/.tv.preferences.PreferencesActivity"

# Accessibility (High Contrast, Dialogue Boost, Closed Captions)
adb shell su -c "am start -n com.amazon.tv.settings.v2/.tv.accessibility.AccessibilityActivity"

# Native Wi-Fi Network list
adb shell am start -n com.amazon.tv.settings.v2/.tv.network.NetworkActivity

# Hold-Home HUD overlay (large clock/date + working Sleep button; Apps/Settings/Mirroring tiles inert)
adb shell am start -n com.amazon.tv.settings.v2/.hud.HudActivity
~~~

### Compatibility Notes
* **Native Bluetooth (`ControllersAndBluetoothActivity`):** Reachable from Settings Search without crashing, but native remote/BLE pairing remains inactive with `vizzini`/`blepa` neutralized—use **`tk-bt`** (Section 3) for direct Classic BR/EDR and BLE pairing and profile attachment.
* **Native Wi-Fi (`NetworkActivity`):** Safe for viewing status or switching saved networks (shares Android's `WifiConfigStore.xml` with `tk-wi`). Note that toggling the Wi-Fi radio completely off and back on re-initializes `p2p0`, which can clear `NetWatchDog`'s `mSkipNetworkRestart` latch until `OOBE_STARTED` is re-broadcast—prefer **`tk-wi`** (Section 4) or reboot if you manually cycle the radio off/on.
* **Applications (`ApplicationsActivity`):** Opens blank with Amazon's app-management hooks disabled; manage apps via ADB or a third-party file/package manager.
* **Factory Reset (`My Fire TV`):** Avoid triggering factory reset from inside Android Settings—always use **TWRP** (Section 2) so Magisk, TrustZone, and custom provisioning stay clean.

---

## 9. Environment Verification & Telemetry Audit Commands

Run this single read-only audit block over ADB (USB or Wi-Fi) to verify that all layers of Tarak's neutralization, stability guards, hotkey/BT helpers, Wi-Fi ADB masking, firewall plumbing, and static `exFAT` toolkit are active:

~~~bash
adb shell "su -c '
echo \"=== 1. READ-ONLY METRICS, RAM TMPFS, HEADROOM & 6 MAGISK OVERLAY MASKS ===\";
mount | grep -E \"/data/metrics|/data/logd|/data/vitals|vizzini|tcomm|mattercohost|whad_app|neo\.delegateservice|TIFObserverService\";
df -h /data/logd /data/vitals;

echo \"=== 2. LAB126 NATIVE INIT DAEMON STATUS (EXPECT: stopped) ===\";
getprop | grep -E \"init.svc.(perfstatsd|whad_cc|neo-coordinator|neo-init|perfmonitord|inlocservice|integrity_logger|wlan_stats|smarthomed)\";

echo \"=== 3. STUBBED TELEMETRY XML FEATURES CHECK (EXPECT: CLEAN) ===\";
pm list features | grep -E \"(com\.amazon\.feature\.(wifidiags|adep|hybrid_adid|inloc|amazon_sensor_manager\.remote_discovery)|amazon\.service\.amazon_logd|fireos\.software\.(eve|signalcatcher)|com\.amazon\.(perfstats|ceviche|drcs|neo\.minerva))\" || echo \"0 stubbed telemetry features active.\";

echo \"=== 4. DISABLED AMAZON/FIREOS/TTS PACKAGES COUNT ===\";
pm list packages -d | grep -E \"amazon|fireos|ivona|svox\" | wc -l;

echo \"=== 5. SURGICAL COMPONENT DISABLES (SETTINGS.V2, IMP, QUICKSETTINGS, WEBVIEW [7]) ===\";
for pkg in com.amazon.tv.settings.v2 com.amazon.imp com.amazon.tv.quicksettings.ui com.amazon.webview.chromium; do
    echo \"--- \$pkg ---\";
    dumpsys package \$pkg | awk \"/disabledComponents:/{flag=1;next}/enabledComponents:/{flag=0}flag\";
done;

echo \"=== 6. REMAINING AMAZON/ARCUS SCHEDULED JOBS (EXPECT: NONE) ===\";
dumpsys jobscheduler | grep -E \"JOB #.*(amazon|arcus)\" || echo \"0 Amazon/Arcus jobs scheduled.\";

echo \"=== 7. SCREENSAVER, SLEEP, PROVISIONING & WI-FI ADB DSN ISOLATION ===\";
printf \"screensaver_components : %s\n\" \"\$(settings get secure screensaver_components)\";
printf \"screen_off_timeout     : %s\n\" \"\$(settings get system screen_off_timeout)\";
printf \"sleep_timeout          : %s\n\" \"\$(settings get secure sleep_timeout)\";
printf \"provisioned/setup/lock : %s / %s / %s / %s\n\" \
    \"\$(settings get global device_provisioned)\" \
    \"\$(settings get secure user_setup_complete)\" \
    \"\$(settings get secure tv_user_setup_complete)\" \
    \"\$(settings get global com.amazon.tv.oobe.RESTRICT_REMOTE_BUTTONS)\";
printf \"adb_tcp_port / guid    : %s / %s\n\" \
    \"\$(getprop service.adb.tcp.port)\" \
    \"\$(getprop persist.adb.wifi.guid)\";

echo \"=== 8. JANITOR SHELL & WI-FI WATCHDOG STABILITY ===\";
printf \"janitor PID : %s | wpa_supplicant PID : %s | CMD_START_CONNECTs : %s\n\" \"\$(cat /dev/tarak_sweep.pid 2>/dev/null)\" \"\$(pidof wpa_supplicant)\" \"\$(dumpsys wifi 2>/dev/null | grep -c CMD_START_CONNECT)\";

echo \"=== 9. TARAK VIZZINI STUB v5, TARAK BT HELPER & INTENT RESOLVERS ===\";
pm path com.tarak.vizzinistub;
pm path com.tarak.bt || echo \"com.tarak.bt not yet installed (auto-installs on first tk-bt run)\";
dumpsys package com.tarak.vizzinistub | grep -E \"versionCode=|PRIVILEGED|VIEW_SETTINGS_SEARCH: granted=|LAUNCHER_SETTINGS: granted=\";
cmd appops get com.tarak.vizzinistub | grep \"MANAGE_EXTERNAL_STORAGE\" | head -n 1;
dumpsys package providers | grep -i vizzini;
for cmd in \
    \"-a android.settings.SETTINGS\" \
    \"-a com.amazon.tv.action.NAVIGATE_TO_RECENTS\" \
    \"-a android.intent.action.VIEW -d livetv://showGuideButtonContent\" \
    \"-a android.intent.action.VIEW -d amzns://apps/android?asin=B00OGRMULA\"; do
    res=\$(cmd package resolve-activity \$cmd 2>/dev/null | grep \"name=\" | head -n 1 | tr -d \" \");
    printf \"  %-58s -> %s\n\" \"\$cmd\" \"\${res:-NONE}\";
done;

echo \"=== 10. TK-FW HOSTS INODE, CORE COUNT (>=42), IPTABLES CHAIN & ACTIVE NON-LOCAL SOCKETS ===\";
stat -c \"%i %n\" /system/etc/hosts /data/adb/modules/tarak/system/etc/hosts;
printf \"Active 0.0.0.0 sinkhole lines : %s\n\" \"\$(grep -c \"^0\.0\.0\.0 \" /system/etc/hosts)\";
iptables -S TK_FW_OUT 2>/dev/null || echo \"TK_FW_OUT chain not initialized\";
netstat -tupn 2>/dev/null | grep -v \"127.0.0.1\";

echo \"=== 11. STATIC EXFAT TOOLKIT, TK-EX & TK-NET SYMLINK ===\";
ls -la /data/adb/modules/tarak/bin/ /system/bin/tk-ex /system/bin/tk-net;
/data/adb/modules/tarak/system/bin/tk-ex status
'"
~~~

---

## 10. Rebuilding Binaries & APKs From Source (Workstation & On-Device Reference)

Located in the `tarak_release_v2.5/` release tree:
* **`src/BluetoothPairTool.java` & `src/WifiTool.java`:** Java sources for `tk-bt` (Classic BR/EDR + BLE pairing/profile attachment via `TarakBtHelper` Binder handoff, including v2.5 `classifyPeripheral` CoD decoding) and `tk-wi` (saved Wi-Fi profile activation).
* **`src/tk-bt`, `src/tk-wi`, `src/tk-kp`, `src/tk-fw`, `src/tk-ex`:** Standalone shell utilities deployed into `/system/bin/`.
* **`src/r8.jar` *(not tracked in git)*:** Google D8/R8 Dex compiler used on the Linux workstation to compile JVM `.class` bytecode into Android Dalvik `classes.dex`. If rebuilding `tarak.jar` or the helper APKs from a fresh clone, place a copy of `r8.jar` / `d8.jar` (from [Android SDK Build-Tools](https://developer.android.com/tools/releases/build-tools) or Google's Maven repository under `com.android.tools:r8`) at `src/r8.jar`.
* **`src/rebuild_and_deploy.sh`:** Compiles `BluetoothPairTool.java` and `WifiTool.java` against API 30 stubs, packages `tarak.jar`, and deploys it to `/data/adb/modules/tarak/tarak.jar`.
* **`src/bt_helper/`:** Self-contained, auditable source tree for `TarakBtHelper.apk` (`BtScanRunner.java`, `build_manifest.py` binary `AndroidManifest.xml` packer with zero `aapt`/`apksigner` dependencies, and `build_and_deploy.sh`). Compiles, signs (auto-generating a local keystore if absent), copies into `/data/adb/modules/tarak/TarakBtHelper.apk`, and installs `com.tarak.bt` with permissions pre-granted (`pm install -r -g`).
* **`src/vizzini_stub/`:** Self-contained source tree for `TarakVizziniStub.apk` v5 (`StubProvider.java`, `RecentsTrampolineActivity.java`, `tarak_buttons.json`, `build_manifest.py`, and `build_and_deploy.sh`, which purges `/data/system/package_cache/*/TarakVizziniStub*`, preserves any existing `/sdcard/tarak_buttons.json`, and supports `ADB_SERIAL=...` when both USB and Wi-Fi ADB are attached). Uses a persistent local signing keystore kept **outside** the release tree at `~/Downloads/tarak_keys_PRIVATE/tarak_stub.jks` (overrideable via `TARAK_KEYSTORE`).
* **`build_exfat_tools_on_device.sh` & `exfat_bin/`:** Reproducible on-device builder that spins up a temporary Alpine `3.23.8` `armv7` chroot directly on `karat` (zero PC cross-compiler or cloud CI dependency), verifies upstream source tarballs (`relan/exfat` v1.4.0 + `exfatprogs` 1.4.5), compiles static PIE ARMv7 binaries (`mount.exfat-fuse`, `mkfs.exfat`, `fsck.exfat`), strips and pulls them into `exfat_bin/`, and cleans up the chroot automatically.

~~~bash
# Rebuild and deploy tarak.jar
cd ~/Downloads/tarak_release_v2.5/src
./rebuild_and_deploy.sh

# Rebuild and deploy TarakBtHelper.apk (no reboot required)
cd ~/Downloads/tarak_release_v2.5/src/bt_helper
./build_and_deploy.sh

# Rebuild and deploy TarakVizziniStub.apk v5 + privapp-permissions-tarak.xml + default tarak_buttons.json (reboot required)
cd ~/Downloads/tarak_release_v2.5/src/vizzini_stub
ADB_SERIAL=<STICK_IP>:5555 ./build_and_deploy.sh

# Recompile the three static ARMv7 exFAT ELFs natively on karat (reproducible, zero cloud dependency)
cd ~/Downloads/tarak_release_v2.5
./build_exfat_tools_on_device.sh
~~~

---

## Appendix A: Workstation Key Backups & Live-Linux Restore

### How ADB Keys Work
When you run `adb start-server` on your computer for the first time, ADB creates a hidden folder in your home directory (`~/.android/`) containing two files:
1. **`adbkey` (Private Key):** Never leaves your computer. Keep this secret.
2. **`adbkey.pub` (Public Key):** Pushed to the Fire Stick so the Stick recognizes and trusts your computer's `adbkey`.

If you run Linux in **Live USB / Live CD mode** without persistence, rebooting the laptop wipes `~/.android/`. On the next boot, ADB generates a brand-new key pair that will no longer match the `adbkey.pub` stored on your Fire Stick—causing ADB to report `unauthorized`.

*(If you also rebuild `TarakVizziniStub.apk` or `TarakBtHelper.apk`, back up your signing keystores in `~/Downloads/tarak_keys_PRIVATE/` alongside `~/Downloads/adb_keys_PRIVATE/` on persistent storage—never inside the shareable `tarak_release_v2.5/` folder—so future rebuilds retain the same APK signatures.)*

### 1. Backing Up Your PC's Key Pair to External/Persistent Storage
Run these commands once to save your PC's key pair to a backup folder (and copy both `*_PRIVATE` folders onto a persistent USB drive):

~~~bash
mkdir -p ~/Downloads/adb_keys_PRIVATE && chmod 0700 ~/Downloads/adb_keys_PRIVATE
cp ~/.android/adbkey ~/.android/adbkey.pub ~/Downloads/adb_keys_PRIVATE/
chmod 0600 ~/Downloads/adb_keys_PRIVATE/adbkey
chmod 0644 ~/Downloads/adb_keys_PRIVATE/adbkey.pub
~~~

### 2. Restoring Your PC's Key Pair After a Live-Linux Reboot
If your Live Linux laptop reboots or loses power, restore your saved key pair into `~/.android/` and restart the ADB server so the Fire Stick immediately recognizes your PC again:

~~~bash
mkdir -p ~/.android
cp ~/Downloads/adb_keys_PRIVATE/adbkey ~/Downloads/adb_keys_PRIVATE/adbkey.pub ~/.android/
chmod 0600 ~/.android/adbkey
chmod 0644 ~/.android/adbkey.pub
adb kill-server
adb start-server
adb devices
~~~

---

## Usage & Upstream Attribution
Tarak's original shell scripts, clean-room Java utilities, configurations, and documentation are shared freely to use, study, adapt, or pass along as-is at your own discretion and responsibility.

The statically linked external-storage binaries in `exfat_bin/` (and inside `Tarak-v2.5-FireOS8-TWRP.zip`) are built unmodified from upstream open-source projects via `build_exfat_tools_on_device.sh` and remain governed by their respective upstream licenses:
* **`mount.exfat-fuse`:** [relan/exfat](https://github.com/relan/exfat) `v1.4.0` (GNU GPLv2), statically linked with [libfuse3](https://github.com/libfuse/libfuse) (GNU LGPLv2.1).
* **`mkfs.exfat` & `fsck.exfat`:** [exfatprogs](https://github.com/exfatprogs/exfatprogs) `v1.4.5` (GNU GPLv2).
