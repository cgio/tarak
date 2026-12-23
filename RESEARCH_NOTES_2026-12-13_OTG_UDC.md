# Tarak v2.5 Research Notes — OTG Hardware & `udc-core` Audit (2026-12-13)

## Target Device & Baseline
- **Device:** Amazon Fire TV Stick 4K Max (2nd Gen) — `AFTKRT` / `karat` (MT8696, Fire OS 8)
- **Network / ADB:** `<STICK_IP>:5555` (Wi-Fi ADB), `tarak` `v2.4` active in `/data/adb/modules/tarak/`
- **Current Physical State:** Direct OEM Amazon power brick + OEM Amazon Micro-USB cable (100% stable, zero reboots).

---

## 1. Hardware Diagnostics & Inventory
- **DEFECTIVE / RETIRED:**
  - *AreMe OTG Cable Adapter for Fire TV Stick 4K, Black* (~$6)
  - Failed to assert OTG Host mode (`y_cable=0`, `11201000.usb` unbound).
  - Overly tight USB-A female port; mechanical stress exposed a power-rail fault causing continuous brownout reboot loops on the OEM Amazon 5.25V/1A brick (initially masked by higher voltage headroom on the Anker 20W brick).
- **VERIFIED HEALTHY (Retain for Replacement OTG Y-Cable):**
  - Anker 511 Charger (Nano Pro), Model `A2637` (20W USB-C, PIQ 3.0)
  - Cable Matters Braided USB-C to Micro-USB 2.0 Cable (6.6 ft, Black)
  - Cable Matters 4-in-1 USB 3.0 Hub with Gigabit Ethernet
  - Samsung USB-A Flash Drive (`TARAK_USB`, formatted FAT32)
  - OEM Amazon power brick + OEM Amazon Micro-USB cable

---

## 2. Bootloader (`LK`) & Kernel (`mtu3`) USB Findings
- **Device Tree (`/sys/firmware/devicetree/base`):**
  - `soc/usb@11201000`: `default_mode=peripheral`, child node `xhci@11200000`.
  - `extcon_iddig` and `odm/extcon_iddig`: both `status = disabled`.
  - Pinctrl GPIO interface: `/sys/devices/platform/soc/10005000.pinctrl/mt_gpio`.
- **Kernel Filesystem Support:**
  - Built-in: `vfat`, `ext4` (no native `exfat` or `ntfs`).
- **Observed Bootloader Cmdline Flags & Driver State:**
  - *Anker 511 + Cable Matters cable + AreMe OTG (with or without hub):* `y_cable=0 usb_extconn=3` (`NONSTANDARD_CHARGER`) → `11201000.usb` unbound.
  - *Direct OEM Amazon brick + OEM cable:* `y_cable=0 usb_extconn=4` (`STANDARD_CHARGER`) → `11201000.usb` unbound.
- **Manual Driver Bind Test (`echo "11201000.usb" > /sys/bus/platform/drivers/mtu3/bind`):**
  - Returned `bind_rc=1`.
  - `dmesg` output:
    - `mtu3 11201000.usb: Can't support extended connector line type: NONSTANDARD_CHARGER (3)`
    - `mtu3: probe of 11201000.usb failed with error -1`
  - Confirms Amazon's `mtu3` driver intentionally refuses to probe on wall-powered boots (`y_cable=0`), leaving `/sys/class/udc` and `/sys/bus/usb/devices` empty.

---

## 3. `udc-core` / `adbd` FunctionFS 1 Hz Loop (Stock Fire OS 8 Behavior)
- **Trigger Chain:**
  1. `adbd` (`/apex/com.android.adbd/bin/adbd`) runs TCP `:5555` and a `UsbFfs` worker thread targeting `/dev/usb-ffs/adb/ep0`.
  2. Every ~1.05s, `adbd` writes descriptors/strings (`read descriptors` / `read strings`), sets `sys.usb.ffs.ready=1`, and waits 1s for `FUNCTIONFS_BIND`.
  3. `/system/etc/init/hw/init.usb.configfs.rc:20` fires on `sys.usb.ffs.ready=1 && sys.usb.config=adb && sys.usb.configfs=1`:
     - `symlink .../ffs.adb .../configs/b.1/f1` fails (`File exists`).
     - `write /config/usb_gadget/g1/UDC 11201000.usb` fails (`No such device` → `udc-core: couldn't find an available UDC or it's busy`).
  4. `adbd` logs `timed out while waiting for FUNCTIONFS_BIND, trying again`, tears down `UsbFfsConnection`, and repeats.
- **Measured Overhead:**
  - CPU: ~0.6% `init` + ~0.2% `adbd` (~10 CPU-seconds combined over ~20 min uptime).
  - Log Churn: ~6 `dmesg` lines/sec + ~10 `logcat` lines/sec — rapidly wraps kernel ring buffer and evicts early-boot logs.
- **Hard Constraint (No Lockout):**
  - `init.usb.configfs.rc` executes `stop adbd` whenever `sys.usb.config=none`. **Never** set `sys.usb.config=none` to suppress the loop or Wi-Fi ADB (`:5555`) will drop.

---

## 4. `tarak` `v2.4` Code Touchpoints (Bonus Catch)
- `/data/adb/modules/tarak/post-fs-data.sh` (lines 8–11):
  - `resetprop persist.service.adb.enable 1`
  - `resetprop persist.sys.usb.config adb`
  - `resetprop sys.usb.config adb`
  - `setprop sys.usb.config adb`
- `/data/adb/modules/tarak/service.sh` (lines 148–153):
  - Enforces `adb_allowed_connection_time 0`, `development_settings_enabled 1`, `adb_enabled 1`, `persist.adb.wifi.guid`, and re-applies `persist.sys.usb.config=adb` / `sys.usb.config=adb`.
- `/data/adb/modules/tarak/system/bin/tk-net:471` & `tk-wi:471`:
  - Restart `adbd` via `stop adbd; start adbd`.

---

## 5. Open Test Matrix for Next Session (After Replacement OTG Y-Cable Arrives)
1. **Cold-boot OTG baseline:** Confirm `y_cable=1` in `/proc/cmdline`, `mtu3` + `xhci-mtk` bound to `11201000.usb`, and root hub visible in `/sys/bus/usb/devices`.
2. **`tarak` `sys.usb.config=adb` vs. OTG Host compatibility:** Verify whether forced `sys.usb.config=adb` interferes with Cable Matters hub (`eth0` + USB ports) or `TARAK_USB` (`sm list-disks` / `vold`) on `karat`.
3. **Optional `v2.5` `udc-core` churn mitigation:** Only if safe across all 3 modes (wall power `y_cable=0`, PC USB ADB on `mx1`, and OTG Host `y_cable=1`) without risking `:5555` Wi-Fi ADB or USB recovery.

---

## 6. Verified OTG Replacement, Hub, Hot-Swap & Cold-Boot Results (2026-12-16)
- **VERIFIED WORKING OTG ACCESSORY:**
  - *AuviPal 2-in-1 Micro-USB OTG Y-Cable* (2-pack, Amazon US)
  - Clean mechanical fit for `TARAK_USB`; properly asserts OTG Host mode and isolates power-leg signaling.
- **Bootloader & Kernel State (Verified on BOTH OEM 5.25V/1A Brick AND Anker 511 20W + Cable Matters USB-C-to-Micro-USB):**
  - `/proc/cmdline`: `y_cable=1 usb_extconn=2`
  - `/sys/devices/platform/soc/11201000.usb/driver` → `mtu3` (bound)
  - `/sys/class/udc/11201000.usb` present; `/config/usb_gadget/g1/UDC` = `11201000.usb`
  - Root hubs initialized via `11200000.xhci` (`xhci-mtk`): `usb1` (480 Mbps) & `usb2` (10000 Mbps)
  - **`udc-core` 1 Hz spam count:** `0` (binding `11201000.usb` satisfies `init.usb.configfs.rc` / `adbd` automatically—no `tarak` UDC workaround required when OTG Host mode is active).
- **`tarak` `sys.usb.config=adb` Compatibility Verdict:**
  - Forced `persist.sys.usb.config=adb` + `sys.usb.config=adb` does **not** block OTG Host enumeration, USB hub devices, `eth0`, or `vold` external storage mounting while Wi-Fi ADB (`:5555`) remains active.
- **Cable Matters 4-in-1 USB 3.0 Hub + Gigabit Ethernet Topology:**
  - `1-1` (`0bda:5411`): Realtek USB 2.1 Hub (480 Mbps)
  - `1-1.4` (`0bda:8153`, `350mA`): Realtek RTL8153B Gigabit LAN → auto-bound to `r8152 v1.11.11` as `eth0` (`NO-CARRIER,UP` when unplugged; missing optional `rtl_nic/rtl8153b-2.fw` falls back cleanly to onboard ROM).
  - `1-1.1` (`090c:1000`, `300mA`): Samsung Flash Drive (`TARAK_USB`, UUID `D43A-425A`, 60 GB `vfat`).
- **Hot-Swap & Cold-Boot Stability:**
  - Hot-swapping `TARAK_USB` directly to Hub + `TARAK_USB` on Anker 511 succeeded with zero reboots and full FUSE R/W pass at `/storage/D43A-425A`.
  - Cold `adb reboot` with full stack attached (Anker 511 + AuviPal OTG + Hub + `TARAK_USB`) booted cleanly and auto-mounted `public:8,1` (`D43A-425A`, 60G).
- **Storage Extensibility Capabilities:**
  - `sm has-adoptable` = `true` (`vold.has_adoptable=1`, `persist.sys.fuse=true`).
  - Portable (`public`) `vold` volumes require FAT32 (hard 4 GiB - 1 byte single-file limit; stops >4 GB 4K TiviMate recordings).
  - Candidates for 4 GB+ local recording tests: (a) `sm partition disk:8,0 private` / `mixed` (encrypted adoptable `ext4`/`f2fs`), or (b) rooted unencrypted `ext4` mount bound into `/data/media/0/` via `service.sh`.

---

## 7. Storage Permissions, `ext4` Empirical Tests & `exFAT`/`fuseblk` Audit (2026-12-16)
- **App Storage Permissions (`persist.sys.fuse=true`, no `DocumentsUI` on Fire OS 8):**
  - `ar.tvplayer.tv` (`u0_a256`, TiviMate) and `com.mixplorer.beta` (`u0_a257`, MiXplorer) had `MANAGE_EXTERNAL_STORAGE: allow` and detected FAT32 `TARAK_USB` immediately.
  - `fr.vroot.vfiles` (`u0_a258`, VFiles) was `default` (rejected); granting `appops set fr.vroot.vfiles MANAGE_EXTERNAL_STORAGE allow` + `am force-stop` exposed `TARAK_USB` immediately without SAF/`DocumentsUI`.
  - FAT32 baseline verified: 52 MB UTF-8 (Japanese) `.ts` TiviMate recording wrote cleanly.
- **Unencrypted `ext4` Tests (`/dev/block/sda1`, UUID `b264c518-e62d-463d-b6ef-b36d43046b61`, `-m 0 -L TARAK_USB`):**
  - On-device tools present: `/system/bin/mkfs.ext4`, `e2fsck`, `tune2fs`, `blkid`.
  - Cold-boot `vold` behavior: parks `public:8,1` cleanly as `unmountable` with zero Fire OS UI error banners/toasts.
  - Mounted at `/data/media/0/TARAK_USB` (auto-propagates to `/mnt/pass_through/0/emulated/0/TARAK_USB` via `shared:33`):
    - **Over-4 GiB write test:** 4.5 GiB file through `/storage/emulated/0/TARAK_USB` **PASS**.
    - **Live TiviMate 1080p recording & playback:** **PASS** (smooth playback, zero lag).
    - **Cross-app access (Option A, FUSE-only):** VFiles copied TiviMate's `.ts` file cleanly. *(Note: `su <uid>` shell tests produce false-negative `Permission denied` because Magisk `su` strips supplementary group `9997` `everybody`.)*
    - **FUSE `statfs` quirk:** `/storage/emulated/0/TARAK_USB` reports internal `/data` (`12G` / `9.0G` free) while `/data/media/0/TARAK_USB` reports real USB capacity (`59G`). Direct bind-mount over `/mnt/user/0/emulated/0/TARAK_USB` fixes `statfs` to `59G` with zero SELinux denials, but exposes raw `0600` app ownership (breaking cross-app reads without ACLs).
  - **Linux ↔ Stick `ext4` round-trip findings:**
    - Files created via Android MediaProvider (`u0_a243`) land as `0600` (`10243:10243`), showing padlocked/unreadable to non-root desktop Linux users (`uid 1000`) until `chmod 0666` before unmount.
    - Files created on MX Linux (`1000:1000`) land as `u:object_r:unlabeled:s0` and trigger `mediaprovider_app` `avc: denied { getattr }`—resolved cleanly by mounting `ext4` with `defcontext=u:object_r:media_rw_data_file:s0` (verified supported by `karat` kernel).
  - **Cross-platform limitation:** Windows and macOS lack native `ext4` mount support.
- **`exFAT` via `fuseblk` Feasibility (Cross-Platform Target for `tarak` `v2.5`):**
  - Kernel config: `CONFIG_EXFAT_FS` unset, `CONFIG_NTFS_FS` unset, `CONFIG_FUSE_FS=y`, `CONFIG_EXT4_FS_POSIX_ACL=y`, `CONFIG_MODULES=y`.
  - Userspace ABI: `armeabi-v7a` (`ARMv8 Processor rev 0 (v8l)`, features include `vfpv4`, `neon`, `idiva`, `idivt`).
  - **Stock SELinux policy already supports `fuseblk` (`/vendor/etc/selinux/vendor_sepolicy.cil`):**
    - `(genfscon fuseblk / (u object_r fuseblk ((s0) (s0))))`
    - Included in both `sdcard_type` and `mlstrustedobject` (eliminates `unlabeled` SELinux issues and likely needs zero custom `magiskpolicy` rules).
  - **Build decision:** Compile a single static `armv7` `mount.exfat-fuse` binary from upstream `relan/exfat` `v1.4.0` (GPLv2+, FUSE 3) + Alpine `v3.23` `fuse3-static` via GitHub Actions (reproducible, zero `mx1` RAM pressure, 0% idle CPU when mounted, zero processes when unmounted).

---

## 8. Native `mount.exfat-fuse` Build & Live `exFAT` (`fuseblk`) Validation (2026-12-17)
- **Reproducible On-Device Build (`build_exfat_fuse_on_device.sh`):**
  - Built natively on `karat` inside a throwaway Alpine `3.23.8` `armv7` chroot (`ef53a3a88f1a4d1ff7c3487b2d388ad55b192e3d59cb250e2e24731422a58c5c`) from upstream `relan/exfat` `v1.4.0` (`a1cfedc55e0e7a12c184605aa0f0bf44b24a3fb272449b20b2c8bbe6edb3001e`) + `fuse3-static` (`3.18.3-r0`), zero `mx1` RAM load, zero cloud/billing dependency.
  - Output binary: `mount.exfat-fuse` (`411,568` bytes / `402K`, ARM EABI5 static-pie, stripped, `FUSE exfat 1.4.0 (libfuse3)`).
  - SHA-256: `f8ac754c368958ddb97dda3d567eeef97cc8b4fb7d8adfb6a24404453d3e15b7`.
- **Live `TARAK_USB` (`exfat`, UUID `7BFC-484E`, 128 KiB cluster size) Results:**
  - `vold` parks `public:8,1` cleanly as `unmountable` with zero Fire OS UI toast/banner spam.
  - Mount pattern: `mount.exfat-fuse -o uid=1023,gid=9997,umask=0000,noatime /dev/block/sda1 /data/media/0/TARAK_USB` + `mount -o bind /data/media/0/TARAK_USB /mnt/user/0/emulated/0/TARAK_USB`.
  - Stock SELinux context auto-applied: `u:object_r:fuseblk:s0`; **0** `avc: denied` hits in `dmesg`.
  - Capacity at `/storage/emulated/0/TARAK_USB`: real **`60G`** (vs. `12G` internal `/data`).
  - Live 4K/50fps TiviMate recording (19 s / `50M`, ~21 Mbps): instant playback + clean cross-app copy & `from_mx.txt` read in VFiles.
  - Real >4 GiB sequential write test: `4,404,019,200` bytes (`4.1 GiB`) in `220.85 s` (**`19 MB/s`** sustained, ~152 Mbps).
  - Daemon footprint: `364 KB`–`1096 KB` RSS while mounted; clean unmount (`umount` bind first, then base) leaves `UNMOUNTED_CLEAN` and `DAEMON_EXITED_CLEAN` (0 processes).
  - MX Linux round-trip: `fsck.exfat -n` reported `clean. directories 3, files 3`; 49.7 MB `.ts` clip thumbnailed with zero padlocks as unprivileged user `demo`.

---

## 9. Unified Static `exFAT` Toolkit, `tk-ex` Utility & Cold-Boot Verification (2026-12-17)
- **Unified Reproducible Build (`build_exfat_tools_on_device.sh`, `END_TO_END_EXIT_0`):**
  - Compiled natively on `karat` inside Alpine `3.23.8` `armv7` chroot (`util-linux-dev` + `util-linux-static` added for `exfatprogs` `libblkid`), zero cloud dependency, bit-for-bit reproducible across runs (verified while live-streaming TiviMate).
  - Deployed to `/data/adb/modules/tarak/bin/` (`root:root`, `0755`):
    - `mount.exfat-fuse` (`402K`, `relan/exfat` `v1.4.0`, `libfuse3`): `f8ac754c368958ddb97dda3d567eeef97cc8b4fb7d8adfb6a24404453d3e15b7`
    - `mkfs.exfat` (`222K`, `exfatprogs` `1.4.5`, supports `-P mbr` whole-disk formatting): `48549c59c94edf19416e23e7d46dcd1f60b8af0641cd20b53edb2513e2410020`
    - `fsck.exfat` (`103K`, `exfatprogs` `1.4.5`): `9349a9a99d847be77aeb6696855b5c0d738d4449a5cf595dffa7d38e6a0544b1`
- **`src/tk-ex` Deployed (`/data/adb/modules/tarak/system/bin/tk-ex`, 785 lines):**
  - Self-elevates into PID 1 global mount namespace (`su -mm`) so bare `tk-ex` works directly from `PATH`.
  - Subcommands: `status` (screen-safe default), `status -i` (opt-in `sysfs` VID:PID, manufacturer, product, serial, port, speed, UUID), `mount` (multi-drive `exfat` + `ext4` fallback, `USB_EX` unlabeled fallback, console format guidance), `eject` (bind-first unmount + daemon exit verify + empty stub dir removal), `check` (`fsck.exfat -n` / `--repair`, refuses mounted), `format` (strict `/dev/block/sd*` allowlist, hardware ID confirmation, typed `FORMAT <dev>` gate), `boot [on|off|status]`.
- **Zero-Daemon Boot Hook (`src/service.sh` line 384):**
  - Added one-shot `/data/adb/modules/tarak/system/bin/tk-ex mount --boot 2>/dev/null` after `tk-fw --restore` (skippable via `tk-ex boot off`; exits immediately if no USB drive attached).
  - **Cold-Reboot Verified:** Bare `which tk-ex` -> `/system/bin/tk-ex`; `/dev/block/sda1` (`TARAK_USB`) auto-mounted at `/storage/emulated/0/TARAK_USB` (`direct-bind (true capacity)`, `60G`, `460 KB`–`760 KB` RSS, `0%` idle CPU, zero `avc: denied` hits).

---

## 10. Kumquat Remote Settings Button Audit & Power-Off Policy (2026-12-17)
- **Target Baseline:** Tarak specifically targets **Fire OS 8.1.8.5** on `karat` (Fire TV Stick 4K Max 2nd Gen).
- **Physical Settings (Gear) Button Trace (BLE Kumquat Remote, `Vendor_0171_Product_0427.kl`):**
  - Raw scan code `249` (`0x00f9`) maps to `SETTINGS` (`KEYCODE_SETTINGS` / `176`). Both short-press and long-press dispatch the exact same ordered implicit broadcast `amazon.intent.action.SETTING_BUTTON_PRESSED`, gated by `com.amazon.permission.RECEIVE_SETTING_BUTTON_PRESSED_ACTION` (`prot=signature|amazon`, not grantable to third-party-signed `/system/priv-app`).
  - Receiver #0 (`priority=997`): `com.amazon.tv.quicksettings.ui/.SettingButtonPressReceiver` → opens stock Quick Settings slide-out (`OverlaySettingsService`).
  - Receiver #1 (`priority=0`): `com.amazon.tv.settings.v2/.hud.SettingsButtonReceiver` → opens legacy 4-tile `HudActivity` (mostly non-functional after debloat; only Sleep works).
  - Verified zero-daemon intercept is technically feasible via `.kl` overlay (`SETTINGS` → `CALCULATOR`) + `TarakVizziniStub` `CATEGORY_APP_CALCULATOR` filter, with `input keyevent 176` restoring the slide-out on demand.
- **Decision (Option A — Keep Lean, Skip `.kl` Overlay):**
  - Keep physical Gear button at stock Quick Settings slide-out; keep adjacent **Recents** (overlapping squares) button mapped via `TarakVizziniStub` to dual-pane `SETTINGS_SEARCH` (matching ChillHub's gear icon). Zero `.kl` overlay maintenance across remote revisions.
- **Restart Path & Intentional Omission of Software Shutdown (for v2.5 Docs):**
  - **Restart path:** Open Settings Search (Recents button or ChillHub gear) → select **`r`** in the left keyboard pane → select **Restart** in the right pane → **My Fire TV** → **Restart**.
  - **Sleep path:** Search **`s`** → **Sleep** (second item below Screensaver).
  - **No software Shut Down:** Intentionally omitted because a Fire Stick has no physical power button and Bluetooth is dead when powered off (so the remote cannot wake it, risking false "bricked device" reports). Users seeking true zero-power isolation should physically unplug USB power or use a switched outlet strip.

---

## 11. v2.5 TWRP Packaging Audit & Pre-Release Test Queue (2026-12-17)
- **`tk-ex format` Safety Gates Verified:**
  - Refused `/dev/block/mmcblk0` (`not a USB /dev/block/sd* device`).
  - Refused mounted `/dev/block/sda1` (`currently mounted. Run 'tk-ex eject /dev/block/sda1' first`).
- **TWRP `update-binary` Fixes Required for `v2.5`:**
  - Add `chmod 0755 "$MODPATH/bin/"* 2>/dev/null` right after `chmod 0755 "$MODPATH/system/bin/"* 2>/dev/null` so the blanket `chmod 0644` pass does not strip `+x` off `bin/mount.exfat-fuse`, `bin/mkfs.exfat`, and `bin/fsck.exfat`.
  - Bump version banners in `update-binary` and `module.prop` to `v2.5`.
  - Sync latest `tarak.jar` (`14267`B, 2026-12-13) from `src/` / live module, include `src/tk-ex`, `bin/{mount.exfat-fuse,mkfs.exfat,fsck.exfat}`, and updated `service.sh` (with one-shot `tk-ex mount --boot`).
  - Pack with `zip -y` if preserving `system/bin/tk-net -> tk-wi` as a symlink.
- **Screenshots Staging Path:** `~/Downloads/tarak_release_v2.4/screenshots/` (archival samples from `/sdcard/Pictures/Screenshots/` on `karat`).
- **Pending Hardware Tests Before Cutting `v2.5` Release:**
  1. Multi-drive USB hub test (plug second stick alongside `TARAK_USB` to verify `sda1` + `sdb1`, label collision handling, and targeted `tk-ex eject`).
  2. Live `tk-ex format` test on a spare throwaway USB stick (whole-disk `-P mbr`, immediate mount, `fsck.exfat -n` clean check).
