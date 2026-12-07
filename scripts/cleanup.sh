#!/system/bin/sh
# Package-level cleanup. Reversible: pm enable <pkg> / su 0 pm enable <pkg>/<component>.
# Does NOT write to /system or /vendor.
#
# Run detached (network ADB drops during this):
#   adb shell 'nohup sh /data/local/tmp/cleanup.sh > /data/local/tmp/cleanup.log 2>&1 &'
# Optional: DISABLE_QUICKSHARE=1 also disables QuickShare (screen mirroring, ~220 MB RAM).

TXBOX=com.shzhtxcz.txbox
# Server/installer parts of txbox. The txbox PACKAGE must stay enabled:
# disabling it whole makes the launcher crash-loop at boot (stuck boot animation).
TXBOX_COMPONENTS=".service.RegisterService .service.ChannelsService .service.LogService .receiver.InstallResultReceiver .receiver.UnInstallResultReceiver .receiver.NewOnLineOrOffLineReceiver .receiver.TxBroadcastReceiver .receiver.UsbBroadcastReceiver"
DISABLE="com.sszztxr.oott com.sszztxr.app com.oranth.accessibility com.shzhtxcz.txcz.test com.rockchip.devicetest com.hotack.silentsdk com.hotack.writesn"
[ "$DISABLE_QUICKSHARE" = "1" ] && DISABLE="$DISABLE com.bozee.usbdisplay"

has_pkg() { pm list packages | grep -qx "package:$1"; }

su 0 id >/dev/null 2>&1 || { echo "ABORT: su is not available"; echo DONE; exit 1; }

echo "== 1. stop daemon12138 for this boot"
su 0 sh -c 'stop daemon12138; setprop persist.daemon12138_switch 0'
echo "pid now: [$(pidof daemon12138)]"

echo "== 2. disable txbox installer/server components (root)"
if has_pkg $TXBOX; then
  pm enable $TXBOX >/dev/null 2>&1   # make sure the package itself stays enabled
  for c in $TXBOX_COMPONENTS; do
    su 0 pm disable "$TXBOX/$c" 2>&1 | tail -1
    sleep 1
  done
fi

echo "== 3. uninstall the proxy bot"
if has_pkg com.rockchip.itvbox; then
  am force-stop com.rockchip.itvbox
  pm uninstall com.rockchip.itvbox
else
  echo "com.rockchip.itvbox not installed"
fi

echo "== 4. disable vendor installers and junk"
for p in $DISABLE; do
  if has_pkg $p; then
    pm disable-user --user 0 $p
    sleep 3
  fi
done

echo "== waiting for package state to be written to disk"
sleep 15
echo "disabled packages:"; pm list packages -d
echo "itvbox: $(pm list packages | grep -c itvbox) (0 = gone)"
echo DONE
