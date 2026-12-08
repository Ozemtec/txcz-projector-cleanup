#!/system/bin/sh
# Read-only infection check for ANY cheap Android projector / TV box. Changes nothing.
# Looks for the factory-malware families publicly documented on such devices:
#   GreedyRat (daemon12138), the TXCZ proxy bot (itvbox/txbox), the Hotack SilentSDK
#   chain (HY260/HY300-class Allwinner projectors), Vo1d, plus generic red flags.
# Run:  adb push scripts/check-any.sh /data/local/tmp/
#       adb shell sh /data/local/tmp/check-any.sh
# The output prints no MAC address, serial number or IP of yours, so it is safe to share.
# A clean result does NOT prove a device is clean: it only means none of these known traces were found.

LOG=/data/local/tmp/check-any.log
hit()  { echo "  FOUND: $*"; }
warn() { echo "  warn:  $*"; }
ok()   { echo "  ok:    $*"; }
has_pkg() { pm list packages 2>/dev/null | grep -qx "package:$1"; }
pkg_state() { if pm list packages -d 2>/dev/null | grep -qx "package:$1"; then echo disabled; else echo ENABLED; fi; }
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

echo "== GreedyRat / daemon12138 (XLab, 2026)"
for f in /system/bin/daemon12138 /system/etc/init/vendor.daemon12138.rc; do
  [ -e $f ] && hit "$f"
done
if grep -q " /system/bin/daemon12138 " /proc/mounts; then ok "daemon12138 is neutralised by a bind-mount (this repo's block)"; fi
P=$(pidof daemon12138); [ -n "$P" ] && hit "daemon12138 is RUNNING (pid $P)"
[ -n "$(getprop init.svc.daemon12138)" ] && echo "  init.svc.daemon12138 = $(getprop init.svc.daemon12138)"
asroot "ls -d /data/adb/prebuilt /data/cells 2>/dev/null" | while read d; do hit "GreedyRat payload directory $d"; done
[ $SU = 1 ] || echo "  (no root: /data/adb/prebuilt and /data/cells could not be checked)"
ps -A 2>/dev/null | grep -E " systemServer[0-9]+$" | while read l; do hit "GreedyRat slot process: $l"; done
for p in org.happy12138 com.setting.service; do has_pkg $p && hit "package $p ($(pkg_state $p))"; done

echo "== TXCZ proxy bot (this repo)"
for p in com.rockchip.itvbox; do has_pkg $p && hit "package $p ($(pkg_state $p))"; done
for p in com.shzhtxcz.txbox com.sszztxr.oott com.sszztxr.app com.oranth.accessibility com.shzhtxcz.txcz.test; do
  has_pkg $p && warn "TXCZ vendor package $p ($(pkg_state $p)) - same firmware family as this repo"
done

echo "== Hotack SilentSDK chain (Allwinner HY260/HY300-class projectors)"
for p in com.hotack.silentsdk com.htc.storeos com.me.cash5 com.so.lmax.ccn com.amg.mnjk.lilo \
         com.falc.tree.alln com.hhh.lijng.jaaa com.yj.pickled.radish; do
  has_pkg $p && hit "package $p ($(pkg_state $p))"
done
for p in com.hotack.writesn com.htc.eventuploadservice com.htc.expandsdk com.htc.htcotaupdate; do
  has_pkg $p && warn "related vendor package $p ($(pkg_state $p))"
done
for f in /system/bin/qw /system/etc/init/qw.rc; do [ -e $f ] && hit "$f"; done
ls /system/lib/libxfjall.so /system/lib64/libxfjall.so /vendor/lib/libxfjall.so 2>/dev/null | while read f; do hit "$f"; done
case "$(getprop ro.build.fingerprint)" in
  ADT-3/*) case "$(getprop ro.board.platform)$(getprop ro.hardware)" in
             *sun50i*|*h713*|*allwinner*) warn "fingerprint claims Google ADT-3 on Allwinner hardware (spoofed certification)";;
           esac;;
esac

echo "== Vo1d (Dr.Web, 2024)"
for f in /system/xbin/vo1d /system/xbin/wd /system/bin/debuggerd_real; do [ -e $f ] && hit "$f"; done

echo "== live network"
# remote IPs in /proc/net/tcp are little-endian hex: 38.46.222.130 -> 82DE2E26 etc.
KNOWN="82DE2E26|776B9326|545B1C95"   # GreedyRat MQTT C2 / cloud-phone panel
cat /proc/net/tcp /proc/net/tcp6 2>/dev/null | awk -v k="$KNOWN" '
  $4=="01" { split($3,r,":"); ip=r[1]; port=r[2]
    if (ip ~ /0100007F$/ || ip ~ /^0+$/) next
    ext[$8]++
    if (port=="075B" || port=="075C") mq++
    if (port=="3035") d12341++
    if (ip ~ k) c2++ }
  END { for (u in ext) printf "  uid %s: %d external connections\n", u, ext[u]
        if (mq)     printf "  FOUND: %d connection(s) to MQTT ports 1883/1884 (GreedyRat C2 protocol)\n", mq
        if (d12341) printf "  FOUND: %d connection(s) to port 12341 (proxy dispatcher port seen in TXCZ and SilentSDK)\n", d12341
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
HITS=$(grep -c "FOUND:" $LOG)
echo "== verdict"
if [ "$HITS" -gt 0 ]; then
  echo "  $HITS known malware trace(s) found. Do not log into your accounts on this device; see OTHER_DEVICES.md."
else
  echo "  No known malware traces found. Warnings above (if any) are worth a look but are not proof of infection."
fi
echo DONE
