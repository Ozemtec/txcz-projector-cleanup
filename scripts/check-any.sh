#!/system/bin/sh
# Read-only infection check for ANY cheap Android projector / TV box. Changes nothing.
# Looks for the factory-malware families publicly documented on such devices:
#   GreedyRat (daemon12138), the TXCZ proxy bot (itvbox/txbox), the Hotack SilentSDK /
#   BADBOX 2.0 chain on Allwinner projectors (Magcubic HY300/HY350, H713 models), Vo1d,
#   XCPE (Videostrong), BADBOX/Keenadu inside libandroid_runtime.so, Kimwolf,
#   plus generic red flags. Sources are listed in OTHER_DEVICES.md.
# Only text indicators are used: nothing is downloaded, installed or executed from elsewhere.
# Run:  adb push scripts/check-any.sh /data/local/tmp/
#       adb shell sh /data/local/tmp/check-any.sh
# The output prints no MAC address, serial number or IP of yours, so it is safe to share.
# A clean result does NOT prove a device is clean: it only means none of these known traces were found.

LOG=/data/local/tmp/check-any.log
hit()  { echo "  FOUND: $*"; }
warn() { echo "  warn:  $*"; }
ok()   { echo "  ok:    $*"; }
PK=/data/local/tmp/.check_pkgs; PKD=/data/local/tmp/.check_pkgs_disabled
pm list packages 2>/dev/null > $PK; pm list packages -d 2>/dev/null > $PKD
has_pkg() { grep -qx "package:$1" $PK; }
pkg_state() { if grep -qx "package:$1" $PKD; then echo disabled; else echo ENABLED; fi; }
pkg_hit()  { for p in "$@"; do has_pkg $p && hit  "package $p ($(pkg_state $p))"; done; }
pkg_warn() { for p in "$@"; do has_pkg $p && warn "package $p ($(pkg_state $p))"; done; }
file_hit()  { for f in "$@"; do [ -e "$f" ] && hit "$f"; done; }
file_warn() { for f in "$@"; do [ -e "$f" ] && warn "$f"; done; }
SU=0; su 0 id >/dev/null 2>&1 && SU=1
asroot() { if [ $SU = 1 ]; then su 0 sh -c "$1"; else sh -c "$1"; fi; }

main() {
echo "== device"
for p in ro.product.brand ro.product.model ro.product.device ro.board.platform ro.hardware \
         ro.build.version.release ro.build.type ro.build.fingerprint ro.txcz.model; do
  v=$(getprop $p); [ -n "$v" ] && echo "  $p = $v"
done
echo "  SELinux: $(getenforce 2>/dev/null)   root via su: $([ $SU = 1 ] && echo yes || echo no)"

echo "== generic red flags"
[ "$(getprop ro.build.type)" = user ] || warn "build type is '$(getprop ro.build.type)', not 'user' (debug firmware, typical of no-name devices)"
[ "$(getprop ro.debuggable)" = 1 ] && warn "ro.debuggable=1"
[ "$(getenforce 2>/dev/null)" = Permissive ] && warn "SELinux is Permissive (protection off)"
case "$(getprop ro.build.tags)" in *test-keys*) warn "firmware signed with public test-keys (anyone can sign 'system' apps for it)";; esac
[ "$(settings get global package_verifier_user_consent 2>/dev/null)" = -1 ] && \
  warn "app verification consent forced off (package_verifier_user_consent=-1; XCPE does this to silence Play Protect)"
for s in /system/xbin/su /system/bin/su /system/xbin/daemonsu /system/bin/daemonsu; do
  [ -e $s ] && warn "su binary present: $s"
done
echo "  init services that run as root with the su label (legit firmware rarely has any):"
for f in $(grep -l "seclabel u:r:su:s0" /system/etc/init/*.rc /vendor/etc/init/*.rc /vendor/etc/init/hw/*.rc /odm/etc/init/*.rc 2>/dev/null); do
  grep -E "^service " "$f" | sed "s|^|    $f: |"
done
echo "  non-Google system apps allowed to install other apps silently (INSTALL_PACKAGES):"
dumpsys package packages 2>/dev/null | awk '
  /^  Package \[/ { p=$2; gsub(/[\[\]]/,"",p) }
  /android.permission.INSTALL_PACKAGES: granted=true/ { print p }' | sort -u | \
  grep -vE "^(android|com\.android\..*|com\.google\.android\..*|com\.google\..*)$" | sed 's/^/    /'
echo "  non-AOSP apps running as the system user (UID 1000, can install apps and change settings):"
dumpsys package packages 2>/dev/null | awk '
  /^  Package \[/ { p=$2; sub(/^\[/,"",p); sub(/\]$/,"",p) }
  /sharedUser=.*android\.uid\.system/ { print p }' | sort -u | \
  grep -vE "^(android|com\.android\..*|com\.google\.android\..*)$" | sed 's/^/    /'

echo "== GreedyRat / daemon12138 (XLab, 2026)"
for f in /system/bin/daemon12138 /system/etc/init/vendor.daemon12138.rc; do
  [ -e $f ] && hit "$f"
done
if grep -q " /system/bin/daemon12138 " /proc/mounts; then ok "daemon12138 is neutralised by a bind-mount (this repo's block)"; fi
P=$(pidof daemon12138); [ -n "$P" ] && hit "daemon12138 is RUNNING (pid $P)"
[ -n "$(getprop init.svc.daemon12138)" ] && echo "  init.svc.daemon12138 = $(getprop init.svc.daemon12138)"
for d in /data/adb/prebuilt /data/cells; do
  n=$(asroot "ls -A $d 2>/dev/null | wc -l")
  if asroot "[ -d $d ]"; then
    if [ "${n:-0}" -gt 0 ]; then hit "GreedyRat payload directory $d ($n entries)"
    else warn "GreedyRat directory $d exists but is empty (created, no payload downloaded)"; fi
  fi
done
[ $SU = 1 ] || echo "  (no root: /data/adb/prebuilt and /data/cells could not be checked)"
ps -A 2>/dev/null | grep -E " systemServer[0-9]+$" | while read l; do hit "GreedyRat slot process: $l"; done
for p in org.happy12138 com.setting.service; do has_pkg $p && hit "package $p ($(pkg_state $p))"; done

echo "== TXCZ proxy bot (this repo)"
for p in com.rockchip.itvbox; do has_pkg $p && hit "package $p ($(pkg_state $p))"; done
for p in com.shzhtxcz.txbox com.sszztxr.oott com.sszztxr.app com.oranth.accessibility com.shzhtxcz.txcz.test; do
  has_pkg $p && warn "TXCZ vendor package $p ($(pkg_state $p)) - same firmware family as this repo"
done

echo "== Hotack SilentSDK / BADBOX 2.0 on Allwinner projectors (Magcubic HY300/HY350, Nonete HY260, H713)"
pkg_hit com.hotack.silentsdk com.htc.storeos com.me.cash5 com.so.lmax.ccn com.amg.mnjk.lilo \
        com.falc.tree.alln com.hhh.lijng.jaaa com.yj.pickled.radish com.android.umanalytics.yiyou
pkg_warn com.hotack.writesn com.htc.eventuploadservice com.htc.expandsdk com.htc.htcotaupdate \
         com.htc.htclauncherhighenglishd08 com.android.sysapp
file_hit /system/bin/qw /system/etc/init/qw.rc /system/xbin/hotacksu \
         /system/lib/libxfjall.so /system/lib64/libxfjall.so /vendor/lib/libxfjall.so
file_warn /system/bin/systemmixservice /system/bin/appsdisable /system/bin/gmsopt \
          /system/priv-app/AshdSysApp /system/priv-app/NFXAccessibility
# The HY350 Max write-up reports a fake "Google Play" shipped as Tubesky.apk. On our TXCZ HY400 the
# same folder name held the GENUINE Play Store (signing cert SHA-1 38918a453d07199354f8b19af05ec6562ced5788),
# so the folder name alone is only a reason to check the certificate (see OTHER_DEVICES.md).
pm path com.android.vending 2>/dev/null | grep -qi tubesky && \
  warn "Google Play lives in a 'Tubesky' folder: check its signing certificate (OTHER_DEVICES.md), it may be fake or genuine"
case "$(getprop ro.build.fingerprint)" in
  ADT-3/*|google/adt3/*) [ "$(getprop ro.product.brand)" = google ] || \
    warn "fingerprint claims Google ADT-3 on a '$(getprop ro.product.brand)' device (spoofed certification, a BADBOX 2.0 tell)";;
esac

echo "== Vo1d (Dr.Web 2024, XLab 2025)"
file_hit /system/xbin/vo1d /system/xbin/wd /system/bin/debuggerd_real

echo "== XCPE / Videostrong (Google GTIG, 2026)"
pkg_hit x.cpe com.oemservice com.abc.nexus com.android.system.ntp com.android.sso.auth.handler \
        com.gaganode com.vs.grass com.newtv.cboxtv
pkg_warn com.ota.service
for p in persist.networkstack.uninstall persist.networkstack.skip_system_install persist.networkstack.install_time; do
  [ -n "$(getprop $p)" ] && hit "XCPE property $p is set"
done
[ -n "$(getprop ro.mecool.device)" ] && echo "  ro.mecool.device is set (MECOOL box: XCPE uses it to pick its server; not proof by itself)"
ls /oem/*.apk /oem/app /oem/priv-app 2>/dev/null | head -20 | sed 's/^/  in \/oem (XCPE hides its stub here; check the names): /'
pidof lw_android_agent >/dev/null && hit "XCPE Linkfog agent lw_android_agent is running"

echo "== BADBOX 1/2 and Keenadu inside libandroid_runtime.so (Triada lineage)"
# These live inside a core system library that every app loads. They cannot be disabled,
# only found: a hit here means the firmware itself has to be replaced or the device kept offline.
for lib in /system/lib/libandroid_runtime.so /system/lib64/libandroid_runtime.so; do
  [ -f $lib ] || continue
  for s in xlogd.jar Corejava vndx_10x AKServer AKClient com.action.SystemOptimizeService sloth; do
    grep -q "$s" $lib 2>/dev/null && warn "$lib contains the string '$s' (BADBOX/Keenadu marker; confirm with the sources)"
  done
done
asroot "ls -d /data/system/Corejava /data/system/shared_prefs/open_preference.xml 2>/dev/null" | \
  while read f; do hit "BADBOX payload file $f"; done
file_warn /data/local/tmp/.uuid
ls /data/dalvik-cache/*/*xlogd.jar* /data/dalvik-cache/*/*vndx_10x* 2>/dev/null | while read f; do hit "BADBOX/Keenadu dex $f"; done
pkg_warn com.pri.appcenter

echo "== Kimwolf (XLab, 2025)"
# known: com.n2.systemservice0644 / 063 / 062; match the whole prefix
grep "^package:com\.n2\.systemservice" $PK | sed 's/^package:/  FOUND: Kimwolf package /'
for n in netd_services tv_helper; do pidof $n >/dev/null && warn "process named '$n' (Kimwolf disguise name)"; done
# abstract socket name from the XLab Kimwolf report (pattern kept partial on purpose)
grep -qE "@n.{4}aboxv[0-9]" /proc/net/unix 2>/dev/null && hit "Kimwolf single-instance socket in /proc/net/unix"

echo "== live network"
# remote IPs in /proc/net/tcp are little-endian hex: 38.46.222.130 -> 82DE2E26 etc.
KNOWN="82DE2E26|776B9326|545B1C95"   # GreedyRat MQTT C2 / cloud-phone panel
cat /proc/net/tcp /proc/net/tcp6 2>/dev/null | awk -v k="$KNOWN" '
  $4=="01" { split($3,r,":"); ip=r[1]; port=r[2]
    if (ip ~ /0100007F$/ || ip ~ /^0+$/) next
    ext[$8]++
    if (port=="075B" || port=="075C") mq++
    if (port=="3035") d12341++
    if (port=="0F2D" || port=="0F2E" || port=="0F2F") xc++
    if (ip ~ k) c2++ }
  END { for (u in ext) printf "  uid %s: %d external connections\n", u, ext[u]
        if (mq)     printf "  FOUND: %d connection(s) to MQTT ports 1883/1884 (GreedyRat C2 protocol)\n", mq
        if (d12341) printf "  FOUND: %d connection(s) to port 12341 (proxy dispatcher port seen in TXCZ and SilentSDK)\n", d12341
        if (xc)     printf "  FOUND: %d connection(s) to MQTT ports 3885-3887 (XCPE C2)\n", xc
        if (c2)     printf "  FOUND: %d connection(s) to known GreedyRat C2 IPs\n", c2 }'
echo "  (uid 1000 = system apps; a box doing nothing should have only a few connections)"

echo "== Wi-Fi MAC vendor prefix (only a clue, never proof)"
OUI=$(cut -c1-8 /sys/class/net/wlan0/address 2>/dev/null)
case "$OUI" in
  c4:2a:fe|cc:f3:05|00:1a:79|68:1d:ef) warn "MAC prefix $OUI is one of the four XLab saw most in GreedyRat bots";;
  "") echo "  wlan0 not found";;
  *) echo "  MAC prefix $OUI is not on the GreedyRat list";;
esac
}

main 2>&1 | tee $LOG
rm -f $PK $PKD
HITS=$(grep -c "FOUND:" $LOG)
echo "== verdict"
if [ "$HITS" -gt 0 ]; then
  echo "  $HITS known malware trace(s) found. Do not log into your accounts on this device; see OTHER_DEVICES.md."
  grep -q "ok:    daemon12138 is neutralised" $LOG && \
    echo "  Note: daemon12138 files are still on disk but neutralised by this repo's block; those hits are expected after cleanup."
else
  echo "  No known malware traces found. Warnings above (if any) are worth a look but are not proof of infection."
fi
echo DONE
