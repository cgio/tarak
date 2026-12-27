#!/system/bin/sh
sleep 10

# Post-FBE workstation ADB key injection (handles clean twrp format data first boot)
if [ -d /data/misc ] && [ -f /data/adb/modules/tarak/adbkey.pub ]; then
    ADB_DIR="/data/misc/adb"
    ADB_FILE="$ADB_DIR/adb_keys"
    KEY_VAL=$(head -n 1 /data/adb/modules/tarak/adbkey.pub | tr -d '\r')
    KEY_ADDED=0
    mkdir -p "$ADB_DIR" 2>/dev/null
    if [ -n "$KEY_VAL" ] && ! grep -qF "$KEY_VAL" "$ADB_FILE" 2>/dev/null; then
        echo "$KEY_VAL" >> "$ADB_FILE"
        KEY_ADDED=1
    fi
    chown 1000:2000 "$ADB_DIR" "$ADB_FILE" 2>/dev/null
    chmod 2770 "$ADB_DIR" 2>/dev/null
    chmod 0640 "$ADB_FILE" 2>/dev/null
    restorecon -RF "$ADB_DIR" 2>/dev/null
    chcon u:object_r:adb_keys_file:s0 "$ADB_FILE" 2>/dev/null
    if [ "$KEY_ADDED" = "1" ]; then
        stop adbd 2>/dev/null
        sleep 1
        start adbd 2>/dev/null
    fi
fi

# Lock down metrics mount
mount -o remount,ro /data/metrics 2>/dev/null

# Synchronize Linux Kernel Clock via cPanel RFC 868 (non-blocking)
(
    for i in 1 2 3 4 5 6; do
        if /data/adb/magisk/busybox rdate -s rdate.cpanel.net 2>/dev/null; then
            break
        fi
        sleep 3
    done
) &

# Halt Native Background Daemons
stop whad_cc
stop neo-coordinator
stop neo-init
stop perfmonitord
stop inlocservice
stop integrity_logger
stop wlan_stats
stop smarthomed

# Enforce late-spawn termination loop
(
    for i in 1 2 3 4 5 6; do
        sleep 10
        stop whad_cc
        stop inlocservice
        stop perfmonitord
        stop integrity_logger
        stop wlan_stats
        stop smarthomed
    done
) &

# Disarm Wi-Fi Diagnostic Probes
am broadcast -a com.amazon.android.service.wifidiags.STOP_WIFI_DIAGS 2>/dev/null
am broadcast -a com.amazon.android.service.wifidiags.SET_ENABLEWIFIDIAGS --ez val false 2>/dev/null

# Provisioning, Input & Baseline Configuration
settings put global device_provisioned 1
settings put secure user_setup_complete 1
settings put secure tv_user_setup_complete 1
settings put global auto_time_zone 0
settings put system sound_effects_enabled 0
settings put global com.amazon.tv.oobe.RESTRICT_REMOTE_BUTTONS 0
pm disable com.amazon.franktvinput 2>/dev/null
pm disable com.amazon.device.sync 2>/dev/null
pm disable com.amazon.device.sync.sdk.internal 2>/dev/null
pm disable com.amazon.client.metrics.api 2>/dev/null
pm disable com.amazon.device.metrics 2>/dev/null
pm disable com.amazon.device.telemetry.emitter 2>/dev/null
pm disable com.amazon.dp.logger 2>/dev/null
pm disable com.amazon.perfc 2>/dev/null
pm disable com.amazon.ssm 2>/dev/null
pm disable com.amazon.dcp 2>/dev/null
pm disable com.amazon.firetv.troubleshooting 2>/dev/null
pm disable com.amazon.tv.developer.dataservice 2>/dev/null
pm disable com.amazon.tcomm.client 2>/dev/null
pm disable com.amazon.tcomm.jackson 2>/dev/null
pm disable com.amazon.whisperplay.service.install 2>/dev/null
pm disable com.amazon.whasettings 2>/dev/null
pm disable com.amazon.device_remote_config_sync_service 2>/dev/null
pm disable com.amazon.dpcclient 2>/dev/null
pm disable com.amazon.fireos.cirruscloud 2>/dev/null
pm disable com.amazon.privacypassservice 2>/dev/null
pm disable com.amazon.tv.acr 2>/dev/null
pm disable com.amazon.ale 2>/dev/null
pm disable com.amazon.alexa.datastore.app 2>/dev/null
pm disable com.amazon.alexadirectivebrokerservice 2>/dev/null
pm disable com.amazon.aria 2>/dev/null
pm disable com.amazon.tv.alexanotifications 2>/dev/null
pm disable com.amazon.firetv.androidskillconnectioncapability 2>/dev/null
pm disable com.amazon.smarthomemapviewapp 2>/dev/null
pm disable com.amazon.rtcsessioncontroller 2>/dev/null
pm disable com.amazon.tv.ffsprovisioneeclient 2>/dev/null
pm disable com.ivona.orchestrator 2>/dev/null
pm disable com.ivona.tts.oem 2>/dev/null
pm disable com.svox.pico 2>/dev/null
pm disable com.amazon.ftvads.deeplinking 2>/dev/null
pm disable com.amazon.kso.blackbird 2>/dev/null
pm disable com.amazon.shoptv.client 2>/dev/null
pm disable com.amazon.shoptv.firetv.client 2>/dev/null
pm disable com.amazon.sneakpeek 2>/dev/null
pm disable com.amazon.spiderpork 2>/dev/null
pm disable com.amazon.tigris 2>/dev/null
pm disable com.amazon.gamehub 2>/dev/null
pm disable com.amazon.minitv.android.app 2>/dev/null
pm disable com.amazon.tv.earlyaccess 2>/dev/null
pm disable com.amazon.storm.lightning.tutorial 2>/dev/null
pm disable com.amazon.tmm.tutorial 2>/dev/null

# Chromium WebView hidden telemetry & crash-upload services (verified zero logcat spam)
pm disable com.amazon.webview.chromium/org.chromium.android_webview.services.MetricsUploadService 2>/dev/null
pm disable com.amazon.webview.chromium/org.chromium.android_webview.services.MetricsBridgeService 2>/dev/null
pm disable com.amazon.webview.chromium/org.chromium.android_webview.services.CrashReceiverService 2>/dev/null
pm disable com.amazon.webview.chromium/org.chromium.android_webview.services.AwMinidumpUploadJobService 2>/dev/null
pm disable com.amazon.application.compatibility.enforcer 2>/dev/null
pm disable com.amazon.android.marketplace 2>/dev/null
pm disable com.amazon.firebat 2>/dev/null
pm disable com.amazon.bueller.music 2>/dev/null
pm disable com.amazon.bueller.photos 2>/dev/null
pm disable com.amazon.cloud9 2>/dev/null
pm disable com.amazon.audiohome 2>/dev/null
pm disable com.amazon.aiondec 2>/dev/null
pm disable com.amazon.hedwig 2>/dev/null
pm disable com.amazon.spotify.mediabrowserservice 2>/dev/null
pm disable com.amazon.tv.ftvambient 2>/dev/null
pm disable com.amazon.csm.htmlruntime 2>/dev/null
pm disable com.amazon.sharingservice.android.client.proxy 2>/dev/null
pm disable com.amazon.tv.consents 2>/dev/null
pm disable com.amazon.tv.csapp 2>/dev/null
pm disable com.amazon.tv.ottssocompanionapp 2>/dev/null
pm disable com.amazon.tv.turnstile 2>/dev/null
pm disable com.amazon.ftv.profilepicker 2>/dev/null
pm disable com.amazon.ftv.xpicker 2>/dev/null
pm disable com.amazon.autopairservice 2>/dev/null
pm disable com.amazon.device.bluetoothpa 2>/dev/null
pm disable com.amazon.accessoryconfigservice 2>/dev/null
pm disable com.amazon.ace.sensorsd.service 2>/dev/null
pm disable com.amazon.livedeviceservice 2>/dev/null
pm disable com.amazon.tv.support 2>/dev/null
pm disable com.amazon.tv.routing 2>/dev/null
pm disable com.amazon.ftv.screensaver 2>/dev/null
pm disable com.amazon.ftvspatial 2>/dev/null
pm disable com.amazon.dialservice 2>/dev/null
pm disable com.amazon.awvflingreceiver 2>/dev/null
pm disable com.amazon.cast.sink 2>/dev/null
pm disable com.amazon.cpl 2>/dev/null
pm disable com.amazon.identity.auth.device.authorization 2>/dev/null
pm disable com.amazon.appaccesskeyprovider 2>/dev/null
pm disable com.amazon.device.details 2>/dev/null
pm disable com.amazon.tiramisubootsupport 2>/dev/null
pm disable com.amazon.providers.contentsupport 2>/dev/null
pm disable com.amazon.providers.tv 2>/dev/null
pm disable com.amazon.systemnotices 2>/dev/null
pm disable com.amazon.tv.notificationcenter 2>/dev/null
pm disable com.amazon.uxnotification 2>/dev/null
pm disable com.amazon.tv.legal.notices 2>/dev/null
pm disable com.amazon.tv.website_launcher 2>/dev/null
pm disable com.amazon.webview.chromium/com.amazon.webview.metrics.service.AWVMetricsService 2>/dev/null
pm disable com.amazon.webview.chromium/com.amazon.webview.awvdeploymentservice.service.AWVArcusService 2>/dev/null
pm disable com.amazon.webview.chromium/com.amazon.webview.awvdeploymentservice.service.AWVArcusContentProvider 2>/dev/null
settings put global adb_allowed_connection_time 0
settings put global development_settings_enabled 1
settings put global adb_enabled 1
case "$(getprop persist.adb.wifi.guid)" in adb-0000000000000000-*) ;; *) setprop persist.adb.wifi.guid adb-0000000000000000-tarak 2>/dev/null ;; esac
[ "$(getprop persist.sys.usb.config)" != "adb" ] && setprop persist.sys.usb.config adb
[ "$(getprop sys.usb.config)" != "adb" ] && setprop sys.usb.config adb
/data/adb/magisk/magisk --sqlite "REPLACE INTO policies (uid,policy,until,logging,notification) VALUES (2000,2,0,1,0);" 2>/dev/null

# Telemetry, Privacy & Metric Tables
# Defense-in-depth UI toggles: Tarak already neutralizes Amazon telemetry/ad daemons & hosts,
# but setting these keys ensures Privacy Settings UI defaults to OFF / opted-out out of the box.
settings put secure assistant '""'
settings put secure usage_metrics_upload_enabled 0
settings put secure USAGE_METRICS_UPLOAD_ENABLED 0
settings put secure usage_metrics_marketing_enabled 0
settings put secure anonymized_metrics_enabled 0
settings put secure limit_ad_tracking 1
settings put secure amz_limit_ad_tracking 1
settings put secure non_amz_limit_ad_tracking 1
settings put secure amazon_ambient_enabled 0
settings put global upload_apk_metrics 0
settings put global storage_optimizer_state_key 0

# Suppress 3-dot pulsing overlay & black scrim on Home press (KeyFeedbackUI / ProgressDotsView)
setprop persist.perfanimation.enabled false
setprop persist.traced.enable 0
setprop persist.sys.ota_allow_metered false

# Wi-Fi Polling & Captive Portal Suppression
settings put global wifi_scan_always_enabled 0
settings put global wifi_networks_available_notification_on 0
settings put global wifi_wakeup_enabled 0
settings put global captive_portal_mode 0
settings put global captive_portal_detection_enabled 0
settings put global captive_portal_use_https 0
settings put global captive_portal_http_url '""'
settings put global captive_portal_https_url '""'
settings put global captive_portal_fallback_url '""'
settings put global captive_portal_other_fallback_urls '""'

# Core Setup, OTA & System Watchdogs
pm disable-user --user 0 com.amazon.tv.oobe
pm disable-user --user 0 com.amazon.device.software.ota
pm disable-user --user 0 com.amazon.device.software.ota.override
pm disable-user --user 0 com.amazon.tv.forcedotaupdater.v2
pm disable-user --user 0 com.fireos.arcus.proxy
pm disable-user --user 0 com.fireos.usagestats.proxy

# Launchers, Input & Remote UI
pm disable-user --user 0 com.amazon.tv.ime
pm disable-user --user 0 com.amazon.tv.launcher
pm disable-user --user 0 com.amazon.firehomestarter
pm disable-user --user 0 com.amazon.aca
pm disable-user --user 0 com.amazon.adep
pm disable-user --user 0 com.amazon.device.bluetoothkeymaplib

# Surgical Component Disables: quicksettings.ui & imp
pm disable com.amazon.tv.quicksettings.ui/.StartQSUIActivity 2>/dev/null
pm disable com.amazon.imp/com.amazon.identity.auth.device.storage.DirtyDataSyncingService 2>/dev/null
pm disable 'com.amazon.imp/com.amazon.identity.auth.device.storage.LambortishClock$ChangeTimestampsBroadcastReceiver' 2>/dev/null
pm disable 'com.amazon.imp/com.amazon.identity.auth.device.storage.DatabaseCleaner$DatabaseCleaningService' 2>/dev/null
pm disable com.amazon.imp/com.amazon.dcp.sso.AccountChangedReceiverOnBoot 2>/dev/null
pm disable com.amazon.identity.auth.device.authorization/com.amazon.identity.auth.device.authorization.appsync.PackageChangedReceiver 2>/dev/null

# Surgical Component Disables: settings.v2 (Sever background wakeups & WorkManager)
pm disable com.amazon.tv.settings.v2/.ApplicationUpdateService 2>/dev/null
pm disable com.amazon.tv.settings.v2/com.amazon.tv.settings.v2.tv.ApplicationUpdateReceiver 2>/dev/null
pm disable com.amazon.tv.settings.v2.provider.SleepTimerProvider 2>/dev/null
pm disable com.amazon.tv.settings.v2/com.amazon.tv.settings.v2.EmitStorageMetricService 2>/dev/null
pm disable com.amazon.tv.settings.v2/com.amazon.storage.dynamicoffload.service.ClearCacheService 2>/dev/null
pm disable com.amazon.tv.settings.v2/com.amazon.storage.dynamicoffload.receiver.ClearCacheReceiver 2>/dev/null
pm disable com.amazon.tv.settings.v2/com.amazon.storage.rro.service.RROService 2>/dev/null
pm disable com.amazon.tv.settings.v2/androidx.work.impl.WorkManagerInitializer 2>/dev/null
pm disable com.amazon.tv.settings.v2/androidx.work.impl.background.systemjob.SystemJobService 2>/dev/null
pm disable com.amazon.tv.settings.v2/androidx.work.impl.background.systemalarm.RescheduleReceiver 2>/dev/null
pm disable com.amazon.tv.settings.v2/androidx.work.impl.background.systemalarm.ConstraintProxyUpdateReceiver 2>/dev/null
pm disable com.amazon.tv.settings.v2/com.amazon.tv.settings.v2.tv.BootCompleteReceiver 2>/dev/null
pm disable com.amazon.tv.settings.v2/com.amazon.tv.settings.v2.tv.WakeUpReceiver 2>/dev/null
pm disable com.amazon.tv.settings.v2/com.amazon.tv.settings.v2.tv.WarmStartReceiver 2>/dev/null
pm disable com.amazon.tv.settings.v2/com.amazon.tv.settings.v2.search.index.SettingsSearchPackageReIndexReceiver 2>/dev/null

# Telemetry, Appstore, Analytics & Offload Fleet
pm disable-user --user 0 com.amazon.tahoe
pm disable-user --user 0 com.amazon.ceviche
pm disable-user --user 0 com.amazon.diode
pm disable-user --user 0 com.amazon.venezia
pm disable-user --user 0 com.amazon.perfcollection
pm disable-user --user 0 com.amazon.hybridadidservice
pm disable-user --user 0 com.amazon.logan
pm disable-user --user 0 com.amazon.device.crashmanager
pm disable-user --user 0 com.amazon.securitysyncclient
pm disable-user --user 0 com.amazon.tv.easyupgrade
pm disable-user --user 0 com.amazon.tv.livetv
pm disable-user --user 0 com.amazon.storage.manager
pm disable-user --user 0 com.amazon.device.lowstoragemanager
pm disable-user --user 0 com.amazon.platform.fdra
pm disable-user --user 0 com.amazon.ods.kindleconnect

# Neo Fleet
pm disable-user --user 0 com.amazon.neo.minerva
pm disable-user --user 0 com.amazon.neo.minerva.logcat
pm disable-user --user 0 com.amazon.connection_manager_neo_service
pm disable-user --user 0 com.amazon.neodelegate
pm disable-user --user 0 com.amazon.neopactservice

# Verified Safe Background Telemetry, Connectivity & Sync Daemons
pm disable-user --user 0 com.amazon.kindleautomatictimezone
pm disable-user --user 0 com.amazon.device.logmanager
pm disable-user --user 0 com.amazon.alta.h2clientservice
pm disable-user --user 0 com.amazon.d3
pm disable-user --user 0 com.amazon.tv.releasenotes
pm disable-user --user 0 com.amazon.tv.alexaalerts
pm disable-user --user 0 com.amazon.wifilocker
pm disable-user --user 0 com.amazon.wirelessmetrics.service
pm disable-user --user 0 com.amazon.ssmsys
pm disable-user --user 0 com.amazon.tv.devicecontrol
pm disable-user --user 0 com.amazon.tv.matter
pm disable-user --user 0 com.amazon.connectivitycontroller
pm disable-user --user 0 com.amazon.connectivitydiag
pm disable-user --user 0 com.amazon.prism.android.service
pm disable-user --user 0 com.amazon.device.blepa

# Outbound Media Offload Daemons (Kills CloudFront sockets)
pm disable-user --user 0 com.amazon.alexa.externalmediaplayer.fireos
pm disable-user --user 0 com.amazon.alexamediaplayer.runtime.ftv

# Peripheral & Connectivity Sliders
pm disable-user --user 0 com.amazon.device.messaging
pm disable-user --user 0 com.amazon.whisperlink.core.android
pm disable-user --user 0 com.amazon.whisperjoin.middleware.v2.np
pm disable-user --user 0 com.amazon.tv.devicecontrolsettings
pm disable-user --user 0 com.amazon.media.recommendations
pm disable-user --user 0 com.amazon.tifobserver
pm disable-user --user 0 com.amazon.uxcontrollerservice
pm disable-user --user 0 com.amazon.avsyncslider

# NOTE: The following packages are deliberately OMITTED to prevent {0=0} Direct Boot hangs:
# - com.amazon.tv.quicksettings.ui (Framework key policy anchor)
# - com.amazon.tv.quicksettings.ui.overlay (AssetManager RRO resource dependency)
# - com.amazon.dummy.settings (AOSP Intent stub)
# - com.amazon.imp (MAP authenticator; required by Binder hooks)
# - com.amazon.tv.settings.v2 (AOSP Settings backend; prevents CentralApkUtils spin-loops)

# Dynamic JobScheduler Reaper (Purges all registered Amazon/Arcus scheduled tasks)
dumpsys jobscheduler 2>/dev/null | awk '
    /JOB #/ {
        target=$2
        gsub(/JOB #|:/, "", target)
    }
    /amazon|arcus/ {
        if (target != "") {
            split(target, arr, "/")
            pkg = (arr[1] == "1000") ? "android" : arr[1]
            jobid = arr[2]
            system("cmd jobscheduler cancel " pkg " " jobid " 2>/dev/null")
        }
    }
'

# Continuous Disk Hygiene & Telemetry Sweep
(
    sleep 30
    rm -rf /data/system/dropbox/*
    rm -rf /data/adm-dropbox/*
    rm -rf /data/appstoreapkdropbox/*
    rm -rf /data/vendor/vcodec/log/*
    rm -rf /data/misc/bluetooth/logs/*
    rm -rf /data/tombstones/*
    rm -rf /data/system_ce/0/usagestats/*
) &

# Default Keyboard Enforcement
ime enable com.EdS.LeanKeyboardF/.ime.LeanbackImeService 2>/dev/null
ime set com.EdS.LeanKeyboardF/.ime.LeanbackImeService 2>/dev/null
settings put secure default_input_method com.EdS.LeanKeyboardF/.ime.LeanbackImeService
settings put secure enabled_input_methods com.EdS.LeanKeyboardF/.ime.LeanbackImeService

# Render Custom Launcher
# Respect user-selected 3rd-party HOME launcher; only assign fallback if unset/Amazon
CUR_HOME=$(cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME 2>/dev/null | tail -n 1 | tr -d "\r")
case "$CUR_HOME" in
    ""|*com.amazon.*|*FallbackHome*)
        for l in app.lumoslabs.chillhub/.LauncherActivity org.cosinus.launchertv/.Launcher; do
            pkg=${l%%/*}
            if pm path "$pkg" >/dev/null 2>&1; then
                cmd package set-home-activity "$l" 2>/dev/null
                am start -n "$l" 2>/dev/null
                break
            fi
        done
        ;;
esac

# --- Developer Logging Configuration ---
setprop log.tag.WifiHAL S
setprop log.tag.WifiVendorHal S

# ==============================================================================
# --- Optional Developer Logcat Noise Suppression ---
# ==============================================================================
# setprop log.tag.NativeMinervaService S
# setprop log.tag.NativeMinervaKPIReporter S
# setprop log.tag.FSO-ResourceManager S
# setprop log.tag.Ceviche S
# ==============================================================================

# --- Lightweight AOSP Rainbow Screensaver (Colors) & Sleep Cutoff (preserves tk-pm overrides) ---
CUR_SS=$(settings get secure screensaver_default_component 2>/dev/null | tr -d '\r')
case "$CUR_SS" in
    ""|null|com.amazon.*)
        settings put secure screensaver_components com.android.dreams.basic/.Colors 2>/dev/null
        settings put secure screensaver_default_component com.android.dreams.basic/.Colors 2>/dev/null
        ;;
esac
CUR_SS_EN=$(settings get secure screensaver_enabled 2>/dev/null | tr -d '\r')
case "$CUR_SS_EN" in
    ""|null) settings put secure screensaver_enabled 1 2>/dev/null ;;
esac
settings put secure screensaver_activate_on_sleep 1 2>/dev/null
settings put secure screensaver_activate_on_dock 1 2>/dev/null
TARAK_TMO=""
[ -s /data/adb/modules/tarak/tk_pm_timeout ] && TARAK_TMO=$(head -n 1 /data/adb/modules/tarak/tk_pm_timeout 2>/dev/null | tr -cd '0-9')
settings put system screen_off_timeout "${TARAK_TMO:-300000}" 2>/dev/null
settings put secure sleep_timeout 1200000 2>/dev/null

# --- Cancel amazon.fireos Arcus Job & Sweep PMS-Protected ParentalControls ---
cmd jobscheduler cancel -u 0 amazon.fireos 10495 2>/dev/null
appops set com.amazon.tv.parentalcontrols RUN_IN_BACKGROUND ignore 2>/dev/null
appops set com.amazon.tv.parentalcontrols RUN_ANY_IN_BACKGROUND ignore 2>/dev/null
am force-stop com.amazon.tv.parentalcontrols 2>/dev/null


# --- Post-boot RAM tmpfs for Lab126 logd/vitals (post-FBE, zero eMMC wear) ---
if ! grep -q " /data/vitals " /proc/mounts 2>/dev/null; then
    stop logd 2>/dev/null
    sleep 1
    rm -rf /data/logd/* /data/vitals/* 2>/dev/null
    mkdir -p /data/logd /data/vitals 2>/dev/null
    grep -q " /data/logd " /proc/mounts 2>/dev/null || mount -t tmpfs -o mode=0770,uid=1036,gid=1007,size=4M,context=u:object_r:runtime_event_log_tags_file:s0 tmpfs /data/logd 2>/dev/null
    mount -t tmpfs -o mode=0700,uid=1036,gid=1036,size=8M,context=u:object_r:runtime_event_log_tags_file:s0 tmpfs /data/vitals 2>/dev/null
    start logd 2>/dev/null
fi

# --- TarakVizziniStub: Settings routing, silent SLEEP root, & /sdcard JSON access ---
pm disable com.amazon.tv.settings.v2/com.amazon.tv.settings.v2.compliance.CTSDummySettingsHandler 2>/dev/null
STUB_UID=$(cmd package list packages -U com.tarak.vizzinistub 2>/dev/null | sed -n "s/.*uid://p" | tr -d "\r")
[ -n "$STUB_UID" ] && /data/adb/magisk/magisk --sqlite "REPLACE INTO policies (uid,policy,until,logging,notification) VALUES ($STUB_UID,2,0,0,0);" 2>/dev/null
appops set --uid com.tarak.vizzinistub MANAGE_EXTERNAL_STORAGE allow 2>/dev/null
[ -f /sdcard/tarak_buttons.json ] || cp /system/etc/tarak_buttons.json /sdcard/tarak_buttons.json 2>/dev/null

# --- Restore persistent tk-fw IP/UID firewall rules ---
/data/adb/modules/tarak/system/bin/tk-fw --restore 2>/dev/null

# --- One-shot external USB auto-mount (zero daemon when unmounted; toggle via 'tk-ex boot off') ---
/data/adb/modules/tarak/system/bin/tk-ex mount --boot 2>/dev/null

# --- Wi-Fi Keep-Awake (default ON to prevent idle ARP/ADB drops; opt-out via 'tk-wi' -> [p]) ---
[ ! -f /data/adb/modules/tarak/tk_wi_powersave ] && /system/bin/iw dev wlan0 set power_save off 2>/dev/null

# --- Device Identity Hygiene & Idle mDNS Suppression (configure via 'tk-wi' -> [i]) ---
TARAK_ID=""
if [ -s /data/adb/modules/tarak/tk_wi_identity ]; then
    _cand=$(head -n 1 /data/adb/modules/tarak/tk_wi_identity 2>/dev/null | tr -d '\r')
    echo "$_cand" | grep -qE '^[A-Za-z0-9][A-Za-z0-9_-]{0,31}$' && TARAK_ID="$_cand"
fi
if [ -n "$TARAK_ID" ]; then
    settings put global device_name "$TARAK_ID" 2>/dev/null
    settings put secure bluetooth_name "$TARAK_ID" 2>/dev/null
    setprop net.hostname "$TARAK_ID" 2>/dev/null
fi
[ ! -f /data/adb/modules/tarak/tk_wi_mdns_on ] && stop mdnsd 2>/dev/null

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
        [ ! -f /data/adb/modules/tarak/tk_wi_mdns_on ] && stop mdnsd 2>/dev/null
    done
    while sleep 3600; do
        rm -f /data/logd/*.txt.zip 2>/dev/null
        [ ! -f /data/adb/modules/tarak/tk_wi_powersave ] && /system/bin/iw dev wlan0 set power_save off 2>/dev/null
    done
) </dev/null >/dev/null 2>&1 &
echo $! > /dev/tarak_sweep.pid
