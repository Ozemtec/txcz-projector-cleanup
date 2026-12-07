#!/system/bin/sh
# Post-reboot check. Read-only.
# Run: adb shell sh /data/local/tmp/verify.sh

echo "== boot"
uptime
echo "boot_completed=$(getprop sys.boot_completed)  bootanim=$(getprop init.svc.bootanim)  reason=$(getprop sys.boot.reason)"
dumpsys window | grep mCurrentFocus

echo "== daemon12138"
echo "pid: [$(pidof daemon12138)] (empty = good)  service: $(getprop init.svc.daemon12138)"
grep " /system/bin/daemon12138 " /proc/mounts >/dev/null && echo "bind-mount block: active" || echo "bind-mount block: NOT active"

echo "== firewall"
su 0 /system/bin/iptables -S OUTPUT | grep -E "multiport|47.113.90.237|43.135.209.31|8.222.221.160" || echo "no cleanup rules found"

echo "== packages"
echo "itvbox installed: $(pm list packages | grep -c itvbox) (0 = good)"
echo "disabled:"; pm list packages -d

echo "== external TCP connections by UID (UID 1000 should be 0)"
cat /proc/net/tcp /proc/net/tcp6 | awk '$4=="01" && $3 !~ /0100007F/ {print $8}' | sort | uniq -c

echo "== crashes since boot: $(logcat -d -v brief | grep -c 'FATAL EXCEPTION')"
grep MemAvailable /proc/meminfo
echo DONE
