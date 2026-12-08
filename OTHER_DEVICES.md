# Другие проекторы, ТВ-приставки и телевизоры

Основная инструкция репозитория написана под одну прошивку (TXCZ на RK3326). Здесь то, что
применимо к другим устройствам: универсальная проверка, известные семейства заводских вредоносов
и что делать с телевизором на webOS.

Сведения собраны 2026-12-08 из открытых источников на английском, китайском, русском и
португальском (ссылки внизу). Мы сами проверяли только свой проектор, остальное пересказ чужих
исследований.

## Шаг 1. Включить ADB

1. **Обычный способ.** Настройки → Об устройстве → 7 раз нажать «Номер сборки». В появившемся
   меню разработчика включить «Отладку по USB» или «Отладку по сети». Порт обычно **5555**:
   `adb connect <ip>:5555`.
2. **Android 11 и новее: «Отладка по Wi-Fi».** Порт там случайный, и он показан на экране вместе
   с кодом сопряжения: `adb pair <ip>:<порт-сопряжения>`, потом `adb connect <ip>:<порт>`.
3. **Меню разработчика вырезано**, как у нас. Ставим Downloader из Google Play, через него
   Activity Launcher с F-Droid, открываем **DevelopmentActivity** и ищем там переключатель
   («Интернет ADB», «Network ADB», «ADB over network»). У нашего TXCZ порт был **3268**.

**«Не могу найти открытый порт».** Не перебирайте порты: на некоторых проекторах сервис трансляции
реагирует на это странными экранами. Порт всегда написан либо в меню разработчика, либо рядом с
переключателем. Если ни одного из этих пунктов нет, ADB по сети на этой прошивке, скорее всего,
выключен совсем, и без разборки проверить её нельзя. Остаётся проверка через роутер (шаг 3).

## Шаг 2. Универсальная проверка

```bash
adb push scripts/check-any.sh /data/local/tmp/
adb shell sh /data/local/tmp/check-any.sh
```

Скрипт **только читает** и подходит для любого Android-устройства. Он ищет следы известных
семейств (таблица ниже) и общие тревожные признаки: отладочную прошивку, выключенный SELinux,
`su` в системе, системные службы, запускаемые от root, сторонние системные приложения с правом
тихо ставить другие приложения, соединения с известными серверами управления. В выводе нет
MAC-адреса, серийного номера и IP, его можно выкладывать в обсуждения.

- `FOUND:` — найден след известного вредоноса.
- `warn:` — повод присмотреться, но не доказательство.
- Отсутствие находок не гарантирует, что устройство чистое: скрипт знает только описанные семейства.

Проверено на живом устройстве 2026-12-08: наш HY400 после чистки. Скрипт нашёл заблокированный
`daemon12138` (файлы на месте, но обезврежены), пустую папку GreedyRat `/data/adb/prebuilt`
(создана, но нагрузка не скачалась), список заводских приложений с системными правами и ни одного
внешнего соединения от системных приложений.

**Google Play в папке `Tubesky`.** У HY350 Max под этим именем лежал поддельный магазин, а у нашего
HY400 — настоящий. Проверить свой можно по сертификату подписи: вытащите APK
(`adb pull` пути из `adb shell pm path com.android.vending`) и посмотрите отпечаток сертификата
(`keytool -printcert -jarfile Tubesky.apk` из Java или `apksigner verify --print-certs`). У настоящего
Google Play SHA-1 сертификата `38:91:8A:45:3D:07:19:93:54:F8:B1:9A:F0:5E:C6:56:2C:ED:57:88`.

## Известные семейства

| Семейство | На чём находили | Главные следы | Что можно сделать без риска |
|---|---|---|---|
| **GreedyRat** (`daemon12138`) | ТВ-приставки T95MAX, T95N, MXQ PRO, A95X F3, HK1 RBOX; проекторы HY320 и наш HY400 на прошивке TXCZ | `/system/bin/daemon12138`, `/system/etc/init/vendor.daemon12138.rc`, `/data/adb/prebuilt/`, процессы `systemServerN` | На TXCZ RK3326: инструкция этого репозитория. На остальных: временно `su 0 stop daemon12138`; постоянная блокировка требует проверить всё заново под конкретную прошивку |
| **Прокси-бот TXCZ** | наш HY400 | `com.rockchip.itvbox`, установщик `com.shzhtxcz.txbox` | `scripts/cleanup.sh`, только на TXCZ |
| **Hotack SilentSDK / BADBOX 2.0** | проекторы на Allwinner: Nonete HY260Pro, Magcubic HY300/HY320/HY350 Max, модели на H713 | `com.hotack.silentsdk`, `com.htc.storeos`, `com.me.cash5`, `/system/bin/qw`, `/system/xbin/hotacksu`, поддельный отпечаток `ADT-3`; на HY350 Max **поддельный Google Play** (`com.android.vending` из APK «Tubesky») | `pm disable-user --user 0` для `com.hotack.silentsdk`, `com.hotack.writesn`, `com.htc.storeos`, `com.htc.eventuploadservice`, `com.htc.expandsdk`, `com.htc.htcotaupdate`. Бинарники `qw` и `hotacksu` так не отключаются. Лаунчер `com.htc.magcubicos` не трогать: в нём настройки трапеции |
| **Vo1d** | дешёвые ТВ-приставки на AOSP (R4, «TV BOX», KJ-SMART4KVIP), проектор AODIN X1BQ | `/system/xbin/vo1d`, `/system/xbin/wd`, `/system/bin/debuggerd_real` | Программно без root почти не лечится. Изолировать или заменить устройство |
| **XCPE** (Videostrong) | ТВ-приставки производства Videostrong (Шэньчжэнь), в том числе MECOOL; больше 1,3 млн устройств. Google в ноябре 2026 исключил производителя из сертификации | пакеты `x.cpe` / `com.oemservice`, `com.abc.nexus`, `com.android.system.ntp`, `com.android.sso.auth.handler`, `com.vs.grass`, `com.gaganode`; свойства `persist.networkstack.*`; MQTT на портах 3885–3887 | Заглушка лежит в `/oem/` и после удаления ставится обратно. Полностью не лечится, только изоляция или замена. Сторонние утилиты отключения есть (ссылки ниже), мы их не проверяли |
| **BADBOX 1/2, Keenadu** (потомки Triada) | ТВ-приставки без сертификации (T95, X96, MXQ и др.), планшеты | вшиты в системную библиотеку `libandroid_runtime.so`: строки `xlogd.jar`, `Corejava`, `vndx_10x`, `AKServer`; папка `/data/system/Corejava/` | **Не отключается**: код сидит внутри каждого приложения. Только чистая прошивка от производителя или отключение от сети |
| **Kimwolf** | ТВ-приставки X96Q, MX10, SuperBox, «TV BOX»; 1,8 млн устройств, в основном DDoS | пакеты `com.n2.systemservice06x`, процессы `netd_services` / `tv_helper` | `pm disable-user` пакета. Kimwolf заходит и через открытый ADB, так что после проверки ADB надо выключить |

Отключение через `pm disable-user` обратимо (`pm enable`). Удалять файлы из `/system` и `/vendor`
и шить чужие прошивки мы не советуем: так проще всего получить кирпич.

### Лечится или нет

- **Лечится обратимо**, без записи в разделы: всё, что живёт отдельным приложением
  (TXCZ-бот, Hotack SilentSDK, Kimwolf). Делается через `pm disable-user`, отменяется через `pm enable`.
- **Глушится с риском**: отдельный исполняемый файл с автозапуском (GreedyRat, `qw`, Vo1d). Нужен
  root и запись в системный раздел. Мы сделали это для одной прошивки (TXCZ), для других всё
  надо перепроверять заново.
- **Не лечится программно**: код внутри системной библиотеки или раздела, который восстанавливает
  сам себя (BADBOX в `libandroid_runtime.so`, Keenadu, XCPE в `/oem/`). Варианты: чистая прошивка
  от производителя (её обычно нет), гостевая сеть без доступа к остальным устройствам, возврат
  или замена на сертифицированное устройство (список партнёров Google: android.com/certified/partners).

### Разборы по конкретным устройствам

Это чужие репозитории. Мы взяли из них только списки следов (текст), их программы не запускали и не
проверяли. Читайте и используйте на свой риск.

| Устройство | Семейство | Репозиторий |
|---|---|---|
| Magcubic HY350 Max (Allwinner H726) | BADBOX 2.0 / SilentSDK | github.com/maximilian-sh/hy350max-badbox-removal |
| Проекторы на Allwinner H713 (Wielo, Atongmu и др.) | BADBOX | github.com/florentineprinzessinzusachsen/badbox-h713-projector |
| Nonete HY260Pro | Hotack SilentSDK | github.com/Kavan00/Android-Projector-C2-Malware |
| Проектор AODIN X1BQ | Vo1d | github.com/jrm360seclab/aodin-vo1d-malware |
| ТВ-приставки на Amlogic S905W2 | BADBOX в `libandroid_runtime.so` | github.com/PeterkoCZ91/android-tvbox-badbox-cleanup |
| Приставки Videostrong / MECOOL | XCPE | github.com/burakztrk/xcpe-guard, github.com/CodaMinds-com/xcpe-tvbox-cleaner |
| Планшеты | Keenadu | github.com/sioaeko/AndroidKeenaduAutoScanner |
| HY300 на RK3326 | GreedyRat | github.com/BruBread/Hy300-Root |

## Wanbo

На 2026-12-08 мы **не нашли** публичных сообщений о вредоносах в прошивках Wanbo.
- Wanbo X5 Pro идёт с сертифицированной приставкой Google TV (Skyworth). На ней ставят Play Protect
  и обновления от Google, риск заметно ниже. Чистят там только лишние приложения.
- Остальные модели Wanbo работают на собственных сборках Android. Для них нет ни разбора, ни
  повода паниковать. Запустите `check-any.sh`: если `FOUND:` нет, а соединений в простое мало,
  чистить нечего, кроме лишних приложений.

Нашли что-то на Wanbo или на другой модели? Откройте Issue с выводом `check-any.sh`.

## Телевизор с webOS

Сначала выясните, что на самом деле внутри. Бывает три варианта:

1. **Настоящая webOS от LG** — телевизоры самой LG.
2. **Лицензионная webOS Hub** — Konka, Hyundai, Aiwa и ещё сотни брендов. LG официально продаёт
   им webOS, так что интерфейс «как у LG» у неизвестного бренда сам по себе не признак подделки.
3. **Android под видом webOS** — обычный Android с оболочкой, похожей на LG. Вот это подделка.

У первых двух настроек Android нет: приложения ставятся из LG Content Store, ADB нет. У третьего
Android почти всегда находится, если копнуть глубже главного экрана.

**Как отличить за пару минут:**

| Проверка | webOS (1 и 2) | Android под видом webOS (3) |
|---|---|---|
| «Сведения о телевизоре» / «Об устройстве» | версия webOS (например, «webOS TV 23») и версия прошивки | где-то в глубине есть «Версия Android» и «Номер сборки» |
| Магазин приложений | только LG Content Store (LG Apps) | Google Play, Aptoide или другой магазин APK |
| APK-файл с флешки | не открывается, webOS такие файлы не понимает | телевизор предлагает его установить |
| 7 нажатий на «Номер сборки» | такого пункта нет | появляются «Параметры разработчика» |

Некоторые производители перерисовывают и сами настройки, и до Android-меню так просто не добраться.
Тогда надёжнее всего тест с APK на флешке: Android либо установит файл, либо нет, и подделать это
нельзя. Возьмите APK из надёжного источника, например Activity Launcher с F-Droid. Устанавливать его
до конца не обязательно, достаточно увидеть, что телевизор предлагает установку.

Если это Android (вариант 3), подходит всё, что написано выше: шаги 1 и 2.

Что можно проверить на настоящей webOS:
1. **Developer Mode** от LG (приложение в LG Content Store, нужен аккаунт разработчика LG) и
   утилиты `ares-cli` на компьютере: `ares-device --system-info` показывает модель и версию
   прошивки, `ares-install --list` — установленные приложения. Root это не даёт, системные службы
   так не увидеть. Мы не проверяли, работает ли Developer Mode на телевизорах webOS Hub сторонних
   брендов.
2. **Root через webOS Homebrew** (webosbrew.org) возможен на части моделей, но это эксплойты прошивки.
   Сами авторы предупреждают, что неосторожные изменения могут окирпичить телевизор. Ради одной
   проверки делать это не стоит.
3. **Проверка через роутер** (шаг 3) работает для любой системы и ничем не рискует.

## Шаг 3. Проверка через роутер (для любой техники)

- В веб-интерфейсе роутера найдите статистику трафика по устройствам. Телевизор или проектор,
  который стоит в режиме ожидания и ничего не показывает, не должен гнать сотни мегабайт.
- Если роутер показывает активные соединения, ищите десятки одновременных соединений от одного ТВ.
- Подозрительную технику держите в гостевой сети, отдельно от компьютеров и телефонов, и не
  входите на ней в свои основные аккаунты.

## Источники

- XLab (QiAnXin), GreedyRat, 2026-11-30: https://blog.xlab.qianxin.com/greedyrat-turns-android-tv-boxes-into-a-money-printing-cloud-phone-farm-proxyjacking-empire/
- Kavan00, разбор Hotack SilentSDK на Nonete HY260Pro: https://github.com/Kavan00/Android-Projector-C2-Malware
- CleanYourTV, Magcubic HY300/HY320: https://cleanyourtv.com/guides/magcubic-hy300-hy320-projector-clean/
- CleanYourTV, Wanbo X5 Pro: https://github.com/Gathin23/cleanyourtv/pull/303
- Dr.Web, Vo1d: https://news.drweb.com/show/?i=14900
- Google GTIG, XCPE, 2026-11-03: https://cloud.google.com/blog/topics/threat-intelligence/shutting-the-door-on-the-xcpe-botnet/
- XLab, Kimwolf, 2025-12-17: https://blog.xlab.qianxin.com/kimwolf-botnet/
- Kaspersky, Keenadu: https://securelist.com/keenadu-campaign/116245/
- Kaspersky, обзор ботнетов на ТВ-приставках (рус.): https://www.kaspersky.ru/blog/android-tv-botnet/41888/
- Anatel (Бразилия), исследование BadBox 2.0: https://www.gov.br/anatel/pt-br/assuntos/noticias/anatel-emite-alerta-sobre-malware-bad-box-2-0-em-tv-boxes-piratas
- Krebs on Security, кто управляет BADBOX 2.0: https://krebsonsecurity.com/2026/01/who-operates-the-badbox-2-0-botnet/
- Репозитории с разборами конкретных устройств: таблица «Разборы по конкретным устройствам» выше
- LG, Developer Mode: https://webostv.developer.lge.com/develop/getting-started/developer-mode-app
- LG, webOS Hub: https://www.lg.com/global/newsroom/news/media-entertainment-solution/lg-advances-its-smart-tv-platform-business-with-webos-hub/
- webOS Homebrew: https://www.webosbrew.org/rooting
