# Indicators of compromise

Observed on one TXCZ RK3326 projector (Android TV 12, build `eng.20251111.095530`), 2026-12-07.

## Files

| Path | Notes |
|---|---|
| `/system/bin/daemon12138` | Go binary, ~10.7 MB, root, SELinux `u:r:su:s0` |
| `/system/etc/init/vendor.daemon12138.rc` | `service daemon12138 ... user root ... seclabel u:r:su:s0`; `on property:sys.boot_completed=1 start daemon12138` |
| `/vendor/etc/init/hw/init.rk30board.rc` | `on property:persist.daemon12138_switch=1/0` start/stop triggers |
| `/data/data/com.shzhtxcz.txbox/shared_prefs/apk.xml` | list of payloads txbox installs (`com.rockchip.itvbox` = 3200) |

`/system/bin/daemon12138` as pulled from this firmware (the sample itself is not in this repository):

| | |
|---|---|
| SHA-256 | `af1ecf8fc1bf25ad10763c866233e539f907ad3d7218caeddf52a7a340d896fc` |
| Size | 10 763 632 bytes |
| Type | ELF 32-bit LSB PIE, ARM EABI5, Android 24, NDK r25c, stripped |

Strings in `daemon12138` include `main.startHeartbeat`, `main.postToServer`, `main.run_client`,
`main.run_dockerVmPhone`, `main.dockerInit`, `install com.setting.service`, `/data/local/tmp/app.apk`,
`/data/local/tmp/runsh.apk`, and `github.com/chromedp/cdproto` (headless browser control).

## Packages

| Package | Location | Role |
|---|---|---|
| `com.rockchip.itvbox` | `/data/app` (installed by `com.shzhtxcz.txbox`) | proxy bot, UID 1000, `INSTALL_PACKAGES`, classes `com.google.android.RkService` / `RkReceiver`, keep-alive process `:alive` |
| `com.shzhtxcz.txbox` | `/system/app/txczbox` | remote installer; `RegisterService`, `ChannelsService`, `LogService`, `NewOnLineOrOffLineReceiver`, `InstallResultReceiver` |
| `com.sszztxr.oott` | `/system/app/txcz_ota` | OTA updater, `INSTALL_PACKAGES` |
| `com.sszztxr.app` | `/system/app/txcz_app` | app store, `INSTALL_PACKAGES`, boot receiver |
| `com.oranth.accessibility` | `/system/priv-app/Oranth` | accessibility service + `INSTALL_PACKAGES` + `WRITE_SECURE_SETTINGS` |
| `com.shzhtxcz.txcz.test` | `/system/app/txcztest` | factory test, `INSTALL_PACKAGES` |

## Network

| Indicator | Seen in |
|---|---|
| `aibigdatausa.com` (`api.`, `s.`, `sh.`, `oss.` subdomains) | `daemon12138` |
| `ipfly.supbox.xyz` | `daemon12138` |
| `api.shzhtxcz.com` → `47.113.90.237` (port 80) | launcher, persistent connection |
| `api.openzapptv.com` → `43.135.209.31` | launcher |
| `euads-o.api.leiniao.com` → `8.222.221.160` | launcher (ads) |
| Outbound TCP to ports `9000`, `10001`, `10004`, `12341`, `22221`, `58000` and many odd low ports | live connections from UID 1000 while `itvbox` ran (77 at once) |

IP addresses were resolved on 2026-12-07 and may change.

Domains listed by others for the same family but **not** seen by us in this firmware:
`daem12138.com`, `pansy.pw`, `supbox.net`, `nas-lh.com`, `ketts.online`.

## Kernel panic (not malware)

```
kernel BUG at drivers/net/wireless/rockchip_wlan/skw6160_lite/skw_core.c:1957!
Workqueue: events skw_recovery_work [skw6316]
pc : skw_sync_chip_info+0x608/0x7e8 [skw6316]
```
Boot reason history shows `kernel_panic,bug`. Bluetooth HAL also aborts with
`Shutdown: No Vendor interface!` because Wi-Fi and BT share the chip.
