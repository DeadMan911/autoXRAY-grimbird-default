# Сторонние компоненты / Third-party components

## GrimbirdUsers/ru-routing-dat (профиль маршрутизации Happ)

Файлы в этом каталоге:

- `DEFAULT.DEEPLINK.pinned` — точная копия `HAPP/DEFAULT.DEEPLINK`
- `DEFAULT.JSON.pinned` — точная копия `HAPP/DEFAULT.JSON`

Источник: https://github.com/GrimbirdUsers/ru-routing-dat
Зафиксированный commit: `c946da826938a08220858ea9bd4b8fbdac7eae62` (2026-10-25 00:10:13 +0000)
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
  "https://cdn.jsdelivr.net/gh/GrimbirdUsers/ru-routing-dat@c946da826938a08220858ea9bd4b8fbdac7eae62/HAPP/DEFAULT.DEEPLINK"
sha256sum DEFAULT.DEEPLINK.pinned   # ожидается ec8e0f4ab908e43898d583a42f33bfa47a9e2a10e4bf110cb6a557cf52a1888f
```

## autoXRAY (установщик)

Оригинал: https://github.com/xVRVx/autoXRAY (commit `161c13e61bb8d2776d9dd46e85347844a23d3469`, 2026-10-31)
Автор: xVRVx. Лицензия: GPL-3.0 (файл `LICENSE` в корне репозитория).
Модифицированная версия `autoXRAY2.sh` в корне этого репозитория распространяется на условиях GPL-3.0
с сохранением указаний авторства; перечень изменений — в `README.md` и в заголовке скрипта.
