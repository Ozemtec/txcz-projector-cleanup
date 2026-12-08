# Indicators of compromise

Observed on one TXCZ RK3326 projector (Android TV 12, build `eng.20251111.095530`), 2026-12-07.

## Attribution: GreedyRat

`daemon12138` is **GreedyRat**, the botnet described by QiAnXin XLab on 2026-11-30
([report](https://blog.xlab.qianxin.com/greedyrat-turns-android-tv-boxes-into-a-money-printing-cloud-phone-farm-proxyjacking-empire/)).
The MD5 of our sample, `6bbc6e975670a6505fa0eeac25ecc592`, is one of the non-obfuscated GreedyRat
hashes in XLab's IOC list. XLab names an "HY320 projector running TXCZ firmware" among the
infected devices, next to T95MAX, T95N, MXQ PRO, A95X F3 and HK1 RBOX TV boxes.

What XLab reports it does: resells the owner's bandwidth through 6-8 proxyware SDKs per device,
runs "cloud phones" (QEMU / Redroid containers with forged IMEI, Android ID, MAC, GPS), ad-click
fraud, DDoS on command, remote shell, APK install/remove, and can start `adbd`. C2 is MQTT with 24
commands. XLab and partners took over `aibigdatausa.com` on 2026-11-09, but the malware stays on
devices and the operators can push a new C2 through the update channel. More than 100,000 daily
active bots; top countries by DNS share are Brazil, South Africa, Colombia; Uzbekistan is 9th.

GreedyRat indicators from the XLab report that we did not see ourselves (useful on other devices;
`scripts/check-any.sh` looks for the on-device ones):

| Type | Indicator |
|---|---|
| Directories | `/data/adb/prebuilt/` (`binary`, `main`, `nc/systemServerN`), `/data/cells/cellXXX` |
| Processes | `systemServer1` … `systemServer12` |
| Packages | `org.happy12138`, `com.setting.service` |
| MQTT C2 | `38.46.222.130:1884`, `38.147.107.119:1883`, `iot.pansy.pw:1883`, `emqx.supbox.net:1883` |
| Panel | `149.28.91.84:80` (cloud-phone admin) |
| Domains | `aibigdatausa.com` (`s.`, `oss.`, `ota.`, `sh.`), `pansy.pw` (`iot.`, `oss.`, `dhcp.`, `location.`, `emq.`), `supbox.net`, `nas-lh.com`, `daem12138.com`, `paimon.alldata.cc`, `dfa.tg56789.com` |
| Wi-Fi MAC prefixes | `c4:2a:fe`, `cc:f3:05`, `00:1a:79`, `68:1d:ef` (83% of bots seen by XLab; a clue, not proof) |

Related, separate family on Allwinner projectors (Hotack SilentSDK, `com.hotack.silentsdk`):
[Kavan00/Android-Projector-C2-Malware](https://github.com/Kavan00/Android-Projector-C2-Malware).
Its proxy dispatchers listen on TCP port **12341**, the same port our `itvbox` was talking to, and
its list includes `euads-o.api.leiniao.com`, the ad server our launcher used.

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
| MD5 | `6bbc6e975670a6505fa0eeac25ecc592` (listed by XLab as GreedyRat) |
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

More GreedyRat domains and IPs from XLab, not seen by us on this device: see
[Attribution: GreedyRat](#attribution-greedyrat) above.

## Kernel panic (not malware)

```
kernel BUG at drivers/net/wireless/rockchip_wlan/skw6160_lite/skw_core.c:1957!
Workqueue: events skw_recovery_work [skw6316]
pc : skw_sync_chip_info+0x608/0x7e8 [skw6316]
```
Boot reason history shows `kernel_panic,bug`. Bluetooth HAL also aborts with
`Shutdown: No Vendor interface!` because Wi-Fi and BT share the chip.
