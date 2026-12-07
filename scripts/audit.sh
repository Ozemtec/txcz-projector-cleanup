#!/system/bin/sh
# Read-only audit of a TXCZ RK3326 projector. Changes nothing.
# Run: adb shell sh /data/local/tmp/audit.sh

SUSPECTS="com.rockchip.itvbox com.shzhtxcz.txbox com.sszztxr.oott com.sszztxr.app com.oranth.accessibility com.shzhtxcz.txcz.test com.rockchip.devicetest com.bozee.usbdisplay com.hotack.silentsdk com.hotack.writesn"

echo "== device"
for p in ro.product.device ro.board.platform ro.build.type ro.build.fingerprint ro.txcz.model; do
  echo "$p = $(getprop $p)"
done
uptime
grep -E "MemTotal|MemAvailable" /proc/meminfo

echo "== root"
if su 0 id >/dev/null 2>&1; then echo "su: works"; else echo "su: NOT available"; fi

echo "== daemon12138"
ls -l /system/bin/daemon12138 2>&1
echo "service state: $(getprop init.svc.daemon12138)  pid: [$(pidof daemon12138)]  switch: $(getprop persist.daemon12138_switch)"
grep daemon12138 /proc/mounts && echo "(bind-mount block active: the size above is toybox's, not the daemon's)"

echo "== suspicious packages (installed / enabled state)"
for p in $SUSPECTS; do
  if pm list packages | grep -qx "package:$p"; then
    if pm list packages -d | grep -qx "package:$p"; then s=disabled; else s=ENABLED; fi
    echo "$p: installed, $s"
  fi
done
echo "txbox disabled components:"
dumpsys package com.shzhtxcz.txbox 2>/dev/null > /data/local/tmp/.audit_pkg.txt
grep -A20 "disabledComponents" /data/local/tmp/.audit_pkg.txt | grep -E "^ +com\.shzhtxcz\.txbox\.[A-Za-z.]+$" | sed 's/^ */  /'
rm -f /data/local/tmp/.audit_pkg.txt

echo "== external TCP connections by UID (1000 = system, 10019-ish = Google)"
cat /proc/net/tcp /proc/net/tcp6 | awk '$4=="01" && $3 !~ /0100007F/ {print $8}' | sort | uniq -c

echo "== accessibility services enabled"
settings get secure enabled_accessibility_services

echo "== partitions (for the vendor patch)"
su 0 dmctl table vendor 2>&1 | tail -n +2
dev=$(mount | awk '$3=="/vendor"{print $1}')
echo "vendor device: $dev"
su 0 sh -c "tune2fs -l $dev 2>/dev/null | grep -i features"
plat=$(getprop ro.board.platform)
ls -l /vendor/etc/init/hw/init.$plat.rc 2>&1
grep -n "init.\${ro.board.platform}.rc" /vendor/etc/init/hw/*.rc 2>/dev/null

echo "== last boot reasons (kernel_panic,bug = Wi-Fi driver crash)"
getprop persist.sys.boot.reason.history | head -5

echo DONE
