# Сторонние компоненты / Third-party components

## GrimbirdUsers/ru-routing-dat (профиль маршрутизации Happ)

Файлы в этом каталоге:

- `DEFAULT.DEEPLINK.pinned` — точная копия `HAPP/DEFAULT.DEEPLINK`
- `DEFAULT.JSON.pinned` — точная копия `HAPP/DEFAULT.JSON`

Источник: https://github.com/GrimbirdUsers/ru-routing-dat
Зафиксированный commit: `44782ee3175cfc03ce7b2be535256b85ddf77834` (2026-11-22 00:09:22 +0000)
Автор: GrimbirdUsers (https://github.com/GrimbirdUsers)

SHA256 исходных файлов на момент фиксации (см. `SHA256SUMS.txt`):

- `DEFAULT.DEEPLINK`: `ec8e0f4ab908e43898d583a42f33bfa47a9e2a10e4bf110cb6a557cf52a1888f`
- `DEFAULT.JSON`: `77ebc746c6b4afa206d6b3727802afd934885bebb733f096a3dd9e2cf1a79c14`

Профиль `GrimbirdVPN Default` распространяется автором как данные (JSON/deeplink)
для клиентов Happ/Incy. Копии приведены для воспроизводимости установки и офлайн-тестов;
изменения в сами профили не вносились.

Команда получения точной копии по зафиксированному commit:

```bash
curl -fsSL -o DEFAULT.DEEPLINK.pinned \
  "https://cdn.jsdelivr.net/gh/GrimbirdUsers/ru-routing-dat@44782ee3175cfc03ce7b2be535256b85ddf77834/HAPP/DEFAULT.DEEPLINK"
sha256sum DEFAULT.DEEPLINK.pinned   # ожидается ec8e0f4ab908e43898d583a42f33bfa47a9e2a10e4bf110cb6a557cf52a1888f
```

## autoXRAY (установщик)

Оригинал: https://github.com/xVRVx/autoXRAY (commit `f8dbf2c538a1fcf165b03e06a06a58ab88860b29`, 2026-11-20) — базовая версия установщика, на которой собран этот гибрид
Автор: xVRVx. Лицензия: GPL-3.0 (файл `LICENSE` в корне репозитория).
Модифицированная версия `autoXRAY2.sh` в корне этого репозитория распространяется на условиях GPL-3.0
с сохранением указаний авторства; перечень изменений — в `README.md` и в заголовке скрипта.
