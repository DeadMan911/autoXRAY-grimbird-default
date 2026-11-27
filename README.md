# autoXRAY-grimbird-default

Личная модификация установщика [autoXRAY](https://github.com/xVRVx/autoXRAY),
в которой маршрутизация клиентской подписки приведена к профилю
[HAPP/DEFAULT.JSON](https://github.com/GrimbirdUsers/ru-routing-dat/blob/main/HAPP/DEFAULT.JSON)
проекта [GrimbirdUsers/ru-routing-dat](https://github.com/GrimbirdUsers/ru-routing-dat).

Установка остаётся «одним скриптом», все типы подключений оригинала сохранены:
VLESS XHTTP TLS (stream-up), VLESS RAW TLS VISION, Hysteria2, Telegram Web Proxy.

## Зафиксированные версии источников

| Источник | Commit | Дата |
|---|---|---|
| xVRVx/autoXRAY | `f8dbf2c538a1fcf165b03e06a06a58ab88860b29` | 2026-11-20 10:27:01 +0000 |
| GrimbirdUsers/ru-routing-dat | `44782ee3175cfc03ce7b2be535256b85ddf77834` | 2026-11-22 00:09:22 +0000 |

Копии файлов профиля на зафиксированный commit: `third_party/` (SHA256 в
`third_party/SHA256SUMS.txt`, атрибуция в `third_party/ATTRIBUTION.md`).

Проверенная версия Xray-ядра установщика: `v26.11.9` (обновлено до v165).

## Как это работает в Happ (результаты проверки)

Проверено по официальной документации happ.su (dev-docs/routing, app-management)
и строкам бинарников Happ Desktop 4.6.1 (Qt) и Happ Android 4.9.0:

1. **JSON-подписка = Restricted Mode.** У JSON-подписки может быть 0 или 1
   профиль маршрутизации, он приходит только от провайдера (HTTP-заголовок
   `routing:` или тело подписки), пользователь не может его заменить или
   отключить — тогл заблокирован в состоянии, которое прислал провайдер
   (заголовок `routing-enable`).
2. **HAPP routing НЕ применяется к JSON-конфигурации.** Цитата из ресурсов
   обоих клиентов: «HAPP routing does not apply to the JSON configuration.
   Only the geofiles from the profile and Tunnel DNS are used…». Правила
   маршрутизации и DNS для JSON-подписки берётся из самого JSON, а профиль
   отвечает за доставку гео-файлов (`Geoipurl`/`Geositeurl`) и Tunnel DNS
   (только системный туннель на Desktop).
3. **Гео-файлы прикрепляются к профилю.** При `routing-enable: 1` Happ перед
   подключением проверяет профиль подписки (Pre-flight check) и запускает ядро
   с `XRAY_LOCATION_ASSET`, указывающим на гео-файлы профиля. Ошибка «failed
   to check code … from geosite.dat» (тег не найден) фатальна для запуска ядра.
4. **UseChunkFiles** (нарезка гео-файлов по тегам профиля; в документации —
   для iOS) выполняется **по тегам профиля маршрутизации, а не JSON-конфига**.
   Поэтому все geo-теги внутри JSON подписки обязаны присутствовать в профиле.
   В бинарниках Desktop 4.6.1 и Android 4.9.0 поле `UseChunkFiles` не
   обнаружено (вероятно, реализовано только в iOS-клиенте) — в этой сборке
   теги JSON и профиля совпадают дословно, поэтому нарезка безопасна на всех
   платформах.
5. `DnsHosts` профиля в JSON-подписку **не инжектируется** (routing не
   применяется к JSON), поэтому пины хостов продублированы в `dns.hosts`
   каждого клиентского конфига подписки.

**Следствие (подтверждено экспериментом на Xray v26.10.31, историческая заметка):** простая замена
HTTP-заголовка `routing` на профиль Grimbird сломала бы подписку — старые теги
autoXRAY (`geosite:category-ads`, `geosite:f-droid`,
`geosite:category-ip-geo-detect`) отсутствуют в гео-базах Grimbird, и ядро не
запускается (`failed to check code CATEGORY-ADS from geosite.dat`). Поэтому
клиентские JSON переписаны под теги DEFAULT, а профиль включён
(`routing-enable: 1`), чтобы Happ гарантированно подавал ядру гео-файлы
Grimbird, а не встроенные в приложение.

## Соответствие DEFAULT.JSON и подписки

| Сущность DEFAULT.JSON | Где воспроизведено в установщике |
|---|---|
| Профиль целиком (Name, правила, DNS, Geoipurl/Geositeurl, UseChunkFiles, LastUpdated) | HTTP-заголовок `routing: happ://routing/onadd/<base64>` на `/<path>.json` (байт-в-байт копия DEFAULT.DEEPLINK) |
| `routing-enable` | `1` (профиль включён и заблокирован от изменений) |
| `RouteOrder: block-proxy-direct` | Порядок правил в JSON: block-правил нет (списки пусты) → proxy → direct; outbound по умолчанию `proxy` (GlobalProxy=true) |
| `ProxySites` (youtube, google, google-play, telegram) | Правило №1 клиентского routing → `proxy` |
| `DirectSites` (36 категорий, порядок сохранён) | Правило №2 клиентского routing → `direct` |
| `DirectIp` (12 категорий, порядок сохранён) | Правило №3 клиентского routing → `direct` |
| `BlockSites`/`BlockIp` (пусты) | Block-правил в клиентском routing нет |
| `DomainStrategy: IPIfNonMatch` | `routing.domainStrategy` клиента |
| `DomesticDNS*` (Yandex DoH 77.88.8.8) | `dns.servers[0]`: `https://common.dot.dns.yandex.net/dns-query`, `domains` = DirectSites, `skipFallback: true`, bootstrap-пин `common.dot.dns.yandex.net → 77.88.8.8` в `dns.hosts` |
| `RemoteDNS*` (Google DoH 8.8.8.8) | `dns.servers[1]`: `https://8.8.8.8/dns-query` (catch-all) |
| `DnsHosts` (11 пинов) | `dns.hosts` каждого клиентского конфига |
| `Geoipurl`/`Geositeurl` (geo-базы Grimbird) | В профиле-заголовке; Happ скачивает их сам для подписки |
| `FakeDNS: false` | FakeDNS в JSON не используется |

Не воспроизводится в JSON (и не нужно): `GlobalProxy` (в JSON это порядок
outbounds — `proxy` первый), `UseChunkFiles`/`LastUpdated`/`Name` (поля
профиля Happ, переданы в заголовке как есть).

## Изменения относительно оригинального autoXRAY2.sh (v165)

Базовая версия установщика обновлена до v165 (`f8dbf2c`, 2026-11-20):
добавлены swap, лимиты/PAM/journald, расширенный sysctl, тюнинг nginx,
drop-in Xray (GOMEMLIMIT), IPv6-детект для ACME, `nginx -t` перед reload,
обработка ошибок установки, очистка `WEB_PATH`, `curl -fsSL`, дефолт mtp `n`.

Протоколы, порты, инбаунды, аутбаунды, маскировочный сайт, Telegram Web Proxy —
**без изменений**. ACME/BBR/sysctl — перенесены из v165 (см. выше).

1. **Заголовок `routing`**: встроенный профиль «autoXRAY» (базы Loyalsoldier,
   `DirectSites: category-ru+private`, `BlockSites: category-ads`) заменён на
   профиль **GrimbirdVPN Default** (копия `HAPP/DEFAULT.DEEPLINK`
   зафиксированного commit). При установке скрипт пытается скачать свежий
   DEFAULT.DEEPLINK из репозитория Grimbird и сверяет отпечаток правил
   (SHA256 канонического JSON без `LastUpdated`) со встроенной копией: свежий
   профиль принимается, только если правила не изменились; иначе используется
   встроенная копия pinned-commit (согласованность с JSON подписки
   гарантирована). Сеть недоступна — тоже встроенная копия.
2. **`routing-enable`: 0 → 1.** Для JSON-подписки Happ блокирует тогл в
   присланном состоянии; включённый профиль гарантирует, что ядро получит
   гео-файлы Grimbird (теги DEFAULT отсутствуют во встроенных базах Happ).
3. **`profile-title`**: `autoXRAY` → `autoXRAY Grimbird` (отличать подписку
   в списке Happ).
4. **Клиентские JSON (print_config), routing** — приведены к DEFAULT; удалены
   противоречащие правила:
   - `geosite:category-ads → block` (в DEFAULT блокировок нет; тег отсутствует
     в гео-базах Grimbird — ядро не стартовало бы);
   - `protocol: bittorrent → direct` (в DEFAULT торренты идут общим маршрутом,
     т.е. через прокси);
   - `domain:habr.com, domain:apkmirror.com → proxy` (в DEFAULT habr.com входит
     в `category-ban-ru` ⊂ DirectSites → direct; apkmirror не упомянут → по
     умолчанию proxy, поведение сохранено);
   - `geosite:private, domain:ifconfig.me, domain:checkip.amazonaws.com,
     domain:ipify.org, domain:2ip.io, geosite:category-ip-geo-detect,
     domain:ru, domain:su, domain:xn--p1ai, geosite:category-ru,
     geosite:f-droid → direct` (в DEFAULT этих правил нет: широкая зона .ru и
     «вся категория RU» намеренно НЕ направлены напрямую — только курируемые
     whitelist-категории + `geoip:ru`; ip-детект сайты идут через прокси;
     теги `f-droid`, `category-ip-geo-detect`, `category-ads` отсутствуют в
     гео-базах Grimbird). Сохранённые из старого списка `geosite:apple`,
     `geosite:apple-pki`, `geosite:yandex`, `geosite:vk` входят в DirectSites
     DEFAULT (plus `geoip:ru`, `geoip:private` остаются в DirectIp).
5. **Клиентские JSON, dns** — заменён на схему DEFAULT: Yandex DoH для
   Direct-доменов (skipFallback), Google DoH `https://8.8.8.8/dns-query` для
   остальных, `dns.hosts` = DnsHosts профиля + bootstrap-пин Yandex DoH.
   `queryStrategy: UseIPv4` сохранён из оригинала (DEFAULT его не задаёт).
6. **Серверный config.json** — удалены правила, противоречащие DEFAULT
   (иначе сервер отменял бы маршрутизацию клиента):
   - `protocol: bittorrent → block` (DEFAULT пускает торренты через прокси);
   - `geosite:category-ads → block` (DEFAULT не блокирует рекламу);
   - `domain: ifconfig.me/checkip.amazonaws.com/ipify.org/2ip.io +
     geosite:category-ip-geo-detect → block` (в DEFAULT эти сайты доступны
     через прокси и показывают IP сервера).
   **Сохранены** (защита самого сервера; клиент DEFAULT такой трафик и так
   направляет мимо сервера): `geoip:private → block`, порты
   `25, 135, 137-139, 445 → block`, `geosite:private → block`.
7. **HTML-страница подписки**: обновлено пояснение про маршрутизацию (теперь
   она включается автоматически вместе с подпиской), добавлен блок с
   deeplink-профилем для ручного импорта в Server-List, добавлена атрибуция
   Grimbird; ссылки на оригинальный проект и «Поддержать автора» сохранены.
8. **Финальный вывод скрипта**: рекомендации по клиентам обновлены (см.
   «Ограничения»), добавлены ссылки на оригинал и профиль маршрутизации.
9. **Заголовок скрипта**: добавлены GPL-3.0-уведомление, атрибуция обоих
   источников, pinned-commit и перечень изменений (требование GPL-3.0 §5a).
10. **Новый блок загрузки/валидации профиля Grimbird** (curl+jq+base64, всё
    уже ставится оригинальным скриптом; при любой проблеме — встроенная копия).

## Ограничения и осознанные отклонения

- **JSON-подписка рассчитана на Happ.** Другие клиенты (v2rayNG, v2rayN,
  Throne, v2RayTun, winLoadXRAY) не умеют подключать гео-базы из профиля
  подписки: JSON с тегами `category-ru-whitelist` и т.п. запустится у них
  только после ручной замены `geosite.dat`/`geoip.dat` на сборки
  ru-routing-dat. Отдельные ссылки `vless://` и `hy2://` со страницы работают
  в любом клиенте (geo-тегов не содержат); для маршрутизации DEFAULT в
  Server-List Happ импортируйте deeplink-профиль (кнопка на странице подписки
  или `HAPP/DEFAULT.DEEPLINK` из репозитория Grimbird).
- **Торренты теперь идут через VPS** (DEFAULT не выводит их напрямую,
  серверная блокировка удалена как противоречащая). Это нагрузка на канал и
  потенциальные претензии хостера — осознанное следствие DEFAULT. При желании
   блокировку можно вернуть (правило `protocol: bittorrent → block` в
  серверный `routing.rules`).
- **Реклама не блокируется** (ни на клиенте, ни на сервере) — DEFAULT не
  содержит Block-правил.
- **Сайты проверки IP (2ip.io и т.п.) показывают IP вашего VPS** — это
  поведение DEFAULT (в оригинале autoXRAY они направлялись напрямую и
  показывали реальный IP клиента).
- **Порты 25/135/137-139/445 и private-IP заблокированы на сервере** —
  сохранённое отклонение от буквы DEFAULT (защита VPS от спама/сканирования;
  на веб-трафик не влияет, клиент DEFAULT такой трафик направляет напрямую,
  минуя сервер).
- **`category-ban-ru` в DirectSites** — историческая особенность DEFAULT
  (7029 доменов, включая habr.com, направляются напрямую). Воспроизведена
  как есть; сам Grimbird помечает её как спорную (блок D).
- **DnsHosts-пины** (ФНС/Госуслуги/Сбер/ВТБ) воспроизведены как в DEFAULT;
  Grimbird предупреждает, что адреса не проверялись на актуальность.
- **Свежесть профиля**: geo-базы обновляются у клиента автоматически (URL
  `@main` в профиле). Если Grimbird изменят сам JSON профиля (списки
  категорий), установщик при следующем запуске обнаружит расхождение отпечатка
  и использует встроенную pinned-копию с предупреждением — для перехода на
  новые правила нужно обновить этот репозиторий (JSON подписки и профиль
  меняются только вместе).
- **bridgeTLSxhttp.sh (мост RU→EU) не модифицирован** — там осталась
  оригинальная маршрутизация autoXRAY. Если используете мост, подписку моста
  в Happ нужно настраивать отдельно.
- **iOS-реализация UseChunkFiles не проверялась по бинарнику** (приложение
  закрыто); вывод основан на официальной документации. Совпадение тегов
  JSON и профиля делает нарезку безопасной независимо от реализации.
- Поведение Happ проверено на строках/ресурсах Desktop 4.6.1 и Android 4.9.0
  и официальной документации; тестирования на реальном устройстве с реальной
  подпиской в рамках этой работы не проводилось (установщик не запускался).

## Примечания по установщику (v165-синк)

- **Логи Xray отключены** (`access`/`error` → `none`, `loglevel: none`) —
  экономит диск и I/O. Для отладки временно замените `"none"` на `"warning"`
  в `/usr/local/etc/xray/config.json` и перезапустите `systemctl restart xray`.
- **`noGRPCHeader: false`** (v157-пейринг) сохранён осознанно: nginx использует
  `grpc_pass`, и gRPC-заголовок может быть нужен для корректной работы. В
  апстриме v165 он переключён на `true`; здесь оставлено как есть (отклонение
  зафиксировано аудитом комитета).
- **Повторный запуск скрипта** безопасен для подписок клиентов (файлы
  `*.json` не удаляются), но пересобирает маскировочный сайт и меняет
  `path_xhttp`/`path_subpage`; старые ссылки продолжают работать, новые
  появляются на странице. При сбое выпуска сертификата скрипт остановится с
  ошибкой, а HTML-страница может быть временно удалена — повторный запуск
  после исправления DNS/сети всё восстановит.

## Установка

Требования — как у оригинала: чистый Debian 12/13, root, A-запись домена на IP
сервера. **Не запускайте скрипт, не проверив diff и тесты.**

```bash
# После публикации этого репозитория (пример с фиксацией по commit SHA):
bash -c "$(curl -L https://raw.githubusercontent.com/DeadMan911/autoXRAY-grimbird-default/<COMMIT_SHA>/autoXRAY2.sh)" -- вашДОМЕН.com
```

Локально (без публикации):

```bash
bash ./autoXRAY2.sh вашДОМЕН.com
```

## Проверки (без установки, без сети, без root)

```bash
bash tests/validate_offline.sh
# расширенный вариант (реальное ядро + гео-базы Grimbird):
XRAY_BIN=/path/to/xray GEO_DAT_DIR=/path/to/ru-routing-dat bash tests/validate_offline.sh
```

Покрыто: `bash -n`; SHA256 фикстур; равенство встроенного deeplink файлу
`DEFAULT.DEEPLINK` pinned-commit; идентичность декодированного профиля
`DEFAULT.JSON`; отпечаток правил; рендер подписки (3 конфига) с фиктивными
данными и побайтовое сравнение routing/dns с DEFAULT (списки и порядок);
совпадение geo-тегов JSON и профиля; рендер и состав серверного config.json;
рендер nginx-конфига и заголовков `routing`/`routing-enable`/`profile-title`;
авторские уведомления; отсутствие секретов; при наличии ядра Xray —
`xray -test` всех конфигов с `XRAY_LOCATION_ASSET`, указывающим на гео-базы
Grimbird (проверено на Xray v26.10.31: `Configuration OK`; актуальная проверка — v26.11.9).

## Лицензия и авторство

- Оригинальный установщик autoXRAY: (c) xVRVx,
  https://github.com/xVRVx/autoXRAY — GNU GPL v3.0 (`LICENSE`).
  Поддержать автора оригинала: https://pay.trybit.com/pos/Weu1Y0fOhLho0nte
- Профиль маршрутизации и гео-базы: (c) GrimbirdUsers,
  https://github.com/GrimbirdUsers/ru-routing-dat
- Эта модификация распространяется на условиях GNU GPL v3.0 с сохранением
  авторских уведомлений; перечень изменений — в заголовке `autoXRAY2.sh` и
  выше. В файлах репозитория нет реальных UUID, паролей, приватных ключей,
  пользовательских доменов, токенов или секретных ссылок (все секреты
  генерируются на сервере при установке).
