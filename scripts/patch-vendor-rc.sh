#!/system/bin/sh
# Permanently block daemon12138 by appending an init block to the vendor rc file.
#
#   sh patch-vendor-rc.sh                  -> checks + live test only, writes nothing
#   sh patch-vendor-rc.sh --yes            -> also writes block-daemon12138.rc
#   sh patch-vendor-rc.sh --yes --vendor-servers
#                                          -> also writes block-vendor-servers.rc
#
# Needs block-daemon12138.rc (and block-vendor-servers.rc) pushed to /data/local/tmp.
# Before writing it saves a copy of the original and creates /data/local/tmp/rollback.sh.
# Run detached: adb shell 'nohup sh /data/local/tmp/patch-vendor-rc.sh --yes > /data/local/tmp/patch.log 2>&1 &'

DIR=/data/local/tmp
YES=0; SERVERS=0
for a in "$@"; do
  case "$a" in
    --yes) YES=1 ;;
    --vendor-servers) SERVERS=1 ;;
  esac
done

fail() { echo "ABORT: $*"; echo DONE; exit 1; }
ok() { echo "  ok: $*"; }

echo "== preconditions"
su 0 id >/dev/null 2>&1 || fail "su is not available"
[ -f /system/bin/daemon12138 ] || fail "/system/bin/daemon12138 not found (different firmware?)"
[ -x /system/bin/toybox ] || fail "/system/bin/toybox not found"
[ -f $DIR/block-daemon12138.rc ] || fail "push scripts/block-daemon12138.rc to $DIR first"
if [ $SERVERS = 1 ] && [ ! -f $DIR/block-vendor-servers.rc ]; then
  fail "push scripts/block-vendor-servers.rc to $DIR first"
fi

PLAT=$(getprop ro.board.platform)
RC=/vendor/etc/init/hw/init.$PLAT.rc
[ -f "$RC" ] || fail "$RC not found"
grep -q 'init.${ro.board.platform}.rc' /vendor/etc/init/hw/*.rc || fail "nothing imports init.\${ro.board.platform}.rc"
ok "target $RC exists and is imported"

T=$(su 0 dmctl table vendor 2>&1)
echo "$T" | grep -q linear || fail "cannot read the vendor dm table: $T"
echo "$T" | grep -qi verity && fail "/vendor is verity-protected; writing would break boot"
ok "vendor dm table is linear (no verity)"

DEV=$(mount | awk '$3=="/vendor"{print $1}')
FEAT=$(su 0 sh -c "tune2fs -l $DEV 2>/dev/null | grep -i features")
[ -n "$FEAT" ] || fail "cannot read ext4 features of $DEV"
echo "$FEAT" | grep -q shared_blocks && fail "vendor ext4 uses shared_blocks; it cannot be remounted rw"
ok "vendor ext4 has no shared_blocks"

grep -q enter_default_mount_ns /system/etc/init/hw/init.rc || fail "init.rc has no enter_default_mount_ns; mount namespace layout differs"
ok "'on boot' runs in the default mount namespace"

echo "== live test (not persisted, lasts until reboot)"
su 0 sh -c 'grep -q " /system/bin/daemon12138 " /proc/mounts || mount -o bind /system/bin/toybox /system/bin/daemon12138'
grep -q " /system/bin/daemon12138 " /proc/mounts || fail "live bind-mount failed"
su 0 sh -c 'stop daemon12138; start daemon12138'
sleep 4
P=$(pidof daemon12138)
[ -z "$P" ] || fail "daemon12138 still running (pid $P) despite the bind-mount"
if logcat -d -v brief | grep daemon12138 | grep -q "status 127"; then
  ok "blocked daemon exits with status 127"
else
  echo "  warn: 'status 127' not seen in logcat, but no daemon process is running"
fi
su 0 stop daemon12138

ALREADY=0; grep -q "block daemon12138" "$RC" && ALREADY=1
APPEND=""
[ $ALREADY = 1 ] && echo "  daemon block already present in $RC" || APPEND="$DIR/block-daemon12138.rc"
if [ $SERVERS = 1 ] && ! grep -q "block TXCZ vendor servers" "$RC"; then
  APPEND="$APPEND $DIR/block-vendor-servers.rc"
fi

[ -n "$APPEND" ] || { echo "== all checks passed; everything requested is already in $RC, nothing to add"; echo DONE; exit 0; }
if [ $YES != 1 ]; then
  echo "== all checks passed. Nothing written. Re-run with --yes to append:$APPEND"
  echo DONE; exit 0
fi

echo "== backup"
BK=$DIR/$(basename $RC).orig-$(date +%Y%m%d-%H%M%S)
cp "$RC" "$BK" && cmp -s "$RC" "$BK" || fail "could not back up $RC"
cat > $DIR/rollback.sh <<EOF
su 0 sh -c 'mount -o rw,remount /vendor && cp $BK $RC && sync && mount -o ro,remount /vendor && echo restored $RC'
EOF
ok "backup $BK, rollback script $DIR/rollback.sh (pull the backup to your computer)"

echo "== write"
su 0 sh -c "mount -o rw,remount /vendor" || fail "remount rw failed (nothing was written)"
su 0 sh -c "cat $APPEND >> $RC && sync"
su 0 sh -c "mount -o ro,remount /vendor" || echo "  warn: remount ro failed; /vendor is read-only again after reboot"

cat "$BK" $APPEND > $DIR/.expected.rc
if cmp -s "$RC" $DIR/.expected.rc; then
  ok "written and verified"
else
  echo "!! file does not match the expected content, restoring the original"
  sh $DIR/rollback.sh
  rm -f $DIR/.expected.rc
  fail "write mismatch; original restored"
fi
rm -f $DIR/.expected.rc
echo "== done. Reboot once (adb reboot, do not retry it in a loop) and run verify.sh"
echo DONE
