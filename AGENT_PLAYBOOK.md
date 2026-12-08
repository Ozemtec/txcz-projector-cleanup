# Agent playbook: cleaning a TXCZ RK3326 projector

Instructions for an AI coding agent (Claude Code or similar) that has a shell with `adb` and a
human next to the projector. Talk to the human in their language. Follow the phases in order and
do not skip the gates: this was worked out on one real device, and the failure modes below all
actually happened.

## Ground rules

- **The human owns the risk.** Before anything that writes to `/vendor`, explain the risk in plain
  words (a bad write can brick the unit; MaskROM recovery needs a USB-A↔USB-A cable and the exact
  stock firmware, usually unavailable) and get an explicit yes.
- **Read before you change.** Run `scripts/audit.sh` first and compare with the expected values
  below. If the device differs (different `ro.board.platform`, no `daemon12138`, verity on
  `/vendor`), stop the write phases and report.
- **Prefer reversible actions:** `pm disable-user`, component disable, bind-mount over a binary.
  Never delete files from `/system` or `/vendor`. Never touch `uboot`, `trust`, `vbmeta`.
- **Do not port-scan the projector** and do not `adb connect` to random ports. Its QuickShare
  service shows "ByeBye" / "Welcome" screens on unexpected connections, which scares people.
  Ask the human for the IP (Settings → Device Preferences → About → Status) instead.
- **Network ADB drops often** (adbd gets restarted, `pm disable` on system-UID packages kills the
  shell). Run every multi-step script detached and poll its log:
  ```bash
  adb push scripts/X.sh /data/local/tmp/
  adb shell 'nohup sh /data/local/tmp/X.sh > /data/local/tmp/X.log 2>&1 &'
  until adb shell cat /data/local/tmp/X.log | grep -q DONE; do adb connect IP:3268; sleep 5; done
  ```
- **Never retry a `reboot` in a loop.** A retry after a successful reboot reboots again.
- On Git Bash for Windows set `MSYS_NO_PATHCONV=1`, otherwise `/data/local/tmp` is rewritten to a
  Windows path.

## First: is this the same device?

Run the generic, read-only `scripts/check-any.sh` on **any** device before anything else (detached,
log in `/data/local/tmp/check-any.log`). Then branch:

- `ro.txcz.model` contains `daemon12138`, the platform is `rk3326` and the reference table below
  matches → continue with Phases 1-4.
- Anything else (Wanbo, Allwinner HY300/HY320, a TV box, another Rockchip) → **do not run
  `cleanup.sh` or `patch-vendor-rc.sh`**: their package lists and the vendor rc patch are specific
  to this firmware. Report the `check-any.sh` findings, then follow
  [OTHER_DEVICES.md](OTHER_DEVICES.md): reversible `pm disable-user` of the packages it names, and
  nothing that writes partitions unless you have re-derived every check in Phase 3 for that device
  and the human said yes.
- If the TV runs real webOS (no ADB at all), see the webOS section of OTHER_DEVICES.md.

On devices where the Build-number tap works, ADB is the normal Developer options → USB/Network
debugging, usually port 5555, or Android 11+ "Wireless debugging" with a pairing code and a port
shown on screen (`adb pair IP:PORT`, then `adb connect IP:PORT`). Still never port-scan.

## Expected device (reference)

| Check | Reference value |
|---|---|
| `getprop ro.product.device` | `rk3326_sgo` |
| `getprop ro.board.platform` | `rk3326` |
| `getprop ro.build.type` | `userdebug` |
| `getprop ro.txcz.model` | contains `daemon12138` |
| `/system/xbin/su` | present, usable from `shell` |
| `su 0 dmctl table vendor` | only `linear` targets (no `verity`) |
| ext4 features of the vendor dm device | no `shared_blocks` |
| `/vendor/etc/init/hw/init.rk3326.rc` | exists, imported via `init.${ro.board.platform}.rc` from `init.rk30board.rc` |
| `grep enter_default_mount_ns /system/etc/init/hw/init.rc` | inside `on post-fs-data`, so `on boot` runs in the default mount namespace |

## Phase 0: get ADB

The Build-number tap is removed from this firmware. Guide the human:

1. Google Play → **Downloader** by AFTVnews.com (check the developer name; there are clones).
2. In Downloader open `f-droid.org/packages/de.szalkowski.activitylauncher` → install the APK.
3. Activity Launcher → its settings → turn **off** "Hide private activities".
4. Search `develop` → open **DevelopmentActivity** → enable **"Интернет ADB"** (Internet ADB).
5. `adb connect IP:3268`. No auth prompt appears.

## Phase 1: audit (read-only)

Run `scripts/audit.sh`. Report to the human: memory, which suspicious packages exist, number of
external TCP connections by UID, whether `daemon12138` runs, and the last boot reasons
(`kernel_panic,bug` entries mean the Wi-Fi driver crash, see README).

## Phase 2: package cleanup (reversible, no partition writes)

Run `scripts/cleanup.sh`. It:

1. stops `daemon12138` for this boot (root);
2. disables the server/installer **components** of `com.shzhtxcz.txbox` as root
   (shell alone gets `SecurityException`);
3. uninstalls `com.rockchip.itvbox`;
4. `pm disable-user` on `oott`, `sszztxr.app`, `oranth.accessibility`, `txcz.test`, `devicetest`
   (and QuickShare only if `DISABLE_QUICKSHARE=1`).

**Lessons that cost us a stuck boot:**

- `pm disable-user com.shzhtxcz.txbox` (whole package) looks fine until the next reboot. Then the
  launcher crash-loops (`Receiver not registered ... MainActivity$screenReceiver`) and the boot
  animation never ends. Fix: `pm enable com.shzhtxcz.txbox` over ADB (ADB still comes up). That is
  why only components are disabled.
- If you uninstall `itvbox` **before** neutering `txbox`, `txbox` reinstalls it within minutes.
- Right after a `pm disable-user` the state is written to disk with a delay. If the system restarts
  in that window the change is lost. Wait ~15 s and re-check `pm list packages -d`.

After the script: ask the human to check that the home screen and the keystone/focus menu still
work.

## Phase 3: permanent block of daemon12138 (writes /vendor, needs a yes)

Run `scripts/patch-vendor-rc.sh` **without** arguments first. It only checks:

- vendor dm table is linear (no verity) and ext4 has no `shared_blocks`;
- the target rc exists and is imported;
- a **live test**: bind-mounts `toybox` over `/system/bin/daemon12138`, runs `start daemon12138`,
  expects `exited with status 127` and no PID. Nothing is persisted yet.

If all checks pass, explain the risk and ask. With `--yes` it copies the original rc to
`/data/local/tmp/`, appends `scripts/block-daemon12138.rc` (bind-mount on `boot`, stop on
restart, iptables REJECT for ports 9000,12341,12342,22221,58000), remounts `/vendor` read-only,
verifies, and writes `/data/local/tmp/rollback.sh`. Pull the backup to the computer.

Optional, with `--vendor-servers`: also append `scripts/block-vendor-servers.rc` (rejects the
launcher's vendor API and ads IPs). These IPs were resolved on 2026-12-07 and can change.

Then `adb reboot` once, wait for `sys.boot_completed=1`, and run `scripts/verify.sh`. Expect:
launcher focused, `daemon12138` not running, its path in `/proc/mounts`, firewall rules present,
no external connections from UID 1000.

If the boot animation hangs: ADB usually still comes up. Check `logcat` for the crashing package,
re-enable it, or run `/data/local/tmp/rollback.sh`.

## Phase 4: hand-off

- Tell the human to switch **"Интернет ADB" off** (same DevelopmentActivity). Right now anyone on
  the network has root.
- Suggest a 5 GHz network (Wi-Fi and BT share the SKW6316 chip) and a guest network.
- Factory reset does not undo the `/vendor` block but does re-enable the packages; rerun Phase 2
  after a reset.
- Remove your temporary files from `/data/local/tmp/` but keep the rc backup and `rollback.sh`.
