# TXCZ projector cleanup (RK3326, Android TV 12)

Разбор и пошаговая чистка дешёвого Android-проектора, который пришёл **заражённым с завода**:
root-бэкдор `daemon12138` в прошивке и прокси-бот `com.rockchip.itvbox`, который тихо ставит
утилита производителя `txbox`.

`daemon12138` оказался ботнетом **GreedyRat**, который в ноябре 2026 описала лаборатория XLab
(QiAnXin): хеш нашего образца есть в их списке. Ботнет живёт на ТВ-приставках и проекторах, у XLab
больше 100 тысяч активных заражённых устройств в день. Подробности в [IOCS.md](IOCS.md).

Репозиторий написан так, чтобы его можно было **скормить ИИ-агенту** (Claude Code и т. п.)
вместе с доступом к ADB, и агент повторил диагностику и чистку на вашем устройстве. Для агента
есть отдельная инструкция: [AGENT_PLAYBOOK.md](AGENT_PLAYBOOK.md).

**Другой проектор, ТВ-приставка или телевизор?** Начните с [OTHER_DEVICES.md](OTHER_DEVICES.md):
там универсальная проверка `scripts/check-any.sh` (только чтение, для любого Android-устройства)
на семь известных семейств заводских вредоносов (GreedyRat, XCPE, BADBOX, Keenadu, Vo1d, Kimwolf,
Hotack SilentSDK), шкала «лечится / не лечится», ссылки на разборы конкретных моделей, что
известно про Wanbo и как проверить телевизор на webOS.

> ⚠️ **Проверено на одном устройстве.** Другая прошивка может отличаться, и неверная запись в
> `/vendor` способна превратить проектор в кирпич (восстановление через Rockchip MaskROM требует
> кабеля USB-A↔USB-A и родной прошивки, которой у ноунейм-моделей обычно нет). Все шаги ниже
> сначала **проверяют** условия и **ничего не пишут**, пока проверки не пройдены. Делаете на свой риск.

## На каком устройстве проверено

| | |
|---|---|
| Продаётся как | Lumacast HY400 (в «About» модель V16) |
| Плата / продукт | `rk3326_sgo`, Rockchip RK3326 |
| Android | Android TV 12, сборка `eng.20251111.095530`, тип `userdebug` |
| `ro.txcz.model` | `rk3326-V12_PaoTong-daemon12138` |
| ОЗУ / ПЗУ | 1 ГБ / 8 ГБ |
| Wi-Fi/BT чип | Seekwave SKW6316 (драйвер `skw6316`) |

Если у вас `getprop ro.txcz.model` содержит `daemon12138`, а в `/system/bin` есть `daemon12138`,
скорее всего это та же прошивка.

## Симптомы

- Тормозит, свободной памяти мало при 1 ГБ ОЗУ.
- Зависает Bluetooth, проектор сам перезагружается.
- В сети висят десятки соединений со случайными серверами (у нас было 77).

## Что нашли

Полный список индикаторов: [IOCS.md](IOCS.md).

1. **`/system/bin/daemon12138` (GreedyRat).** Go-бинарник ~10 МБ, работает от root (`u:r:su:s0`), запускается
   из `/system/etc/init/vendor.daemon12138.rc` после загрузки (`sys.boot_completed=1`). В строках
   видны функции heartbeat, отправки на сервер, скачивания и установки APK, запуска «виртуального
   телефона» в контейнере, а также headless-браузер (chromedp). Домены: `aibigdatausa.com`,
   `ipfly.supbox.xyz`.
2. **`com.rockchip.itvbox`.** Притворяется пакетом Rockchip, классы `com.google.android.RkService` /
   `RkReceiver`. Работает с системным UID 1000, держит процесс-«охранник» `:alive`, имеет
   `INSTALL_PACKAGES`. Его ставит `com.shzhtxcz.txbox` по списку из
   `/data/data/com.shzhtxcz.txbox/shared_prefs/apk.xml`; если удалить, ставит снова.
   Проверка: когда его остановили, внешних соединений стало 3 вместо 77.
3. **Утилиты производителя с правом тихо ставить приложения** (`INSTALL_PACKAGES` +
   `WRITE_SECURE_SETTINGS`): `txbox`, OTA `com.sszztxr.oott`, магазин `com.sszztxr.app`,
   `com.oranth.accessibility` (сервис спецвозможностей), заводской тест `com.shzhtxcz.txcz.test`.
4. **Лаунчер** ходит на `api.shzhtxcz.com` (сервер того же производителя) и рекламный сервер.
5. **Зависания и перезагрузки** — это падение ядра в драйвере Wi-Fi/BT:
   `kernel BUG at drivers/net/wireless/rockchip_wlan/skw6160_lite/skw_core.c` в `skw_recovery_work`.
   Программно не лечится, но сетевая нагрузка от прокси явно не помогала.

## Что оставить, что срезать

| Что | Что это | Решение |
|---|---|---|
| `/system/bin/daemon12138` | root-бэкдор | **Заблокировать** bind-mount'ом пустышки при загрузке (сам файл не трогаем) |
| `com.rockchip.itvbox` | прокси-бот | **Удалить** (`pm uninstall`) |
| `com.shzhtxcz.txbox` | удалённый установщик и телеметрия | **Отключить только компоненты** (нужен root). ❗ Пакет целиком **не отключать**: лаунчер падает в цикле, проектор висит на загрузке |
| `com.sszztxr.oott` | OTA-обновлялка | Отключить |
| `com.sszztxr.app` | магазин приложений TXCZ | Отключить |
| `com.oranth.accessibility` | сервис спецвозможностей с правом установки | Отключить |
| `com.shzhtxcz.txcz.test` | заводской тест | Отключить |
| `com.rockchip.devicetest` | заводской тест, висит в памяти | Отключить |
| `com.bozee.usbdisplay` (QuickShare, процесс `com.huawei.connection`) | трансляция экрана с телефона, ~220 МБ ОЗУ | По желанию. Без него лаунчер грузится нормально |
| `com.shzhtxcz.txbox.launcher` («desktop») | лаунчер | **Оставить**, иначе чёрный экран. Его серверы закрыть файрволом |
| `/vendor/bin/abc` | сборщик ошибок, по умолчанию выключен | Не трогать |
| HDMI, Media Center, Settings, системные `com.android.*` | система | Не трогать |

Меню трапеции и фокуса продолжает работать после отключения компонентов `txbox`.

## Как получить ADB (меню разработчика вырезано)

1. Поставить **Downloader** (разработчик AFTVnews.com) из Google Play.
2. Через него скачать **Activity Launcher** с F-Droid: `f-droid.org/packages/de.szalkowski.activitylauncher`.
3. В Activity Launcher (в его настройках выключить «Скрыть приватные действия») найти
   **DevelopmentActivity** и открыть его.
4. Включить **«Интернет ADB»**. adbd слушает **порт 3268** (не 5555), без авторизации, root через `su`.
5. `adb connect <ip-проектора>:3268`

Не сканируйте порты проектора и не подключайте `adb connect` к случайным портам: QuickShare
реагирует на это экранами «ByeBye» / «Welcome».

## Быстрый старт (вручную)

```bash
adb connect <ip>:3268
adb push scripts/*.sh scripts/*.rc /data/local/tmp/
adb shell sh /data/local/tmp/check-any.sh        # только чтение: есть ли известные вредоносы
adb shell sh /data/local/tmp/audit.sh            # только чтение: что есть на устройстве
adb shell sh /data/local/tmp/cleanup.sh          # пакеты и компоненты (обратимо)
adb shell sh /data/local/tmp/patch-vendor-rc.sh  # проверки; запись только с --yes
adb reboot
adb shell sh /data/local/tmp/verify.sh
```

Все четыре скрипта прогнаны на исходном устройстве (2026-12-07): `audit.sh` и `verify.sh` только
читают; повторный запуск `cleanup.sh` и `patch-vendor-rc.sh --yes` на уже вычищенном проекторе
ничего не ломает и не пишет лишнего (rc-файл не меняется, если блоки уже есть).

Связь по сетевому ADB на этой прошивке часто рвётся. Длинные шаги запускайте отвязанными:
`adb shell 'nohup sh /data/local/tmp/cleanup.sh > /data/local/tmp/cleanup.log 2>&1 &'`,
потом читайте лог. Подробнее в [AGENT_PLAYBOOK.md](AGENT_PLAYBOOK.md).

## Откат

- Пакеты: `pm enable <пакет>`, компоненты: `su 0 pm enable <пакет>/<компонент>`.
- Файл автозапуска: `patch-vendor-rc.sh` перед записью кладёт копию оригинала в
  `/data/local/tmp/` и создаёт `rollback.sh`. Скачайте копию к себе на компьютер.
- Сброс до заводских **не** снимает блокировку в `/vendor`, но вернёт отключённые приложения,
  и `txbox` снова поставит прокси-бота. После сброса повторите `cleanup.sh`.

## После чистки

- Выключите «Интернет ADB»: сейчас в проектор может зайти любой из той же сети с правами root.
- Раздайте проектору Wi-Fi на 5 ГГц: Wi-Fi и Bluetooth тут на одном чипе.
- Не пускайте проектор в одну сеть с важными устройствами. Лучше гостевая сеть.

## Похожие работы

- [XLab: GreedyRat](https://blog.xlab.qianxin.com/greedyrat-turns-android-tv-boxes-into-a-money-printing-cloud-phone-farm-proxyjacking-empire/):
  исследование ботнета, к которому относится `daemon12138`.
- [BruBread/Hy300-Root](https://github.com/BruBread/Hy300-Root): HY300 на RK3326, отсюда идея
  блокировки через bind-mount в vendor rc.
- [Kavan00/Android-Projector-C2-Malware](https://github.com/Kavan00/Android-Projector-C2-Malware):
  другое семейство (Hotack SilentSDK) на проекторах с Allwinner H713.
- [mmgois/hy300-hi3751v350-debloat](https://github.com/mmgois/hy300-hi3751v350-debloat): тот же класс
  устройств на HiSilicon.
- [CleanYourTV: HY300/HY320 guide](https://cleanyourtv.com/guides/magcubic-hy300-hy320-projector-clean/).

## Лицензия

MIT. Бинарники вредоносного ПО в репозиторий **не** включены.
